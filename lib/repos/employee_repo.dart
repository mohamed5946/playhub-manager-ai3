import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart' show ConflictAlgorithm;

import '../core/format.dart';
import '../core/permissions.dart';
import '../data/audit.dart';
import '../data/database.dart';

/// نظام الموظفين (v1.3.7): جدول عمل وإجازات وحضور تلقائي وخصومات
/// باعتماد الأدمن ومرتبات وصلاحيات صفحات وحذف حساب آمن.
/// قاعدة ذهبية: لا خصم تأخير/انصراف مبكر/غياب ينزل من غير اعتماد
/// الأدمن — النظام يقترح وينبّه فقط، والأدمن يوافق أو يرفض
/// (المستأذن يترفض خصمه فلا ينزل). الخصم اليدوي من الأدمن معتمد
/// فورًا ويظهر للموظف أول دخول.
class EmployeeRepo {
  // ===== أدوات أيام ووقت =====

  /// يوم بصيغة yyyy-MM-dd (مفتاح الجدول والإجازة والحضور).
  static String dayKey(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

  static DateTime parseDay(String day) {
    final p = day.split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  /// دقائق من منتصف الليل لوقت HH:MM — null لو الصيغة غلط.
  static int? parseClock(String s) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
    if (h > 24 || min > 59 || (h == 24 && min != 0)) return null;
    return h * 60 + min;
  }

  static String clockLabel(int minutes) =>
      '${two(minutes ~/ 60)}:${two(minutes % 60)}';

  static const weekdayNames = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static String displayName(Map<String, Object?> u) {
    final full = (u['full_name'] as String?)?.trim();
    return (full != null && full.isNotEmpty) ? full : '${u['username']}';
  }

  // ===== الموظفون =====

  /// كل الحسابات غير المؤرشفة (الأدمن أولًا ثم الموظفون).
  static Future<List<Map<String, Object?>>> employees() => AppDb.db.query(
        'users',
        where: 'archived = 0',
        orderBy:
            "CASE role WHEN 'admin' THEN 0 WHEN 'manager' THEN 1 ELSE 2 END, username",
      );

  static Future<Map<String, Object?>?> byId(int id) async {
    final r = await AppDb.db
        .query('users', where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : r.first;
  }

  static Future<void> updateEmployee(
    int id, {
    required String fullName,
    required double salary,
    required int? hireDate,
    required int graceMinutes,
    required String deductionKind,
    required double deductionValue,
    required String role,
    required bool active,
  }) async {
    await AppDb.db.update(
      'users',
      {
        'full_name': fullName.trim().isEmpty ? null : fullName.trim(),
        'salary': salary,
        'hire_date': hireDate,
        'grace_minutes': graceMinutes,
        'deduction_kind': deductionKind,
        'deduction_value': deductionValue,
        'role': role,
        'active': active ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await Audit.log('تعديل بيانات موظف', entity: 'user:$id');
  }

  // ===== جدول العمل الأسبوعي =====

  /// جدول الموظف: weekday (1=الاثنين..7=الأحد) ← (بداية، نهاية) بالدقائق.
  static Future<Map<int, (int, int)>> scheduleOf(int userId) async {
    final rows = await AppDb.db
        .query('employee_schedule', where: 'user_id = ?', whereArgs: [userId]);
    return {
      for (final r in rows)
        toI(r['weekday']): (toI(r['start_min']), toI(r['end_min'])),
    };
  }

  static Future<void> setSchedule(
      int userId, Map<int, (int, int)> schedule) async {
    await AppDb.db.transaction((t) async {
      await t.delete('employee_schedule',
          where: 'user_id = ?', whereArgs: [userId]);
      for (final e in schedule.entries) {
        await t.insert('employee_schedule', {
          'user_id': userId,
          'weekday': e.key,
          'start_min': e.value.$1,
          'end_min': e.value.$2,
        });
      }
    });
    await Audit.log('تعديل جدول عمل موظف', entity: 'user:$userId');
  }

  /// جدول افتراضي لحساب جديد: كل الأيام 12 ظهرًا حتى منتصف الليل،
  /// والأدمن يعدّله من ملف الموظف أسبوعيًا أو شهريًا.
  static Future<void> defaultSchedule(int userId) => setSchedule(userId, {
        for (var d = 1; d <= 7; d++) d: (12 * 60, 24 * 60),
      });

  // ===== الإجازات =====

  static Future<List<Map<String, Object?>>> leavesBetween(
          String fromDay, String toDay) =>
      AppDb.db.rawQuery(
        '''SELECT l.*, u.username, u.full_name FROM employee_leaves l
           JOIN users u ON u.id = l.user_id
           WHERE l.day BETWEEN ? AND ? ORDER BY l.day, u.username''',
        [fromDay, toDay],
      );

  static Future<bool> isLeaveDay(int userId, String day) async {
    final r = await AppDb.db.query('employee_leaves',
        where: 'user_id = ? AND day = ?', whereArgs: [userId, day], limit: 1);
    return r.isNotEmpty;
  }

  static Future<void> addLeave(int userId, String day,
      {String? note, int? createdBy}) async {
    await AppDb.db.insert(
      'employee_leaves',
      {
        'user_id': userId,
        'day': day,
        'note': note,
        'created_by': createdBy,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await Audit.log('إضافة إجازة موظف',
        entity: 'user:$userId', after: {'day': day});
  }

  static Future<void> removeLeave(int leaveId) async {
    await AppDb.db
        .delete('employee_leaves', where: 'id = ?', whereArgs: [leaveId]);
    await Audit.log('حذف إجازة موظف', entity: 'leave:$leaveId');
  }

  // ===== حساب الخصم المقترح =====

  /// قيمة الخصم حسب قاعدة الموظف:
  /// fixed = مبلغ ثابت، daily_percent = نسبة من اليومية (الراتب/30)،
  /// per_minute = قيمة للدقيقة، ولو القيمة صفر تُحسب من الراتب
  /// (اليومية ÷ دقائق الوردية × دقائق المخالفة).
  static double proposedAmount({
    required double salary,
    required String kind,
    required double value,
    required int minutes,
    required int shiftMinutes,
  }) {
    final daily = salary / 30;
    final amount = switch (kind) {
      'fixed' => value,
      'daily_percent' => daily * value / 100,
      _ => value > 0
          ? value * minutes
          : (shiftMinutes > 0 ? daily / shiftMinutes * minutes : 0.0),
    };
    return round2(amount < 0 ? 0 : amount);
  }

  static String deductionKindLabel(String kind) => switch (kind) {
        'fixed' => 'مبلغ ثابت',
        'daily_percent' => 'نسبة من اليومية',
        _ => 'بالدقيقة',
      };

  // ===== الحضور والانصراف =====

  /// حضور تلقائي عند فتح البرنامج بحساب الموظف. التأخير بعد
  /// المعاد + فترة السماح يتسجل بالدقائق ويقترح خصمًا بانتظار
  /// اعتماد الأدمن مع تنبيه. يوم إجازة أو بلا جدول = حضور بلا تأخير.
  /// الأدمن/المالك لا يُحسب حضوره.
  static Future<void> checkIn(int userId, {DateTime? now}) async {
    final u = await byId(userId);
    if (u == null || u['role'] == Role.admin || toI(u['archived']) == 1) {
      return;
    }
    final t = now ?? DateTime.now();
    final day = dayKey(t);
    final existing = await AppDb.db.query('attendance',
        where: 'user_id = ? AND day = ?', whereArgs: [userId, day], limit: 1);
    if (existing.isNotEmpty) return; // حضر النهاردة خلاص
    final schedule = await scheduleOf(userId);
    final shift = schedule[t.weekday];
    var late = 0;
    if (shift != null && !await isLeaveDay(userId, day)) {
      final start = DateTime(t.year, t.month, t.day)
          .add(Duration(minutes: shift.$1 + toI(u['grace_minutes'])));
      if (t.isAfter(start)) late = t.difference(start).inMinutes;
    }
    await AppDb.db.insert('attendance', {
      'user_id': userId,
      'day': day,
      'check_in': t.millisecondsSinceEpoch,
      'late_minutes': late,
      'status': late > 0 ? 'late' : 'present',
    });
    await Diag.info('attendance', 'حضور موظف $userId تأخير $late دقيقة');
    if (late > 0 && shift != null) {
      final amount = proposedAmount(
        salary: toD(u['salary']),
        kind: '${u['deduction_kind']}',
        value: toD(u['deduction_value']),
        minutes: late,
        shiftMinutes: shift.$2 - shift.$1,
      );
      final dedId = await _proposeDeduction(
        userId: userId,
        amount: amount,
        kind: 'late',
        day: day,
        minutes: late,
        reason: 'تأخير $late دقيقة عن موعد العمل يوم ${fmtIsoDay(day)}',
      );
      await _notifyAdmin(
        kind: 'late',
        userId: userId,
        day: day,
        deductionId: dedId,
        title: 'تأخير ${displayName(u)}',
        detail:
            'حضر متأخرًا $late دقيقة يوم ${fmtIsoDay(day)} — الخصم المقترح ${egp(amount)} بانتظار اعتمادك.',
      );
    }
  }

  /// انصراف عند تسجيل الخروج/القفل. المشي بدري قبل معاد نهاية
  /// الوردية يعمل تنبيهًا للأدمن بالدقائق والخصم المقترح،
  /// والأدمن يعتمد أو يرفض (مستأذن = رفض فلا ينزل الخصم).
  static Future<void> checkOut(int userId, {DateTime? now}) async {
    final u = await byId(userId);
    if (u == null || u['role'] == Role.admin) return;
    final t = now ?? DateTime.now();
    final day = dayKey(t);
    final rows = await AppDb.db.query('attendance',
        where: 'user_id = ? AND day = ?', whereArgs: [userId, day], limit: 1);
    if (rows.isEmpty || rows.first['check_out'] != null) return;
    final schedule = await scheduleOf(userId);
    final shift = schedule[t.weekday];
    var early = 0;
    if (shift != null && !await isLeaveDay(userId, day)) {
      final end =
          DateTime(t.year, t.month, t.day).add(Duration(minutes: shift.$2));
      if (t.isBefore(end)) early = end.difference(t).inMinutes;
    }
    await AppDb.db.update(
      'attendance',
      {
        'check_out': t.millisecondsSinceEpoch,
        'early_minutes': early,
        if (early > 0) 'status': 'early_leave',
      },
      where: 'id = ?',
      whereArgs: [rows.first['id']],
    );
    await Diag.info('attendance', 'انصراف موظف $userId بدري $early دقيقة');
    if (early > 0 && shift != null) {
      final amount = proposedAmount(
        salary: toD(u['salary']),
        kind: '${u['deduction_kind']}',
        value: toD(u['deduction_value']),
        minutes: early,
        shiftMinutes: shift.$2 - shift.$1,
      );
      final dedId = await _proposeDeduction(
        userId: userId,
        amount: amount,
        kind: 'early',
        day: day,
        minutes: early,
        reason: 'انصراف مبكر $early دقيقة قبل موعد العمل يوم ${fmtIsoDay(day)}',
      );
      await _notifyAdmin(
        kind: 'early',
        userId: userId,
        day: day,
        deductionId: dedId,
        title: 'انصراف مبكر ${displayName(u)}',
        detail:
            'انصرف قبل موعده بـ$early دقيقة يوم ${fmtIsoDay(day)} — الخصم المقترح ${egp(amount)}. اعتمده أو ارفضه لو كان مستأذنًا.',
      );
    }
  }

  /// فحص غياب الأيام الفاتت (آخر 7 أيام): يوم عمل مجدول بلا حضور
  /// وبلا إجازة = تنبيه غياب + خصم مقترح بانتظار الاعتماد.
  /// يُستدعى عند دخول الأدمن، وكل يوم يُفحص مرة واحدة فقط.
  static Future<int> scanAbsences({DateTime? now}) async {
    final t = now ?? DateTime.now();
    var created = 0;
    final staff = await AppDb.db.query('users',
        where: "role != 'admin' AND active = 1 AND archived = 0");
    for (final u in staff) {
      final userId = toI(u['id']);
      final schedule = await scheduleOf(userId);
      if (schedule.isEmpty) continue;
      final hire = u['hire_date'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(toI(u['hire_date']));
      for (var back = 1; back <= 7; back++) {
        final d = DateTime(t.year, t.month, t.day - back);
        final shift = schedule[d.weekday];
        if (shift == null) continue;
        if (hire != null &&
            d.isBefore(DateTime(hire.year, hire.month, hire.day))) {
          continue;
        }
        final day = dayKey(d);
        if (await isLeaveDay(userId, day)) continue;
        final att = await AppDb.db.query('attendance',
            where: 'user_id = ? AND day = ?',
            whereArgs: [userId, day],
            limit: 1);
        if (att.isNotEmpty) continue;
        final already = await AppDb.db.query('admin_notifications',
            where: "kind = 'absence' AND user_id = ? AND day = ?",
            whereArgs: [userId, day],
            limit: 1);
        if (already.isNotEmpty) continue;
        await AppDb.db.insert('attendance', {
          'user_id': userId,
          'day': day,
          'status': 'absent',
        });
        final shiftMinutes = shift.$2 - shift.$1;
        final amount = proposedAmount(
          salary: toD(u['salary']),
          kind: '${u['deduction_kind']}',
          value: toD(u['deduction_value']),
          minutes: shiftMinutes,
          shiftMinutes: shiftMinutes,
        );
        final dedId = await _proposeDeduction(
          userId: userId,
          amount: amount,
          kind: 'absence',
          day: day,
          minutes: shiftMinutes,
          reason: 'غياب يوم ${fmtIsoDay(day)} بدون إجازة مسجلة',
        );
        await _notifyAdmin(
          kind: 'absence',
          userId: userId,
          day: day,
          deductionId: dedId,
          title: 'غياب ${displayName(u)}',
          detail:
              'لم يحضر يوم ${fmtIsoDay(day)} وبلا إجازة — الخصم المقترح ${egp(amount)} بانتظار اعتمادك.',
        );
        created++;
      }
    }
    if (created > 0) {
      await Diag.info('attendance', 'فحص الغياب أنشأ $created تنبيهًا');
    }
    return created;
  }

  static Future<List<Map<String, Object?>>> attendanceLog({int limit = 120}) =>
      AppDb.db.rawQuery(
        '''SELECT a.*, u.username, u.full_name FROM attendance a
           JOIN users u ON u.id = a.user_id
           ORDER BY a.day DESC, a.check_in DESC LIMIT ?''',
        [limit],
      );

  // ===== الخصومات =====

  static Future<int> _proposeDeduction({
    required int userId,
    required double amount,
    required String kind,
    required String day,
    required int minutes,
    required String reason,
  }) async {
    // خصم مقترح واحد لكل موظف/يوم/نوع — لا تكرار مع إعادة الدخول.
    final existing = await AppDb.db.query('deductions',
        where: 'user_id = ? AND day = ? AND kind = ?',
        whereArgs: [userId, day, kind],
        limit: 1);
    if (existing.isNotEmpty) return toI(existing.first['id']);
    return AppDb.db.insert('deductions', {
      'user_id': userId,
      'amount': amount,
      'reason': reason,
      'kind': kind,
      'status': 'pending',
      'day': day,
      'minutes': minutes,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// خصم يدوي من الأدمن/المالك — معتمد فورًا، ويظهر للموظف
  /// أول ما يفتح البرنامج.
  static Future<int> manualDeduction({
    required int userId,
    required double amount,
    required String reason,
    required int createdBy,
    DateTime? day,
  }) async {
    final id = await AppDb.db.insert('deductions', {
      'user_id': userId,
      'amount': round2(amount),
      'reason': reason.trim(),
      'kind': 'manual',
      'status': 'approved',
      'day': dayKey(day ?? DateTime.now()),
      'created_by': createdBy,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'decided_by': createdBy,
      'decided_at': DateTime.now().millisecondsSinceEpoch,
    });
    await Audit.log('خصم يدوي على موظف',
        entity: 'user:$userId', after: {'amount': amount, 'reason': reason});
    return id;
  }

  static Future<void> decideDeduction(int deductionId,
      {required bool approve, required int decidedBy}) async {
    await AppDb.db.update(
      'deductions',
      {
        'status': approve ? 'approved' : 'rejected',
        'decided_by': decidedBy,
        'decided_at': DateTime.now().millisecondsSinceEpoch,
        // المعتمد يظهر للموظف أول دخول؛ المرفوض لا يظهر له أصلًا.
        'seen_by_employee': approve ? 0 : 1,
      },
      where: 'id = ?',
      whereArgs: [deductionId],
    );
    await Audit.log(approve ? 'اعتماد خصم موظف' : 'رفض خصم موظف',
        entity: 'deduction:$deductionId');
  }

  /// خصومات معتمدة لم يرها الموظف بعد — تظهر له أول ما يفتح.
  static Future<List<Map<String, Object?>>> unseenDeductions(int userId) =>
      AppDb.db.query('deductions',
          where: "user_id = ? AND status = 'approved' AND seen_by_employee = 0",
          whereArgs: [userId],
          orderBy: 'created_at');

  static Future<void> markDeductionsSeen(List<int> ids) async {
    for (final id in ids) {
      await AppDb.db.update('deductions', {'seen_by_employee': 1},
          where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<List<Map<String, Object?>>> pendingDeductions() =>
      AppDb.db.rawQuery(
        '''SELECT d.*, u.username, u.full_name FROM deductions d
           JOIN users u ON u.id = d.user_id
           WHERE d.status = 'pending' ORDER BY d.created_at DESC''',
      );

  // ===== تنبيهات الأدمن =====

  static Future<void> _notifyAdmin({
    required String kind,
    required int userId,
    required String day,
    required int? deductionId,
    required String title,
    required String detail,
  }) async {
    final existing = await AppDb.db.query('admin_notifications',
        where: 'kind = ? AND user_id = ? AND day = ?',
        whereArgs: [kind, userId, day],
        limit: 1);
    if (existing.isNotEmpty) return;
    await AppDb.db.insert('admin_notifications', {
      'kind': kind,
      'user_id': userId,
      'title': title,
      'detail': detail,
      'deduction_id': deductionId,
      'day': day,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// كل التنبيهات (الجديد أولًا) — اللي اتشاف يفضل في السجل.
  static Future<List<Map<String, Object?>>> notifications() =>
      AppDb.db.rawQuery(
        '''SELECT n.*, d.amount AS deduction_amount, d.status AS deduction_status
           FROM admin_notifications n
           LEFT JOIN deductions d ON d.id = n.deduction_id
           ORDER BY n.created_at DESC LIMIT 200''',
      );

  static Future<int> unseenNotificationsCount() async {
    final r = await AppDb.db
        .rawQuery('SELECT COUNT(*) c FROM admin_notifications WHERE seen = 0');
    return toI(r.first['c']);
  }

  /// الأدمن شاف التنبيهات — تختفي من العداد وتفضل في السجل.
  static Future<void> markNotificationsSeen() async {
    await AppDb.db
        .update('admin_notifications', {'seen': 1}, where: 'seen = 0');
  }

  // ===== المرتبات =====

  /// مرتبات شهر: الراتب والخصومات المعتمدة والصافي لكل موظف.
  static Future<List<Map<String, Object?>>> payroll(int year, int month) async {
    final from = dayKey(DateTime(year, month, 1));
    final to = dayKey(DateTime(year, month + 1, 0));
    final staff = await AppDb.db.query('users',
        where: "role != 'admin' AND archived = 0", orderBy: 'username');
    final out = <Map<String, Object?>>[];
    for (final u in staff) {
      final r = await AppDb.db.rawQuery(
        '''SELECT COALESCE(SUM(amount),0) total, COUNT(*) c FROM deductions
           WHERE user_id = ? AND status = 'approved' AND day BETWEEN ? AND ?''',
        [u['id'], from, to],
      );
      final deductions = toD(r.first['total']);
      out.add({
        ...u,
        'deductions_total': deductions,
        'deductions_count': toI(r.first['c']),
        'net': round2(toD(u['salary']) - deductions),
      });
    }
    return out;
  }

  // ===== صلاحيات الصفحات =====

  static Future<void> setPagePerms(int userId, List<String>? perms) async {
    await AppDb.db.update(
      'users',
      {'page_perms': perms == null ? null : jsonEncode(perms)},
      where: 'id = ?',
      whereArgs: [userId],
    );
    await Audit.log('تعديل صلاحيات صفحات موظف', entity: 'user:$userId');
  }

  // ===== حذف حساب موظف =====

  /// هل للحساب تاريخ يمنع الحذف النهائي؟ حضور/خصومات/جلسات/
  /// فواتير/ورديات — وقتها الأرشفة تحفظ السجلات سليمة.
  static Future<bool> hasHistory(int userId) async {
    for (final t in [
      'attendance',
      'deductions',
      'sessions',
      'invoices',
      'shifts',
      'cash_movements',
      'balance_tx',
    ]) {
      final r = await AppDb.db
          .rawQuery('SELECT COUNT(*) c FROM $t WHERE user_id = ?', [userId]);
      if (toI(r.first['c']) > 0) return true;
    }
    return false;
  }

  /// حذف حساب موظف: له تاريخ = أرشفة (يختفي من القوائم ولا يقدر
  /// يدخل، والسجلات التاريخية سليمة)، مالوش = حذف نهائي مع جدوله
  /// وإجازاته. حساب الأدمن وحسابك الحالي لا يُحذفان.
  /// يرجع 'archived' أو 'deleted'.
  static Future<String> deleteEmployee(int userId,
      {required int currentUserId}) async {
    final u = await byId(userId);
    if (u == null) throw Exception('الحساب غير موجود');
    if (u['role'] == Role.admin) {
      throw Exception('حساب المالك/الأدمن لا يُحذف');
    }
    if (userId == currentUserId) {
      throw Exception('لا تستطيع حذف حسابك الحالي');
    }
    if (await hasHistory(userId)) {
      await AppDb.db.update('users', {'archived': 1, 'active': 0},
          where: 'id = ?', whereArgs: [userId]);
      await Audit.log('أرشفة حساب موظف', entity: 'user:${u['username']}');
      await Diag.info('employees', 'أرشفة حساب موظف $userId لوجود تاريخ');
      return 'archived';
    }
    await AppDb.db.transaction((t) async {
      await t.delete('employee_schedule',
          where: 'user_id = ?', whereArgs: [userId]);
      await t
          .delete('employee_leaves', where: 'user_id = ?', whereArgs: [userId]);
      await t.delete('admin_notifications',
          where: 'user_id = ?', whereArgs: [userId]);
      await t.delete('owner_password_recovery',
          where: 'user_id = ?', whereArgs: [userId]);
      await t.delete('users', where: 'id = ?', whereArgs: [userId]);
    });
    await Audit.log('حذف حساب موظف نهائيًا', entity: 'user:${u['username']}');
    return 'deleted';
  }
}
