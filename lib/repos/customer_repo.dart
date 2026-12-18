import '../core/format.dart';
import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';
import 'shift_repo.dart';

class Tier {
  final String name;
  final int level; // 0..3
  const Tier(this.name, this.level);
}

/// نتيجة حذف باقة (v1.3.7) — بلا تعديل schema وبلا مسح سجل أي عميل:
/// deleted = لم تُبع أبدًا فحُذفت نهائيًا، archived = لها اشتراكات منتهية
/// فقط فأُوقفت عن البيع (active=0) وبقيت لسجل العملاء،
/// blocked = لها اشتراكات نشطة فلم يتغيّر شيء.
enum PackageDeleteOutcome { deleted, archived, blocked }

class PackageDeleteResult {
  final PackageDeleteOutcome outcome;

  /// عدد الاشتراكات النشطة وقت المحاولة (سبب الرفض عند blocked).
  final int activeCount;

  /// رسالة عربية جاهزة للعرض على المستخدم كما هي.
  final String message;
  const PackageDeleteResult(this.outcome, {required this.activeCount, required this.message});
}

class CustomerRepo {
  static int _now() => DateTime.now().millisecondsSinceEpoch;

  static Tier tierOf(int points) {
    if (points >= Settings.getI('tier_vip')) return const Tier(kLabelVip, 3);
    if (points >= Settings.getI('tier_gold')) return const Tier('ذهبي', 2);
    if (points >= Settings.getI('tier_silver')) return const Tier('فضي', 1);
    return const Tier('برونزي', 0);
  }

  /// العملاء الظاهرون فقط — المؤرشف (محذوف ناعمًا) لا يظهر في أي قائمة/اختيار.
  static Future<List<Map<String, Object?>>> all({String? q}) {
    if (q == null || q.trim().isEmpty) {
      return AppDb.db.query('customers', where: 'archived = 0', orderBy: 'name');
    }
    final like = '%${q.trim()}%';
    return AppDb.db.query('customers',
        where: 'archived = 0 AND (name LIKE ? OR phone LIKE ?)',
        whereArgs: [like, like],
        orderBy: 'name');
  }

