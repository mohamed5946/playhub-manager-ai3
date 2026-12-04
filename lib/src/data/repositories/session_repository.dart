import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/utils/money.dart';
import '../db/app_database.dart';
import '../models/invoice.dart';
import '../models/partition_status.dart';
import '../models/payment_method.dart';
import '../models/pricing_config.dart';
import '../models/rounding_mode.dart';
import '../models/session.dart';
import '../models/session_status.dart';
import '../models/session_type.dart';
import '../services/pricing_service.dart';

/// دورة حياة الجلسة: بدء، متابعة، إيقاف، استكمال، وإنهاء مع إصدار الفاتورة.
/// كل المبالغ بالأقروش.
class SessionRepository {
  SessionRepository({
    required AppDatabase appDatabase,
    required PricingService pricing,
  })  : _appDatabase = appDatabase,
        _pricing = pricing;

  final AppDatabase _appDatabase;
  final PricingService _pricing;

  Database get _db => _appDatabase.database;

  Future<Session?> activeForPartition(int partitionId) async {
    final rows = await _db.query(
      'sessions',
      where: "partition_id = ? AND status IN ('running','paused')",
      whereArgs: <Object?>[partitionId],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Session.fromMap(rows.first);
  }

  Future<List<Session>> activeSessions() async {
    final rows = await _db.query(
      'sessions',
      where: "status IN ('running','paused')",
      orderBy: 'id ASC',
    );
    return rows.map(Session.fromMap).toList();
  }

  Future<List<Session>> recent({int limit = 50}) async {
    final rows = await _db.query(
      'sessions',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(Session.fromMap).toList();
  }

  Future<Session?> findById(int id) async {
    final rows = await _db.query(
      'sessions',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Session.fromMap(rows.first);
  }

  /// يبدأ جلسة جديدة على وحدة متاحة.
  ///
  /// [executor]: عند تمريره تُنفَّذ الكتابة داخله (ليجمع المتصل بدء
  /// الجلسة وسجل التدقيق في معاملة واحدة — AC13)؛ بدونه تُفتح معاملة
  /// خاصة كما قبل.
  Future<int> startSession({
    required int partitionId,
    required int? employeeId,
    required SessionType sessionType,
    required int effectiveRate,
    required PricingConfig config,
    int players = 1,
    int? fixedMinutes,
    int? fixedAmount,
    String? customerName,
    String? customerMobile,
    DatabaseExecutor? executor,
  }) async {
    final now = DateTime.now().toIso8601String();
    Future<int> run(DatabaseExecutor db) async {
      final active = await db.query(
        'sessions',
        columns: <String>['id'],
        where: "partition_id = ? AND status IN ('running','paused')",
        whereArgs: <Object?>[partitionId],
        limit: 1,
      );
      if (active.isNotEmpty) {
        throw StateError('لا يُسمح بجلسة نشطة ثانية على الجهاز نفسه');
      }

      final sessionId = await db.insert('sessions', <String, Object?>{
        'partition_id': partitionId,
        'employee_id': employeeId,
        'session_type': sessionType.name,
        'status': SessionStatus.running.name,
        'started_at': now,
        'paused_seconds': 0,
        'fixed_minutes': fixedMinutes,
        'fixed_amount': fixedAmount,
        'rate_snapshot': effectiveRate,
        'rounding_snapshot': config.roundingMode.name,
        'min_minutes_snapshot': config.minMinutes,
        'min_amount_snapshot': config.minAmount,
        'play_amount': 0,
        'extras_amount': 0,
        'discount_amount': 0,
        'total_amount': 0,
        'players_count': players,
        'customer_name': customerName,
        'customer_mobile': customerMobile,
        'created_at': now,
        'updated_at': now,
      });

      await db.update(
        'partitions',
        <String, Object?>{
          'status': PartitionStatus.running.name,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[partitionId],
      );

      return sessionId;
    }

    final given = executor;
    if (given != null) {
      return run(given);
    }
    return _db.transaction((Transaction txn) => run(txn));
  }

  /// إيقاف مؤقت للعدّاد — بلا أثر لو كانت الجلسة موقوفة أصلًا،
  /// فالضغطة الثانية لا تحرّك لحظة الإيقاف ولا تُحاسَب كوقت لعب (W-11).
  Future<void> pause(int sessionId, {DatabaseExecutor? executor}) async {
    // القراءة من نفس المنفّذ: findById يقرأ عبر _db فيتجمّد داخل معاملة
    // مفتوحة على نفس القاعدة (القارئ ينتظر المعاملة والمعاملة تنتظره).
    final db = executor ?? _db;
    final rows = await db.query(
      'sessions',
      where: 'id = ?',
      whereArgs: <Object?>[sessionId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return;
    }
    final session = Session.fromMap(rows.first);
    if (session.status != SessionStatus.running) {
      return;
    }
    await db.update(
      'sessions',
      <String, Object?>{
        'status': SessionStatus.paused.name,
        'paused_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[sessionId],
    );
  }

  /// استكمال العدّاد بعد الإيقاف — بلا أثر لو لم تكن الجلسة موقوفة.
  Future<void> resume(int sessionId, {DatabaseExecutor? executor}) async {
    // نفس قاعدة pause: القراءة من المنفّذ الممرَّر لا من _db.
    final db = executor ?? _db;
    final rows = await db.query(
      'sessions',
      where: 'id = ?',
      whereArgs: <Object?>[sessionId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return;
    }
    final session = Session.fromMap(rows.first);
    if (session.status != SessionStatus.paused) {
      return;
    }
    final pausedAt = session.pausedAt;
    if (pausedAt == null) {
      return;
    }
    final pausedFor = DateTime.now().difference(pausedAt).inSeconds;
    await db.update(
      'sessions',
      <String, Object?>{
        'status': SessionStatus.running.name,
        'paused_seconds':
            session.pausedSeconds + (pausedFor < 0 ? 0 : pausedFor),
        'paused_at': null,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[sessionId],
    );
  }

  /// المبلغ المستحق للجلسة الجارية حسب لقطة السعر المحفوظة.
  SessionCharge liveCharge(Session session, {DateTime? now}) {
    return _pricing.charge(
      startedAt: session.startedAt,
      now: now ?? DateTime.now(),
      effectiveHourlyRate: session.rateSnapshot,
      roundingMode: RoundingMode.fromName(session.roundingSnapshot),
      minMinutes: session.minMinutesSnapshot,
      minAmount: session.minAmountSnapshot,
      pausedSeconds: session.pausedSeconds,
      pausedAt: session.pausedAt,
      fixedMinutes: session.fixedMinutes,
      fixedAmount: session.fixedAmount,
    );
  }

  /// يعيد حساب مبالغ الجلسات النشطة — يُستخدم بعد إعادة تشغيل البرنامج.
  Future<int> syncLiveAmounts({DateTime? now}) async {
    final sessions = await activeSessions();
    var updated = 0;
    for (final session in sessions) {
      final charge = liveCharge(session, now: now);
      await _db.update(
        'sessions',
        <String, Object?>{
          'play_amount': charge.playAmount,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: <Object?>[session.id],
      );
      updated++;
    }
    return updated;
  }

  /// إنهاء الجلسة وإصدار الفاتورة في عملية واحدة (SRS 9).
  ///
  /// ينهي الجلسة ويحرّر وحدتها ويصدر الفاتورة داخل معاملة واحدة:
  /// إما أن تنجح كلها أو لا تتغيّر البيانات.
  ///
  /// الفاتورة المجمّدة (W-01): شاشة الدفع تحسب الفاتورة لحظة فتحها
  /// وتعرضها للموظف، ثم تمرّر [asOf] و[frozenPlayAmount] و[frozenExtrasTotal]
  /// هنا، فيُحاسَب العميل على ما وافق عليه بالضبط — لا على مبلغ أُعيد
  /// حسابه لحظة التأكيد. بدونها يُعاد الحساب لحظة التأكيد.
  ///
  /// الوقت الإضافي والولاء: شاشة الدفع تمرّر تفصيل اللعب المجمّد
  /// ([frozenBasePlayAmount] + [frozenOvertimeMinutes] +
  /// [frozenOvertimeAmount]) واختيار الموظف ([overtimeCharged]) وخصم
  /// الولاء المحسوب ([loyaltyDiscountAmount])؛ مبلغ اللعب في الفاتورة
  /// = السعر الأساسي + الوقت الإضافي إن حُصّل، والخصم لا يمسّ الوقت
  /// الإضافي أبدًا. بلا تفصيل مجمّد تُشتق القيم من الحساب الحي.
  Future<Invoice> endSessionAndInvoice({
    required int sessionId,
    required int discountAmount,
    int additionalAmount = 0,
    String? discountReason,
    required PaymentMethod paymentMethod,
    required int cashAmount,
    required int electronicAmount,
    required String invoicePrefix,
    int? employeeId,
    String? customerName,
    String? customerMobile,
    DateTime? asOf,
    int? frozenPlayAmount,
    int? frozenExtrasTotal,
    int? frozenBasePlayAmount,
    int? frozenOvertimeMinutes,
    int? frozenOvertimeAmount,
    bool overtimeCharged = true,
    int loyaltyDiscountAmount = 0,
    int? tenderedAmount,
    DatabaseExecutor? executor,
  }) async {
    Future<Invoice> run(DatabaseExecutor db) async {
      final rows = await db.query(
        'sessions',
        where: 'id = ?',
        whereArgs: <Object?>[sessionId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('الجلسة غير موجودة');
      }
      final session = Session.fromMap(rows.first);
      if (session.status == SessionStatus.ended) {
        throw StateError('الجلسة منتهية بالفعل — لا يمكن إنهاؤها مرتين');
      }

      final charge = liveCharge(session, now: asOf ?? DateTime.now());
      final hasFrozenBreakdown = frozenBasePlayAmount != null;
      final basePlay = frozenBasePlayAmount ?? charge.basePlayAmount;
      final overtimeMinutes = frozenOvertimeMinutes ??
          (hasFrozenBreakdown ? 0 : charge.overtimeMinutes);
      final overtimeAmount = frozenOvertimeAmount ??
          (hasFrozenBreakdown ? 0 : charge.overtimeAmountPiasters);
      final playAmount = hasFrozenBreakdown
          ? basePlay + (overtimeCharged ? overtimeAmount : 0)
          : (frozenPlayAmount ?? charge.playAmount);

      // السطور المحذوفة ناعمًا لا تدخل الإجمالي ولا الفاتورة.
      final extrasRows = await db.rawQuery(
        'SELECT COALESCE(SUM(line_total), 0) AS total FROM order_items '
        'WHERE session_id = ? AND is_removed = 0',
        <Object?>[sessionId],
      );
      final liveExtrasTotal =
          (extrasRows.first['total'] as num?)?.toInt() ?? 0;
      final extrasTotal = frozenExtrasTotal ?? liveExtrasTotal;

      final loyaltyDiscount = Money.clampAtZero(loyaltyDiscountAmount);
      final maximumDiscount =
          playAmount + extrasTotal + additionalAmount - loyaltyDiscount;
      var discount = Money.clampAtZero(discountAmount);
      if (discount > maximumDiscount) {
        discount = maximumDiscount;
      }

      final total = Money.clampAtZero(
        playAmount + extrasTotal + additionalAmount - discount - loyaltyDiscount,
      );
      final now = DateTime.now();

      final maxRows = await db.rawQuery(
        'SELECT COALESCE(MAX(id), 0) AS max_id FROM invoices',
      );
      final nextNumber = ((maxRows.first['max_id'] as num?)?.toInt() ?? 0) + 1;
      final invoiceNumber =
          '$invoicePrefix-${nextNumber.toString().padLeft(5, '0')}';

      final invoiceMobile = customerMobile ?? session.customerMobile;
      final invoiceId = await db.insert('invoices', <String, Object?>{
        'invoice_number': invoiceNumber,
        'session_id': sessionId,
        'employee_id': employeeId ?? session.employeeId,
        'play_amount': playAmount,
        'extras_amount': extrasTotal,
        'additional_amount': additionalAmount,
        'discount_amount': discount,
        'total_amount': total,
        'payment_method': paymentMethod.name,
        'cash_amount': cashAmount,
        'electronic_amount': electronicAmount,
        'tendered_amount': tenderedAmount,
        'duration_minutes': charge.billedMinutes,
        'discount_reason': discountReason,
        'customer_name': customerName ?? session.customerName,
        'customer_mobile': invoiceMobile,
        'overtime_minutes': overtimeMinutes,
        'overtime_amount_piasters': overtimeAmount,
        'overtime_charged': overtimeCharged ? 1 : 0,
        'loyalty_discount_piasters': loyaltyDiscount,
        'created_at': now.toIso8601String(),
      });

      // خصم الولاء يتراكم في إجمالي خصومات العميل.
      if (loyaltyDiscount > 0 && invoiceMobile != null) {
        await db.rawUpdate(
          'UPDATE customers SET total_discount_piasters = '
          'total_discount_piasters + ?, updated_at = ? WHERE mobile = ?',
          <Object?>[
            loyaltyDiscount,
            now.toIso8601String(),
            invoiceMobile,
          ],
        );
      }

      await db.update(
        'sessions',
        <String, Object?>{
          'status': SessionStatus.ended.name,
          'ended_at': now.toIso8601String(),
          'paused_at': null,
          'play_amount': playAmount,
          'extras_amount': extrasTotal,
          'discount_amount': discount,
          'total_amount': total,
          'invoice_id': invoiceId,
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: <Object?>[sessionId],
      );

      // تحرير الوحدة بمعرّف الـ Partition نفسه — لا بمعرّف الجلسة.
      await db.update(
        'partitions',
        <String, Object?>{
          'status': PartitionStatus.available.name,
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: <Object?>[session.partitionId],
      );

      final invoiceRows = await db.query(
        'invoices',
        where: 'id = ?',
        whereArgs: <Object?>[invoiceId],
        limit: 1,
      );
      return Invoice.fromMap(invoiceRows.first);
    }

    final given = executor;
    if (given != null) {
      return run(given);
    }
    return _db.transaction((Transaction txn) => run(txn));
  }

  /// الفاتورة المرتبطة بجلسة.
  Future<Invoice?> invoiceForSession(int sessionId) async {
    final rows = await _db.query(
      'invoices',
      where: 'session_id = ?',
      whereArgs: <Object?>[sessionId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Invoice.fromMap(rows.first);
  }
}
