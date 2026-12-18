import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../core/format.dart';
import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';
import '../services/loyalty.dart';
import '../services/pricing.dart';
import 'maintenance_repo.dart';
import 'partition_repo.dart';
import 'shift_repo.dart';

class SType {
  static const payg = 'payg';
  static const fixed = 'fixed';
  static const open = 'open';
  static const package = 'package';
  static const vip = 'vip';
  static const multi = 'multi';

  static String label(String t) => switch (t) {
        payg => kLabelPayg,
        fixed => 'مدة محددة',
        open => 'جلسة مفتوحة',
        package => 'من باقة',
        vip => kLabelVip,
        multi => kLabelMulti,
        _ => t,
      };
}

class CartLine {
  final int? productId;
  final String name;
  final double price;
  final double qty;
  const CartLine(this.productId, this.name, this.price, this.qty);
}

class SessionRepo {
  static int _now() => DateTime.now().millisecondsSinceEpoch;

  /// كل الجلسات غير المسوّاة (نشطة / متوقفة / منتهية بانتظار الدفع)
  static Future<List<Map<String, Object?>>> openSessions() => AppDb.db.rawQuery('''
      SELECT s.*, c.name AS customer_name, u.username AS staff
      FROM sessions s
      LEFT JOIN customers c ON c.id = s.customer_id
      LEFT JOIN users u ON u.id = s.user_id
      WHERE s.status IN ('active','paused','ended')''');

  static Future<Map<String, Object?>?> byId(int id) async {
    final r = await AppDb.db.rawQuery('''
      SELECT s.*, c.name AS customer_name, p.name AS partition_name, u.username AS staff
      FROM sessions s
      LEFT JOIN customers c ON c.id = s.customer_id
      LEFT JOIN partitions p ON p.id = s.partition_id
      LEFT JOIN users u ON u.id = s.user_id
      WHERE s.id = ?''', [id]);
    return r.isEmpty ? null : r.first;
  }

  static int elapsedOf(Map<String, Object?> s, int nowMs) => Pricing.elapsedSeconds(
        startMs: toI(s['start_ts']),
        endMs: s['end_ts'] == null ? null : toI(s['end_ts']),
        nowMs: nowMs,
        pausedTotalMs: toI(s['paused_total_ms']),
        pausedAtMs: s['paused_at'] == null ? null : toI(s['paused_at']),
      );

  /// سعر الساعة الفردي للوحدة بعد سعر الذروة (إن فعّله الأدمن).
  static double baseHourly(Map<String, Object?> partition) =>
      _applyPeak(PartitionRepo.hourlyOf(partition));

  /// سعر ساعة اللعب الجماعي (Multi) من الإعدادات — بعد سعر الذروة أيضًا.
  /// افتراضيًا يساوي السعر الفردي، فلا يتغير أي سعر قبل أن يضبطه الأدمن.
  static double multiHourly() => _applyPeak(Settings.getD('multi_hourly'));

  static double _applyPeak(double base) {
    if (!Settings.getB('peak_enabled')) return base;
    final h = DateTime.now().hour;
    final from = Settings.getI('peak_from'), to = Settings.getI('peak_to');
    final inPeak = from <= to ? (h >= from && h < to) : (h >= from || h < to);
    if (inPeak) return base * (1 + Settings.getD('peak_extra_percent') / 100);
    return base;
  }

  /// سعر الساعة المطبّق على جلسة: 1–2 لاعب = Single (السعر الفردي + زيادة الجماعي
  /// القديمة إن وُجدت)، 3–4 لاعبين = Multi (سعر Multi من الإعدادات).
  static double hourlyFor(Map<String, Object?> partition, int players) =>
      Pricing.isMultiPlayers(players) ? multiHourly() : Pricing.effectiveHourly(baseHourly(partition), players, Settings.policy());

  /// تحقق خالص (بدون قاعدة بيانات) من مدخلات بدء الجلسة — قابل للاختبار.
  /// يعيد رسالة الخطأ أو null إن كانت المدخلات سليمة.
  static String? validateStart({
    required String type,
    required int players,
    int? plannedMinutes,
    int? customerPackageId,
  }) {
    if (players < 1 || players > Pricing.maxPlayers) {
      return 'عدد اللاعبين من 1 إلى ${Pricing.maxPlayers}';
    }
    if (type == SType.multi && players < 3) return 'الجلسة الجماعية تحتاج 3 أو 4 لاعبين';
    if (type == SType.fixed && (plannedMinutes == null || plannedMinutes <= 0)) {
      return 'حدد مدة الجلسة';
    }
    if (type == SType.package && customerPackageId == null) return 'اختر باقة العميل';
    return null;
  }