  static Future<Map<String, Object?>?> byId(int id) async {
    final r = await AppDb.db.query('customers', where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : r.first;
  }

  static Future<int> create(String name, String? phone) => AppDb.db.insert('customers', {
        'name': name.trim(),
        'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
        'created_at': _now(),
      });

  static Future<void> update(int id, String name, String? phone) async {
    final before = await byId(id);
    final values = {
      'name': name.trim(),
      'phone': (phone ?? '').trim().isEmpty ? null : phone!.trim(),
    };
    await AppDb.db.update('customers', values, where: 'id = ?', whereArgs: [id]);
    await Audit.log('تعديل عميل', entity: 'customer:$id', before: before, after: values);
  }

  /// حذف عميل (v1.3.7) بنمط حذف الـ Partition/المنتج: من له سجل
  /// (جلسات/فواتير/حركات رصيد/باقات/بطولات أو نقاط/إنفاق) يُؤرشَف
  /// (يختفي من القوائم ويبقى سجله للتقارير)، ومن لم يُستخدم يُحذف نهائيًا.
  /// ممنوع أصلًا إن عليه جلسة مفتوحة أو رصيد موجب أو باقة نشطة متبقية —
  /// دي فلوس/حق للعميل لازم تتسوّى الأول. النتيجة: 'deleted' أو 'archived'.
  static Future<String> deleteOrArchive(int id) async {
    final c = await byId(id);
    if (c == null) throw Exception('العميل غير موجود');
    Future<int> count(String sql) async =>
        toI((await AppDb.db.rawQuery(sql, [id])).first['c']);
    if (await count(
            "SELECT COUNT(*) c FROM sessions WHERE customer_id = ? AND status IN ('active','paused','ended')") >
        0) {
      throw Exception('لا يمكن حذف عميل عليه جلسة مفتوحة — أنهِ الجلسة وسوِّ فاتورتها أولًا');
    }
    if (toD(c['balance']) > 0) {
      throw Exception('للعميل رصيد ${egp(toD(c['balance']))} — سوِّ الرصيد (تسوية رصيد) قبل الحذف');
    }
    if (await count(
            "SELECT COUNT(*) c FROM customer_packages WHERE customer_id = ? AND status = 'active' "
            'AND (remaining_minutes > 0 OR remaining_credit > 0) '
            'AND (expires_at IS NULL OR expires_at > ${DateTime.now().millisecondsSinceEpoch})') >
        0) {
      throw Exception('للعميل باقة نشطة متبقية — استهلكها أو انتظر انتهاءها قبل الحذف');
    }
    var history = toI(c['loyalty_points']) > 0 ||
        toD(c['total_spent']) > 0 ||
        toI(c['total_minutes']) > 0;
    if (!history) {
      for (final t in ['sessions', 'invoices', 'balance_tx', 'customer_packages', 'tournament_players']) {
        if (await count('SELECT COUNT(*) c FROM $t WHERE customer_id = ?') > 0) {
          history = true;
          break;
        }
      }
    }
    if (history) {
      await AppDb.db.update('customers', {'archived': 1}, where: 'id = ?', whereArgs: [id]);
      await Audit.log('أرشفة عميل', entity: 'customer:$id', before: c);
      return 'archived';
    }
    await AppDb.db.delete('customers', where: 'id = ?', whereArgs: [id]);
    await Audit.log('حذف عميل نهائيًا', entity: 'customer:$id', before: c);
    return 'deleted';
  }

  static Future<List<Map<String, Object?>>> sessionsOf(int id) => AppDb.db.rawQuery('''
      SELECT s.*, p.name AS partition_name FROM sessions s JOIN partitions p ON p.id = s.partition_id
      WHERE s.customer_id = ? AND s.status = 'paid' ORDER BY s.start_ts DESC LIMIT 100''', [id]);

  static Future<List<Map<String, Object?>>> balanceTx(int id) => AppDb.db
      .query('balance_tx', where: 'customer_id = ?', whereArgs: [id], orderBy: 'ts DESC', limit: 100);

  // ===== الرصيد المدفوع مسبقًا =====
  /// شحن رصيد: يدخل الخزنة (نقدي) في وردية المستخدم الحالية.
  static Future<void> topUp(int customerId, double amount, int userId, {double promo = 0, bool cash = true}) async {
    if (amount <= 0) throw Exception('المبلغ غير صحيح');
    final shift = cash ? await ShiftRepo.openShiftFor(userId) : null;
    if (cash && shift == null) throw Exception('افتح وردية أولًا لتسجيل المبلغ النقدي');
    await AppDb.db.transaction((t) async {
      await t.rawUpdate('UPDATE customers SET balance = balance + ? WHERE id = ?', [amount + promo, customerId]);
      await t.insert('balance_tx', {
        'customer_id': customerId, 'amount': amount, 'kind': 'topup', 'note': 'شحن رصيد', 'user_id': userId, 'ts': _now(),
      });
      if (promo > 0) {
        await t.insert('balance_tx', {
          'customer_id': customerId, 'amount': promo, 'kind': 'promo', 'note': 'رصيد إضافي ترويجي', 'user_id': userId, 'ts': _now(),
        });
      }
      if (shift != null) {
        await ShiftRepo.addMovement(shift['id'] as int, 'receipt', amount, userId, note: 'شحن رصيد عميل', ex: t);
      }
    });
  }

  /// تعديل رصيد يدوي (مدير فقط) — يسجل في التدقيق، ولا رصيد سالب.
  static Future<void> adjust(int customerId, double delta, String note, int userId) async {
    final c = await byId(customerId);
    if (c == null) return;
    if (toD(c['balance']) + delta < 0) throw Exception('لا يمكن أن يصبح الرصيد سالبًا');
    await AppDb.db.transaction((t) async {
      await t.rawUpdate('UPDATE customers SET balance = balance + ? WHERE id = ?', [delta, customerId]);
      await t.insert('balance_tx', {
        'customer_id': customerId, 'amount': delta, 'kind': 'adjust', 'note': note, 'user_id': userId, 'ts': _now(),
      });
    });
    await Audit.log('تعديل رصيد عميل', entity: 'customer:$customerId', after: {'delta': delta, 'note': note});
  }

  // ===== الباقات =====
  static Future<List<Map<String, Object?>>> packages({bool onlyActive = false}) =>
      AppDb.db.query('packages',
          where: onlyActive ? 'active = 1 AND archived = 0' : 'archived = 0',
          orderBy: 'kind, name');

  static Future<int> createPackage({
    required String name,
    required String kind,
    required double price,
    double hours = 0,
    double credit = 0,
    int? validDays,
    String? rules,
  }) async {
    final id = await AppDb.db.insert('packages', {
      'name': name, 'kind': kind, 'price': price, 'hours': hours, 'credit': credit,
      'valid_days': validDays, 'rules': rules, 'active': 1,
    });
    await Audit.log('إضافة باقة', entity: 'package:$id', after: {'name': name, 'price': price});
    return id;
  }

  static Future<void> togglePackage(int id, bool active) =>
      AppDb.db.update('packages', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  /// حذف باقة (v1.3.7): customer_packages.package_id مربوط بـ packages
  /// بمفتاح خارجي، فالحذف النهائي مستحيل مع أي اشتراك قديم — ولا نمسح
  /// سجل عميل أبدًا. لذلك: بلا اشتراكات أصلًا = حذف نهائي؛ اشتراكات
  /// نشطة (متبقٍّ وغير منتهية) = رفض واضح بعددها ولا يتغيّر شيء؛
  /// اشتراكات منتهية/مستهلكة فقط = إيقاف نهائي عن البيع (active=0)
  /// حفاظًا على سجل العملاء، وتبقى ظاهرة باهتة ويمكن إعادة تفعيلها.
  /// العدّ والتنفيذ في معاملة واحدة حتى لا يتغيّر العدد بينهما.
  static Future<PackageDeleteResult> deletePackage(int id) async {
    late Map<String, Object?> pkg;
    late PackageDeleteResult result;
    await AppDb.db.transaction((t) async {
      final rows = await t.query('packages', where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) throw Exception('الباقة غير موجودة');
      pkg = rows.first;
      Future<int> count(String sql, [List<Object?>? args]) async =>
          toI((await t.rawQuery(sql, args ?? [id])).first['c']);
      final active = await count(
          "SELECT COUNT(*) c FROM customer_packages WHERE package_id = ? AND status = 'active' "
          'AND (remaining_minutes > 0 OR remaining_credit > 0) '
          'AND (expires_at IS NULL OR expires_at > ?)',
          [id, _now()]);
      if (active > 0) {
        result = PackageDeleteResult(PackageDeleteOutcome.blocked,
            activeCount: active,
            message: 'لا يمكن حذف باقة «${pkg['name']}» — عدد الاشتراكات النشطة عليها: $active. '
                'انتظر انتهاءها أو استهلاكها ثم احذفها، أو أوقفها عن البيع من زر الإيقاف.');
        return;
      }
      final total = await count('SELECT COUNT(*) c FROM customer_packages WHERE package_id = ?');
      if (total == 0) {
        await t.delete('packages', where: 'id = ?', whereArgs: [id]);
        result = PackageDeleteResult(PackageDeleteOutcome.deleted,
            activeCount: 0, message: 'تم حذف باقة «${pkg['name']}» نهائيًا');
      } else {
        await t.update('packages', {'active': 0, 'archived': 1}, where: 'id = ?', whereArgs: [id]);
        result = PackageDeleteResult(PackageDeleteOutcome.archived,
            activeCount: 0,
            message: 'تم حذف باقة «${pkg['name']}» من القائمة — اشتراكاتها السابقة المنتهية محفوظة في سجل العملاء');
      }
    });
    final action = switch (result.outcome) {
      PackageDeleteOutcome.deleted => 'حذف باقة نهائيًا',
      PackageDeleteOutcome.archived => 'أرشفة باقة لها اشتراكات منتهية',
      PackageDeleteOutcome.blocked => 'محاولة حذف باقة مرفوضة لاشتراكات نشطة',
    };
    await Audit.log(action,
        entity: 'package:$id', before: pkg, after: {'active_subscriptions': result.activeCount});
    final diagMsg = '$action: «${pkg['name']}» (نشطة: ${result.activeCount})';
    if (result.outcome == PackageDeleteOutcome.blocked) {
      await Diag.warn('packages', diagMsg);
    } else {
      await Diag.info('packages', diagMsg);
    }
    return result;
  }

  /// بيع باقة لعميل: تُضاف ساعاتها/رصيدها، ويُسجَّل المبلغ نقدًا في الخزنة.
  static Future<void> sellPackage(int customerId, int packageId, int userId) async {
    final shift = await ShiftRepo.openShiftFor(userId);
    if (shift == null) throw Exception('افتح وردية أولًا لتسجيل المبلغ');
    final pr = await AppDb.db.query('packages', where: 'id = ?', whereArgs: [packageId], limit: 1);
    if (pr.isEmpty) throw Exception('الباقة غير موجودة');
    final p = pr.first;
    final days = p['valid_days'];
    await AppDb.db.transaction((t) async {
      await t.insert('customer_packages', {
        'customer_id': customerId,
        'package_id': packageId,
        'remaining_minutes': (toD(p['hours']) * 60).round(),
        'remaining_credit': toD(p['credit']),
        'expires_at': days == null ? null : DateTime.now().add(Duration(days: toI(days))).millisecondsSinceEpoch,
        'status': 'active',
        'created_at': _now(),
      });
      if (toD(p['credit']) > 0) {
        await t.rawUpdate('UPDATE customers SET balance = balance + ? WHERE id = ?', [toD(p['credit']), customerId]);
        await t.insert('balance_tx', {
          'customer_id': customerId, 'amount': toD(p['credit']), 'kind': 'package', 'note': 'باقة ${p['name']}',
          'user_id': userId, 'ts': _now(),
        });
      }
      await ShiftRepo.addMovement(shift['id'] as int, 'receipt', toD(p['price']), userId,
          note: 'بيع باقة ${p['name']}', ex: t);
    });
  }

  static Future<List<Map<String, Object?>>> activePackagesOf(int customerId) => AppDb.db.rawQuery('''
      SELECT cp.*, p.name AS package_name FROM customer_packages cp JOIN packages p ON p.id = cp.package_id
      WHERE cp.customer_id = ? AND cp.status = 'active' AND cp.remaining_minutes > 0
        AND (cp.expires_at IS NULL OR cp.expires_at > ?)
      ORDER BY cp.created_at''', [customerId, _now()]);

  static Future<List<Map<String, Object?>>> allCustomerPackages() => AppDb.db.rawQuery('''
      SELECT cp.*, p.name AS package_name, c.name AS customer_name FROM customer_packages cp
      JOIN packages p ON p.id = cp.package_id JOIN customers c ON c.id = cp.customer_id
      WHERE c.archived = 0
      ORDER BY cp.created_at DESC LIMIT 200''');

  // ===== الولاء =====
  static Future<List<Map<String, Object?>>> rewards({bool onlyActive = false}) =>
      AppDb.db.query('rewards', where: onlyActive ? 'active = 1' : null, orderBy: 'points_cost');

  static Future<void> createReward(String name, int points, double creditValue) =>
      AppDb.db.insert('rewards', {'name': name, 'points_cost': points, 'credit_value': creditValue, 'active': 1});

  static Future<void> toggleReward(int id, bool active) =>
      AppDb.db.update('rewards', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  /// استبدال مكافأة: تُخصم النقاط وتتحول لرصيد في حساب العميل.
  static Future<void> redeem(int customerId, int rewardId, int userId) async {
    await AppDb.db.transaction((t) async {
      final c = (await t.query('customers', where: 'id = ?', whereArgs: [customerId])).first;
      final r = (await t.query('rewards', where: 'id = ?', whereArgs: [rewardId])).first;
      final cost = toI(r['points_cost']);
      if (toI(c['loyalty_points']) < cost) throw Exception('نقاط العميل غير كافية');
      await t.rawUpdate('UPDATE customers SET loyalty_points = loyalty_points - ?, balance = balance + ? WHERE id = ?',
          [cost, r['credit_value'], customerId]);
      await t.insert('balance_tx', {
        'customer_id': customerId, 'amount': r['credit_value'], 'kind': 'reward', 'note': 'مكافأة: ${r['name']}',
        'user_id': userId, 'ts': _now(),
      });
    });
  }
}