  // ===== أيدي التحكم — قاعدة v1.3.6 =====
  /// عدد أيدي التحكم السليمة التي تحتاجها الجلسة = عدد خانات الدراعات
  /// التي تستخدمها فعلًا = min(عدد اللاعبين، 2)، لأن الوحدة لها خانتا
  /// دراع كحد أقصى؛ لاعبو Multi (3–4) يتشاركون الدراعين.
  static int requiredControllers(int players) => players < 2 ? players : 2;

  /// قاعدة بدء الجلسة (v1.3.6): الأيدي المعطّلة لا تُسلَّم — تُسقط من
  /// القائمة، والجلسة تبدأ إن بقي عدد سليم يكفي اللاعبين؛ وإلا تُرفض
  /// برسالة واضحة. أمثلة: لاعب واحد + [معطّل، سليم] = [سليم]؛
  /// لاعبان + [معطّل، سليم] = خطأ؛ 4 لاعبين + [سليم، سليم] = الاثنان.
  static List<int> resolveStartControllers({
    required List<Map<String, Object?>> rows,
    required List<int> chosenIds,
    required int players,
  }) {
    final byId = {for (final r in rows) r['id'] as int: r};
    for (final id in chosenIds) {
      if (!byId.containsKey(id)) throw Exception('يد التحكم غير موجودة');
    }
    final working = [for (final id in chosenIds) if (byId[id]!['status'] == 'ok') id];
    final need = requiredControllers(players);
    if (working.length < need) {
      throw Exception(
          'أيدي التحكم السليمة (${working.length}) أقل من المطلوب ($need) لعدد اللاعبين ($players) — بدّل العطلانة ببديلة سليمة أو قلّل عدد اللاعبين');
    }
    return working;
  }

  // ===== بدء الجلسة =====
  static Future<int> start({
    required int partitionId,
    required String type,
    required int userId,
    int players = 1,
    int? plannedMinutes,
    int? customerId,
    int? customerPackageId,
    List<int>? controllerIds,
  }) async {
    final p = await PartitionRepo.byId(partitionId);
    if (p == null || p['archived'] == 1) throw Exception('الوحدة غير موجودة');
    if (p['status'] == 'disabled') throw Exception('هذه الوحدة معطّلة');
    if (p['status'] == 'maintenance') throw Exception('هذه الوحدة في الصيانة — لا تُفتح عليها جلسات');
    if (await PartitionRepo.hasOpenSession(partitionId)) {
      throw Exception('يوجد جلسة قائمة على هذه الوحدة بالفعل');
    }
    final inputError = validateStart(
      type: type,
      players: players,
      plannedMinutes: plannedMinutes,
      customerPackageId: customerPackageId,
    );
    if (inputError != null) throw Exception(inputError);
    if (type == SType.package) {
      if (customerPackageId == null) throw Exception('اختر باقة العميل');
      final cp = await AppDb.db.query('customer_packages', where: 'id = ?', whereArgs: [customerPackageId]);
      if (cp.isEmpty || cp.first['status'] != 'active' || toI(cp.first['remaining_minutes']) <= 0) {
        throw Exception('الباقة منتهية أو لا يوجد بها رصيد ساعات');
      }
      final exp = cp.first['expires_at'];
      if (exp != null && toI(exp) < _now()) throw Exception('انتهت صلاحية الباقة');
    }

    final policy = Settings.policy();
    final hourly = hourlyFor(p, players);
    final shift = await ShiftRepo.openShiftFor(userId);

    // أيدي التحكم (v1.3.1، قاعدة v1.3.6): المختارة في النافذة، وإلا
    // الافتراضية المعيّنة للوحدة. المعطّلة تُسقط من القائمة، والجلسة تبدأ
    // إن بقي عدد سليم يكفي اللاعبين (انظر resolveStartControllers).
    final chosen = (controllerIds ?? const []).where((e) => e > 0).toList();
    final List<Map<String, Object?>> ctrlRows;
    final List<int> chosenIds;
    if (chosen.isEmpty) {
      final defaults = await MaintenanceRepo.controllersForPartition(partitionId);
      ctrlRows = defaults;
      chosenIds = [for (final c in defaults.take(2)) c['id'] as int];
    } else {
      ctrlRows = await AppDb.db.query(
          'controllers', where: 'id IN (${chosen.map((_) => '?').join(',')})', whereArgs: chosen);
      chosenIds = chosen;
    }
    final ctrlIds = resolveStartControllers(rows: ctrlRows, chosenIds: chosenIds, players: players);

    final id = await AppDb.db.insert('sessions', {
      'partition_id': partitionId,
      'type': type,
      'customer_id': customerId,
      'customer_package_id': customerPackageId,
      'controller_ids': jsonEncode(ctrlIds),
      'user_id': userId,
      'shift_id': shift?['id'],
      'players': players,
      'start_ts': _now(),
      'planned_minutes': type == SType.fixed ? plannedMinutes : null,
      'hourly_snapshot': hourly,
      'policy_snapshot': policy.encode(),
      'status': 'active',
    });
    return id;
  }

  static Future<void> pause(int id) async {
    final s = await byId(id);
    if (s == null || s['status'] != 'active') return;
    await AppDb.db.update('sessions', {'status': 'paused', 'paused_at': _now()}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> resume(int id) async {
    final s = await byId(id);
    if (s == null || s['status'] != 'paused') return;
    final add = _now() - toI(s['paused_at']);
    await AppDb.db.update(
      'sessions',
      {'status': 'active', 'paused_at': null, 'paused_total_ms': toI(s['paused_total_ms']) + add},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Future<void> extend(int id, int minutes) async {
    final s = await byId(id);
    if (s == null || s['type'] != SType.fixed || s['status'] == 'ended') {
      throw Exception('التمديد متاح للجلسات محددة المدة الجارية فقط');
    }
    await AppDb.db.update('sessions',
        {'planned_minutes': toI(s['planned_minutes']) + minutes, 'alerted': 0}, where: 'id = ?', whereArgs: [id]);
  }

  /// إنهاء الجلسة وحساب مبلغها حسب نوعها وسياستها المحفوظة (Price Snapshot).
  static Future<void> end(int id) async {
    await AppDb.db.transaction((t) async {
      final r = await t.query('sessions', where: 'id = ?', whereArgs: [id], limit: 1);
      if (r.isEmpty) return;
      final s = Map<String, Object?>.from(r.first);
      if (s['status'] == 'ended' || s['status'] == 'paid') return;
      final now = _now();
      if (s['status'] == 'paused') {
        s['paused_total_ms'] = toI(s['paused_total_ms']) + (now - toI(s['paused_at']));
        s['paused_at'] = null;
      }
      final secs = Pricing.elapsedSeconds(
          startMs: toI(s['start_ts']), endMs: now, nowMs: now, pausedTotalMs: toI(s['paused_total_ms']));
      final policy = PricingPolicy.decode(s['policy_snapshot'] as String);
      final hourly = toD(s['hourly_snapshot']);
      var billed = Pricing.billedMinutes(secs, policy);
      double amount;
      var pkgUsed = 0;
      var overtimeMinutes = 0;
      var overtimeAmount = 0.0;
      switch (s['type']) {
        case SType.fixed:
          // الوقت الإضافي (v1.3.3، القسم 7.3): الأساسي = المدة المخططة بسعر
          // الساعة، وأي دقيقة زيادة تُحسب في بلوكات 15 دقيقة مبدوءة.
          // الدقائق الكاملة الفعلية هي الأساس — خطوة تقريب السياسة لا تؤثر هنا.
          final planned = toI(s['planned_minutes']);
          final elapsedMin = secs ~/ 60;
          final base = Pricing.playAmount(planned, hourly, PricingPolicy(rounding: 'minute'));
          if (elapsedMin > planned) {
            overtimeMinutes = elapsedMin - planned;
            overtimeAmount = Pricing.overtimeAmount(overtimeMinutes: overtimeMinutes, hourlyEgp: hourly);
            amount = base + overtimeAmount;
            billed = elapsedMin;
          } else {
            amount = base;
            billed = planned;
          }
          break;
        case SType.package:
          final cp = await t.query('customer_packages', where: 'id = ?', whereArgs: [s['customer_package_id']]);
          final remaining = cp.isEmpty ? 0 : toI(cp.first['remaining_minutes']);
          pkgUsed = billed < remaining ? billed : remaining;
          final excess = billed - pkgUsed;
          amount = excess > 0 ? Pricing.playAmount(excess, hourly, PricingPolicy(rounding: 'minute')) : 0;
          if (cp.isNotEmpty) {
            final left = remaining - pkgUsed;
            await t.update('customer_packages', {'remaining_minutes': left, 'status': left <= 0 ? 'used' : 'active'},
                where: 'id = ?', whereArgs: [s['customer_package_id']]);
          }
          break;
        default:
          amount = Pricing.playAmount(billed, hourly, policy);
      }
      await t.update(
        'sessions',
        {
          'status': 'ended',
          'end_ts': now,
          'paused_total_ms': s['paused_total_ms'],
          'paused_at': null,
          'play_amount': amount,
          'billed_minutes': billed,
          'package_minutes_used': pkgUsed,
          'overtime_minutes': overtimeMinutes,
          'overtime_amount': overtimeAmount,
          'overtime_charged': 1,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  static Future<void> markAlerted(int id) =>
      AppDb.db.update('sessions', {'alerted': 1}, where: 'id = ?', whereArgs: [id]);

  // ===== منتجات الجلسة =====
  static Future<List<Map<String, Object?>>> items(int sessionId) =>
      AppDb.db.query('session_items', where: 'session_id = ?', whereArgs: [sessionId], orderBy: 'ts');

  static Future<double> itemsTotal(int sessionId) async {
    final r = await AppDb.db.rawQuery(
        'SELECT IFNULL(SUM(price * qty),0) t FROM session_items WHERE session_id = ?', [sessionId]);
    return toD(r.first['t']);
  }

  /// السعر يُؤخذ دائمًا من تعريف الأدمن — لا سعر حر.
  static Future<void> addItem(int sessionId, int productId, double qty, int userId) async {
    await AppDb.db.transaction((t) async {
      final s = await t.query('sessions', where: 'id = ?', whereArgs: [sessionId], limit: 1);
      if (s.isEmpty || s.first['status'] == 'paid') throw Exception('الجلسة مسوّاة بالفعل');
      final pr = await t.query('products', where: 'id = ? AND active = 1', whereArgs: [productId], limit: 1);
      if (pr.isEmpty) throw Exception('المنتج غير متاح');
      final p = pr.first;
      if (toI(p['track_stock']) == 1 && toD(p['stock']) < qty) {
        throw Exception('المخزون غير كافٍ (المتاح ${num2(toD(p['stock']))})');
      }
      await t.insert('session_items', {
        'session_id': sessionId,
        'product_id': productId,
        'name': p['name'],
        'price': p['sale_price'],
        'qty': qty,
        'ts': _now(),
      });
      if (toI(p['track_stock']) == 1) await _deduct(t, productId, qty, userId, 'بيع');
    });
  }

  static Future<void> _deduct(DatabaseExecutor t, int productId, double qty, int userId, String reason) async {
    await t.rawUpdate('UPDATE products SET stock = stock - ? WHERE id = ?', [qty, productId]);
    await t.insert('stock_moves', {
      'product_id': productId,
      'kind': 'sale',
      'qty': qty,
      'reason': reason,
      'user_id': userId,
      'ts': _now(),
    });
  }

  static Future<void> removeItem(int itemId, int userId) async {
    await AppDb.db.transaction((t) async {
      final r = await t.query('session_items', where: 'id = ?', whereArgs: [itemId], limit: 1);
      if (r.isEmpty) return;
      final it = r.first;
      await t.delete('session_items', where: 'id = ?', whereArgs: [itemId]);
      final pid = it['product_id'];
      if (pid != null) {
        final pr = await t.query('products', where: 'id = ?', whereArgs: [pid], limit: 1);
        if (pr.isNotEmpty && toI(pr.first['track_stock']) == 1) {
          await t.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?', [it['qty'], pid]);
          await t.insert('stock_moves', {
            'product_id': pid,
            'kind': 'return',
            'qty': it['qty'],
            'reason': 'حذف من الجلسة',
            'user_id': userId,
            'ts': _now(),
          });
        }
      }
    });
  }

  // ===== الدفع وإصدار الفاتورة =====
  /// method: cash | electronic | mixed | balance | points | free | package
  /// package: ساعات باقة العميل تغطي جزءًا من مدة الجلسة والباقي نقدي
  /// (19 ديسمبر 2026) — customerPackageId يحدد باقة العميل المستخدمة.
  /// pointsUsed: عدد نقاط الولاء المستخدمة (0 = بدون نقاط). قيمتها تُحسب
  /// من قاعدة الأدمن (كل X نقطة = Y جنيه) وتُخصم من رصيد نقاط العميل.
  static Future<int> checkout({
    required int sessionId,
    required int userId,
    required String userRole,
    required String method,
    double discount = 0,
    String? discountReason,
    double cashPart = 0,
    int pointsUsed = 0,
    // v1.3.3: اختيار تحصيل الوقت الإضافي أو الإعفاء منه (الافتراضي تحصيل)،
    // والمبلغ المقدَّم نقدًا + كيفية التعامل مع الباقي ('wallet' | 'cash').
    bool chargeOvertime = true,
    double? tendered,
    String? changeAction,
    int? customerPackageId,
  }) async {
    final shift = await ShiftRepo.openShiftFor(userId);
    if (shift == null) throw Exception('افتح وردية أولًا من شاشة الورديات قبل تسجيل الدفع');
    late int invoiceId;
    var waivedMinutes = 0;
    var waivedOvertime = 0.0;
    var changeToWallet = 0.0;
    var pkgCoveredMinutes = 0;
    var pkgCoveredAmount = 0.0;
    await AppDb.db.transaction((t) async {
      final rs = await t.query('sessions', where: 'id = ?', whereArgs: [sessionId], limit: 1);
      if (rs.isEmpty) throw Exception('الجلسة غير موجودة');
      final s = rs.first;
      if (s['status'] != 'ended') throw Exception('أنهِ الجلسة أولًا');
      final play = toD(s['play_amount']);
      final overtimeMinutes = toI(s['overtime_minutes']);
      final overtimeAmount = toD(s['overtime_amount']);
      // الأساسي = المبلغ المحفوظ − الوقت الإضافي؛ اختيار التحصيل/الإعفاء
      // يحدد ما يدخل في الإجمالي فعلًا.
      final chargedPlay = play - overtimeAmount + (chargeOvertime ? overtimeAmount : 0);
      final ir = await t.rawQuery('SELECT IFNULL(SUM(price * qty),0) t FROM session_items WHERE session_id = ?', [sessionId]);
      final items = toD(ir.first['t']);
      if (discount < 0 || discount > chargedPlay + items) throw Exception('قيمة الخصم غير صحيحة');
      var total = Pricing.invoiceTotal(chargedPlay, items, discount);
      // دفع بساعات الباقة جزئيًا: المتاح يغطي من مدة الجلسة بقدره،
      // وقيمته بسعر ساعة الجلسة، والباقي يُدفع نقديًا. جلسة الباقة
      // نفسها خصمت ساعاتها عند الإنهاء فلا تُخصم مرتين.
      if (method == 'package') {
        if (s['type'] == SType.package) {
          throw Exception('جلسة الباقة خصمت ساعاتها عند الإنهاء بالفعل');
        }
        if (customerPackageId == null) throw Exception('اختر باقة العميل');
        final cp = await t.query('customer_packages',
            where: 'id = ?', whereArgs: [customerPackageId], limit: 1);
        if (cp.isEmpty ||
            cp.first['status'] != 'active' ||
            toI(cp.first['remaining_minutes']) <= 0) {
          throw Exception('الباقة منتهية أو لا يوجد بها رصيد ساعات');
        }
        if (s['customer_id'] == null ||
            toI(cp.first['customer_id']) != toI(s['customer_id'])) {
          throw Exception('هذه الباقة ليست لعميل الجلسة');
        }
        final exp = cp.first['expires_at'];
        if (exp != null && toI(exp) < _now()) {
          throw Exception('انتهت صلاحية الباقة');
        }
        final billed = toI(s['billed_minutes']);
        final remaining = toI(cp.first['remaining_minutes']);
        pkgCoveredMinutes = billed < remaining ? billed : remaining;
        pkgCoveredAmount = Pricing.playAmount(pkgCoveredMinutes,
            toD(s['hourly_snapshot']), PricingPolicy(rounding: 'minute'));
        if (pkgCoveredAmount > chargedPlay) pkgCoveredAmount = chargedPlay;
        total = round2(total - pkgCoveredAmount);
        if (total < 0) total = 0;
        final left = remaining - pkgCoveredMinutes;
        await t.update(
            'customer_packages',
            {
              'remaining_minutes': left,
              'status': left <= 0 ? 'used' : 'active',
            },
            where: 'id = ?',
            whereArgs: [customerPackageId]);
      }
      if (!chargeOvertime && overtimeAmount > 0) {
        waivedMinutes = overtimeMinutes;
        waivedOvertime = overtimeAmount;
      }

      final custId = s['customer_id'];
      final pointsValue = Loyalty.pointsValue(pointsUsed);
      if (pointsUsed < 0) throw Exception('عدد النقاط غير صحيح');
      if (pointsUsed > 0) {
        if (!Loyalty.enabled) throw Exception('قاعدة استبدال النقاط غير مضبوطة');
        if (custId == null) throw Exception('الدفع بالنقاط يتطلب عميلًا مسجلًا');
        if (pointsValue > total + 0.001) throw Exception('قيمة النقاط أكبر من إجمالي الفاتورة');
      }
      double cash = 0, elec = 0, bal = 0;
      double? tenderedAmount;
      var changeDue = 0.0;
      var changeActionUsed = changeAction;
      switch (method) {
        case 'package':
        case 'cash':
          cash = total;
          if (tendered != null) {
            tenderedAmount = tendered;
            if (tendered > total) {
              changeDue = round2(tendered - total);
              if (changeAction == 'wallet') {
                if (custId == null) throw Exception('إضافة الباقي إلى المحفظة تتطلب عميلًا مسجلًا');
                cash = tendered; // كل النقدي يدخل الخزنة، والباقي يتحول رصيدًا للعميل
              } else {
                cash = total; // الباقي سُلِّم نقدًا للعميل
                changeActionUsed = 'cash';
              }
            } else if (tendered < total) {
              cash = tendered; // دفع ناقص — يُسجَّل بالمدفوع (الواجهة حذّرت الموظف أولًا)
            }
          }
          break;
        case 'electronic':
          elec = total;
          break;
        case 'mixed':
          if (cashPart < 0 || cashPart + pointsValue > total + 0.001) throw Exception('مبلغ النقدي غير صحيح');
          cash = cashPart;
          elec = total - cashPart - pointsValue;
          break;
        case 'balance':
          bal = total;
          break;
        case 'points':
          if (pointsValue + 0.001 < total) throw Exception('النقاط لا تغطي كامل المبلغ');
          break;
        default:
          if (total > 0) throw Exception('طريقة الدفع لا تغطي المبلغ');
      }
      if (pointsUsed > 0 && method != 'points' && method != 'mixed') {
        throw Exception('اختر الدفع بالنقاط أو مختلط مع النقاط');
      }
      if (bal > 0) {
        if (custId == null) throw Exception('الدفع من الرصيد يتطلب عميلًا مسجلًا');
        final c = await t.query('customers', where: 'id = ?', whereArgs: [custId]);
        if (toD(c.first['balance']) < bal) throw Exception('رصيد العميل غير كافٍ');
        await t.rawUpdate('UPDATE customers SET balance = balance - ? WHERE id = ?', [bal, custId]);
        await t.insert('balance_tx', {
          'customer_id': custId,
          'amount': -bal,
          'kind': 'payment',
          'note': 'فاتورة جلسة #$sessionId',
          'user_id': userId,
          'ts': _now(),
        });
      }

      if (pointsUsed > 0) {
        final c = await t.query('customers', where: 'id = ?', whereArgs: [custId]);
        if (c.isEmpty) throw Exception('العميل غير موجود');
        if (toI(c.first['loyalty_points']) < pointsUsed) throw Exception('نقاط العميل غير كافية');
        await t.rawUpdate('UPDATE customers SET loyalty_points = loyalty_points - ? WHERE id = ?', [pointsUsed, custId]);
      }

      invoiceId = await t.insert('invoices', {
        'session_id': sessionId,
        'customer_id': custId,
        'user_id': userId,
        'shift_id': shift['id'],
        'play_amount': round2(chargedPlay - pkgCoveredAmount),
        'items_amount': items,
        'discount': discount,
        'discount_reason': discountReason,
        'total': total,
        'method': method,
        'cash_amount': cash,
        'electronic_amount': elec,
        'balance_amount': bal,
        'points_used': pointsUsed,
        'points_amount': pointsValue,
        'overtime_minutes': overtimeMinutes,
        'overtime_amount': overtimeAmount,
        'overtime_charged': chargeOvertime ? 1 : 0,
        'tendered': tenderedAmount,
        'change_due': changeDue,
        'change_action': changeDue > 0 ? changeActionUsed : null,
        'created_at': _now(),
      });
      // الباقي إلى محفظة العميل: يتحول رصيدًا بعد إصدار الفاتورة.
      if (changeDue > 0 && changeActionUsed == 'wallet') {
        changeToWallet = changeDue;
        await t.rawUpdate('UPDATE customers SET balance = balance + ? WHERE id = ?', [changeDue, custId]);
        await t.insert('balance_tx', {
          'customer_id': custId,
          'amount': changeDue,
          'kind': 'change',
          'note': 'باقي فاتورة #$invoiceId',
          'user_id': userId,
          'ts': _now(),
        });
      }
      if (cash > 0) {
        await ShiftRepo.addMovement(shift['id'] as int, 'receipt', cash, userId,
            note: 'فاتورة #$invoiceId', invoiceId: invoiceId, ex: t);
      }
      await t.update(
          'sessions',
          {
            'status': 'paid',
            'overtime_charged': chargeOvertime ? 1 : 0,
            if (pkgCoveredMinutes > 0) ...{
              'customer_package_id': customerPackageId,
              'package_minutes_used':
                  toI(s['package_minutes_used']) + pkgCoveredMinutes,
            },
          },
          where: 'id = ?',
          whereArgs: [sessionId]);

      if (custId != null) {
        final minutes = toI(s['billed_minutes']);
        final pts = (minutes / 60 * Settings.getD('loyalty_pts_per_hour') + total / 10 * Settings.getD('loyalty_pts_per_10egp')).floor();
        await t.rawUpdate(
            'UPDATE customers SET total_minutes = total_minutes + ?, total_spent = total_spent + ?, loyalty_points = loyalty_points + ? WHERE id = ?',
            [minutes, total, pts, custId]);
      }
    });
    if (discount > 0) {
      await Audit.log('خصم على فاتورة', entity: 'invoice:$invoiceId', after: {'amount': discount, 'reason': discountReason});
    }
    if (pointsUsed > 0) {
      await Audit.log('دفع بالنقاط', entity: 'invoice:$invoiceId', after: {'points': pointsUsed, 'value': Loyalty.pointsValue(pointsUsed)});
    }
    if (waivedMinutes > 0) {
      await Audit.log('إعفاء من الوقت الإضافي', entity: 'invoice:$invoiceId', after: {'minutes': waivedMinutes, 'amount': waivedOvertime});
    }
    if (pkgCoveredMinutes > 0) {
      await Audit.log('دفع بساعات باقة',
          entity: 'invoice:$invoiceId',
          after: {'minutes': pkgCoveredMinutes, 'value': pkgCoveredAmount});
    }
    if (changeToWallet > 0) {
      await Audit.log('إضافة باقي إلى محفظة العميل', entity: 'invoice:$invoiceId', after: {'amount': changeToWallet});
    }
    return invoiceId;
  }

  /// بيع منتجات مباشر دون جلسة (عميل عابر).
  static Future<int> sellProducts({
    required List<CartLine> lines,
    required int userId,
    required String method,
    double cashPart = 0,
  }) async {
    if (lines.isEmpty) throw Exception('السلة فارغة');
    final shift = await ShiftRepo.openShiftFor(userId);
    if (shift == null) throw Exception('افتح وردية أولًا من شاشة الورديات قبل تسجيل الدفع');
    late int invoiceId;
    await AppDb.db.transaction((t) async {
      var total = 0.0;
      for (final l in lines) {
        total += l.price * l.qty;
        if (l.productId != null) {
          final pr = await t.query('products', where: 'id = ?', whereArgs: [l.productId], limit: 1);
          if (pr.isNotEmpty && toI(pr.first['track_stock']) == 1) {
            if (toD(pr.first['stock']) < l.qty) throw Exception('المخزون غير كافٍ لـ ${l.name}');
            await _deduct(t, l.productId!, l.qty, userId, 'بيع مباشر');
          }
        }
      }
      total = round2(total);
      double cash = 0, elec = 0;
      if (method == 'cash') {
        cash = total;
      } else if (method == 'electronic') {
        elec = total;
      } else {
        cash = cashPart;
        elec = total - cashPart;
      }
      invoiceId = await t.insert('invoices', {
        'user_id': userId,
        'shift_id': shift['id'],
        'items_amount': total,
        'total': total,
        'method': method,
        'cash_amount': cash,
        'electronic_amount': elec,
        'created_at': _now(),
      });
      // حفظ بنود الفاتورة المباشرة بجلسة وهمية غير مطلوبة: نربطها بجدول البنود عبر sessionId سالب
      for (final l in lines) {
        await t.insert('session_items', {
          'session_id': await _directSession(t, shift['id'] as int, userId, invoiceId),
          'product_id': l.productId,
          'name': l.name,
          'price': l.price,
          'qty': l.qty,
          'ts': _now(),
        });
      }
      if (cash > 0) {
        await ShiftRepo.addMovement(shift['id'] as int, 'receipt', cash, userId,
            note: 'بيع مباشر #$invoiceId', invoiceId: invoiceId, ex: t);
      }
    });
    return invoiceId;
  }

  /// البيع المباشر يحتاج صفًا في sessions لتسجيل البنود والتقارير: جلسة مدتها صفر مسوّاة فورًا
  /// على وحدة مخفية هي أول وحدة؛ لتفادي ذلك نستخدم جلسة "بيع مباشر" لكل فاتورة.
  static final Map<int, int> _directCache = {};
  static Future<int> _directSession(DatabaseExecutor t, int shiftId, int userId, int invoiceId) async {
    final cached = _directCache[invoiceId];
    if (cached != null) return cached;
    final anyP = await t.query('partitions', orderBy: 'id', limit: 1);
    final now = _now();
    final sid = await t.insert('sessions', {
      'partition_id': anyP.first['id'],
      'type': 'direct',
      'user_id': userId,
      'shift_id': shiftId,
      'players': 1,
      'start_ts': now,
      'end_ts': now,
      'hourly_snapshot': 0,
      'policy_snapshot': const PricingPolicy().encode(),
      'play_amount': 0,
      'billed_minutes': 0,
      'status': 'paid',
    });
    await t.update('invoices', {'session_id': sid}, where: 'id = ?', whereArgs: [invoiceId]);
    _directCache[invoiceId] = sid;
    return sid;
  }

  // ===== الفواتير =====
  static Future<List<Map<String, Object?>>> invoices({int? fromMs, int? toMs, int limit = 300}) {
    final where = <String>[];
    final args = <Object?>[];
    if (fromMs != null) {
      where.add('i.created_at >= ?');
      args.add(fromMs);
    }
    if (toMs != null) {
      where.add('i.created_at <= ?');
      args.add(toMs);
    }
    return AppDb.db.rawQuery('''
      SELECT i.*, c.name AS customer_name, u.username AS staff, p.name AS partition_name, s.type AS session_type
      FROM invoices i
      LEFT JOIN customers c ON c.id = i.customer_id
      LEFT JOIN users u ON u.id = i.user_id
      LEFT JOIN sessions s ON s.id = i.session_id
      LEFT JOIN partitions p ON p.id = s.partition_id
      ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
      ORDER BY i.created_at DESC LIMIT $limit''', args);
  }

  /// استرداد (للمدير/الأدمن فقط): يُسجّل في الخزنة وسجل التدقيق. لا حذف للفواتير أبدًا.
  static Future<void> refund(int invoiceId, double amount, String reason, int userId) async {
    final shift = await ShiftRepo.openShiftFor(userId);
    if (shift == null) throw Exception('افتح وردية أولًا لتسجيل الاسترداد');
    await AppDb.db.transaction((t) async {
      final r = await t.query('invoices', where: 'id = ?', whereArgs: [invoiceId], limit: 1);
      if (r.isEmpty) throw Exception('الفاتورة غير موجودة');
      final inv = r.first;
      final left = toD(inv['total']) - toD(inv['refunded']);
      if (amount <= 0 || amount > left + 0.001) throw Exception('مبلغ الاسترداد غير صحيح (المتاح ${num2(left)})');
      await t.rawUpdate('UPDATE invoices SET refunded = refunded + ? WHERE id = ?', [amount, invoiceId]);
      if (toD(inv['cash_amount']) > 0) {
        await ShiftRepo.addMovement(shift['id'] as int, 'refund', amount, userId,
            note: 'استرداد فاتورة #$invoiceId — $reason', invoiceId: invoiceId, ex: t);
      }
    });
    await Audit.log('استرداد', entity: 'invoice:$invoiceId', after: {'amount': amount, 'reason': reason});
  }

  static Future<List<Map<String, Object?>>> sessionHistory({int? fromMs, int? toMs, int limit = 500}) =>
      AppDb.db.rawQuery('''
      SELECT s.*, p.name AS partition_name, c.name AS customer_name
      FROM sessions s
      JOIN partitions p ON p.id = s.partition_id
      LEFT JOIN customers c ON c.id = s.customer_id
      WHERE s.status = 'paid' AND s.type != 'direct' AND s.start_ts BETWEEN ? AND ?
      ORDER BY s.start_ts DESC LIMIT $limit''', [fromMs ?? 0, toMs ?? 9999999999999]);
}
