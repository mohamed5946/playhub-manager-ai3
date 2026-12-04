import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/blurred_dialog.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_list.dart';
import '../../data/models/diagnostics_entry.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/invoice.dart';
import '../../data/models/order_item.dart';
import '../../data/models/payment_method.dart';
import '../../data/models/session.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import '../invoices/invoices_providers.dart';
import '../partitions/live_sessions_controller.dart';
import 'invoice_receipt.dart';

/// شاشة الدفع وإصدار الفاتورة — إنهاء الجلسة والفاتورة في عملية واحدة.
///
/// الفاتورة مجمّدة لحظة فتح الشاشة: مبلغ اللعب والطلبات لا يتحركان
/// أثناء الدفع، ولو طال فتح الشاشة (W-06). لا يوجد حقل «إضافات» حر —
/// أي مبلغ إضافي يأتي من صنف مسعّر في المنيو فقط (W-03).
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key, required this.sessionId});

  final int sessionId;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final TextEditingController _discount = TextEditingController();
  final TextEditingController _cash = TextEditingController();
  final TextEditingController _electronic = TextEditingController();
  final TextEditingController _discountReason = TextEditingController();

  PaymentMethod _method = PaymentMethod.cash;

  Session? _session;

  List<OrderItem> _items = <OrderItem>[];

  Invoice? _invoice;

  String? _partitionName;
  String _shopName = 'PlayHub';
  AppSettings _settings = AppSettings.defaults;

  /// الفاتورة المجمّدة لحظة فتح الشاشة.
  int? _frozenPlayAmount;
  int? _frozenExtrasTotal;

  /// تفصيل اللعب المجمّد: السعر الأساسي بلا زيادة، والوقت الإضافي.
  int? _frozenBasePlayAmount;
  int? _frozenOvertimeMinutes;
  int? _frozenOvertimeAmount;

  /// هل يُحصَّل الوقت الإضافي؟ افتراضيًا نعم — الإعفاء اختيار صريح.
  bool _chargeOvertime = true;

  bool _loading = true;

  bool _submitting = false;

  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _discount.dispose();
    _cash.dispose();
    _electronic.dispose();
    _discountReason.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final session =
        await ref.read(sessionRepositoryProvider).findById(widget.sessionId);
    final items = await ref
        .read(orderRepositoryProvider)
        .listActiveForSession(widget.sessionId);
    final partition = session == null
        ? null
        : await ref
            .read(partitionRepositoryProvider)
            .findById(session.partitionId);
    final settings =
        await ref.read(settingsRepositoryProvider).loadAppSettings();
    final shopName = settings.shopName;
    if (!mounted) {
      return;
    }
    final charge = session == null
        ? null
        : ref.read(sessionRepositoryProvider).liveCharge(session);
    final playAmount = charge?.playAmount ?? 0;
    final extrasTotal =
        items.fold<int>(0, (sum, item) => sum + item.lineTotal);
    setState(() {
      _session = session;
      _items = items;
      _partitionName = partition?.name;
      _shopName = shopName;
      _settings = settings;
      _frozenPlayAmount = playAmount;
      _frozenExtrasTotal = extrasTotal;
      _frozenBasePlayAmount = charge?.basePlayAmount ?? playAmount;
      _frozenOvertimeMinutes = charge?.overtimeMinutes ?? 0;
      _frozenOvertimeAmount = charge?.overtimeAmountPiasters ?? 0;
      _loading = false;
    });
  }

  /// السعر الأساسي المجمّد — سعر المدة المحجوزة، بلا وقت إضافي.
  int get _basePlay => _frozenBasePlayAmount ?? 0;

  /// دقائق الوقت الإضافي المجمّدة.
  int get _overtimeMinutes => _frozenOvertimeMinutes ?? 0;

  /// مبلغ الوقت الإضافي المجمّد.
  int get _overtimeAmount => _frozenOvertimeAmount ?? 0;

  /// هل للجلسة وقت إضافي؟ يظهر اختيار التحصيل/الإعفاء فقط عندها.
  bool get _hasOvertime => _overtimeAmount > 0;

  /// مبلغ اللعب المحصَّل فعلًا: الأساسي + الوقت الإضافي إن حُصّل.
  int get _playAmount =>
      _basePlay + (_chargeOvertime ? _overtimeAmount : 0);

  /// خصم الولاء — على مبلغ اللعب المحصَّل (الأساسي + الوقت الإضافي
  /// إن حُصّل)، أو عليه + الطلبات حسب النطاق؛ 0 بلا عميل أو بنسبة 0.
  int get _loyaltyDiscount => ref.read(loyaltyServiceProvider).discountFor(
        basePlayAmount: _basePlay,
        overtimeAmount: _chargeOvertime ? _overtimeAmount : 0,
        extrasAmount: _ordersAmount,
        percent: _settings.loyaltyDiscountPercent,
        scope: _settings.loyaltyDiscountScope,
        hasCustomer: _session?.customerMobile != null &&
            _session!.customerMobile!.isNotEmpty,
      );

  /// إجمالي الطلبات المجمّد لحظة فتح الشاشة.
  int get _ordersAmount => _frozenExtrasTotal ?? 0;

  /// الخصم — null لو الحقل فارغ أو غير صالح.
  int? get _discountAmount => Money.parsePiasters(_discount.text);

  /// الإجمالي المستحق — يتبع اختيار التحصيل/الإعفاء لحظيًا:
  /// أساسي + (إضافي إن حُصّل) + طلبات − خصم ولاء − خصم يدوي.
  int get _total => Money.clampAtZero(
        _playAmount + _ordersAmount - _loyaltyDiscount - (_discountAmount ?? 0),
      );

  /// الخصم للمالك والمدير فقط.
  bool get _canDiscount =>
      ref.read(authControllerProvider).valueOrNull?.user?.role.canDiscount ??
      false;

  /// المبلغ المقدَّم نقدًا (كاش فقط) — null لو الحقل فارغ أو غير صالح.
  int? get _tendered => Money.parsePiasters(_cash.text);

  /// المبلغ الذي يعرضه زر التأكيد — يتبع ما يكتبه الموظف لحظيًا:
  /// كاش: النقدي المكتوب؛ إلكتروني: الإلكتروني المكتوب؛ مختلط: مجموع
  /// المكتوب؛ والحقل الفارغ يعني الإجمالي.
  int get _tenderedDisplay {
    switch (_method) {
      case PaymentMethod.cash:
        return _tendered ?? _total;
      case PaymentMethod.electronic:
        return Money.parsePiasters(_electronic.text) ?? _total;
      case PaymentMethod.mixed:
        final cashValue = Money.parsePiasters(_cash.text);
        final electronicValue = Money.parsePiasters(_electronic.text);
        if (cashValue == null && electronicValue == null) {
          return _total;
        }
        return (cashValue ?? 0) + (electronicValue ?? 0);
    }
  }

  /// الباقي للعميل عند الدفع النقدي.
  int get _changeDue {
    if (_method != PaymentMethod.cash) {
      return 0;
    }
    final tendered = _tendered;
    if (tendered == null) {
      return 0;
    }
    final change = tendered - _total;
    return change > 0 ? change : 0;
  }

  /// تحذير الدفع الناقص — المدفوع والمطلوب والفرق، مع خيار المتابعة
  /// رغم ذلك أو الرجوع لتعديل المبلغ.
  Future<bool?> _warnUnderpayment(int tendered) {
    final shortfall = _total - tendered;
    return showBlurredDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('المبلغ المدفوع أقل من المبلغ المطلوب'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('المدفوع: ${Money.format(tendered)}'),
            const SizedBox(height: 6),
            Text('المطلوب: ${Money.format(_total)}'),
            const SizedBox(height: 6),
            Text(
              'المتبقي: ${Money.format(shortfall)}',
              style: const TextStyle(
                color: AppColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'الفاتورة ستُسجَّل بالمدفوع فقط، والجلسة تنتهي.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('تعديل المبلغ'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('متابعة رغم ذلك'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirm() async {
    final session = _session;
    if (session == null) {
      return;
    }

    // التحقق من الخصم قبل أي كتابة.
    final discount = _discountAmount;
    if (_discount.text.trim().isNotEmpty && discount == null) {
      setState(() => _error = 'قيمة الخصم غير صالحة');
      return;
    }
    final discountAmount = discount ?? 0;
    if (discountAmount < 0) {
      setState(() => _error = 'قيمة الخصم غير صالحة');
      return;
    }
    if (discountAmount > 0 && !_canDiscount) {
      setState(() => _error = 'الخصم متاح للمالك والمدير فقط');
      return;
    }
    if (discountAmount > _playAmount + _ordersAmount - _loyaltyDiscount) {
      setState(() => _error = 'الخصم أكبر من إجمالي الفاتورة');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      var cash = 0;
      var electronic = 0;
      int? tendered;
      if (_method == PaymentMethod.cash) {
        // الحقل الفارغ = دفع الإجمالي بالضبط بلا باقي؛
        // قيمة غير صالحة تُرفض بدل افتراض الدفع الكامل (W-12).
        if (_cash.text.trim().isNotEmpty && _tendered == null) {
          setState(() {
            _submitting = false;
            _error = 'المبلغ المدفوع غير صالح';
          });
          return;
        }
        tendered = _tendered ?? _total;
        if (tendered < _total) {
          // الدفع الناقص لا يُرفض — تحذير أولًا، والموظف يقرر.
          final proceed = await _warnUnderpayment(tendered);
          if (proceed != true) {
            if (!mounted) {
              return;
            }
            setState(() => _submitting = false);
            return;
          }
          cash = tendered;
          electronic = 0;
        } else {
          cash = _total;
          electronic = 0;
        }
      } else if (_method == PaymentMethod.electronic) {
        final electronicValue = Money.parsePiasters(_electronic.text);
        if (_electronic.text.trim().isNotEmpty &&
            electronicValue != _total) {
          setState(() {
            _submitting = false;
            _error = 'المبلغ الإلكتروني يجب أن يساوي الإجمالي (${Money.format(_total)})';
          });
          return;
        }
        electronic = _total;
        cash = 0;
      } else {
        final cashValue = Money.parsePiasters(_cash.text);
        final electronicValue = Money.parsePiasters(_electronic.text);
        if (cashValue == null || electronicValue == null) {
          setState(() {
            _submitting = false;
            _error = 'أدخل المبلغ النقدي والإلكتروني';
          });
          return;
        }
        if (cashValue + electronicValue != _total) {
          setState(() {
            _submitting = false;
            _error = 'مجموع المدفوع نقديًا وإلكترونيًا يجب أن يساوي الإجمالي';
          });
          return;
        }
        cash = cashValue;
        electronic = electronicValue;
      }

      final prefix =
          (await ref.read(settingsRepositoryProvider).loadAppSettings())
              .invoicePrefix;
      final employeeId =
          ref.read(authControllerProvider).valueOrNull?.user?.id;
      final database = ref.read(appDatabaseProvider).database;
      final invoice = await database.transaction((txn) async {
        final created =
            await ref.read(sessionRepositoryProvider).endSessionAndInvoice(
                  sessionId: widget.sessionId,
                  discountAmount: discountAmount,
                  additionalAmount: 0,
                  discountReason: _discountReason.text.trim().isEmpty
                      ? null
                      : _discountReason.text.trim(),
                  paymentMethod: _method,
                  cashAmount: cash,
                  electronicAmount: electronic,
                  tenderedAmount: tendered,
                  invoicePrefix: prefix,
                  employeeId: employeeId,
                  frozenPlayAmount: _frozenPlayAmount,
                  frozenExtrasTotal: _frozenExtrasTotal,
                  frozenBasePlayAmount: _frozenBasePlayAmount,
                  frozenOvertimeMinutes: _frozenOvertimeMinutes,
                  frozenOvertimeAmount: _frozenOvertimeAmount,
                  overtimeCharged: _chargeOvertime,
                  loyaltyDiscountAmount: _loyaltyDiscount,
                  executor: txn,
                );
        await ref.read(auditServiceProvider).record(
              action: 'إصدار فاتورة',
              actorUserId: employeeId,
              entityType: 'invoice',
              entityId: created.id,
              details:
                  'رقم الفاتورة: ${created.invoiceNumber} — الإجمالي: ${Money.format(created.totalAmount)} — الدفع: ${_method.label}'
                  '${discountAmount > 0 ? ' — الخصم: ${Money.format(discountAmount)}' : ''}'
                  '${_loyaltyDiscount > 0 ? ' — خصم الولاء: ${Money.format(_loyaltyDiscount)}' : ''}'
                  '${_hasOvertime ? ' — الوقت الإضافي: $_overtimeMinutes دقيقة — ${Money.format(_overtimeAmount)} (${_chargeOvertime ? 'تم التحصيل' : 'معفى'})' : ''}'
                  '${tendered != null && tendered > created.totalAmount ? ' — المقدَّم: ${Money.format(tendered)} — الباقي: ${Money.format(tendered - created.totalAmount)}' : ''}'
                  '${tendered != null && tendered < created.totalAmount ? ' — المقدَّم: ${Money.format(tendered)} — المتبقي: ${Money.format(created.totalAmount - tendered)}' : ''}',
              beforeJson: <String, Object?>{
                'status': 'running',
                'play_amount_piasters': _frozenPlayAmount,
                'extras_amount_piasters': _frozenExtrasTotal,
              },
              afterJson: <String, Object?>{
                'status': 'ended',
                'total_amount_piasters': created.totalAmount,
                'discount_piasters': created.discountAmount,
                if (_loyaltyDiscount > 0)
                  'loyalty_discount_piasters': _loyaltyDiscount,
                if (_hasOvertime) ...<String, Object?>{
                  'overtime_minutes': _overtimeMinutes,
                  'overtime_amount_piasters': _overtimeAmount,
                  'overtime_charged': _chargeOvertime,
                },
                if (_session?.customerMobile != null)
                  'customer_mobile': _session!.customerMobile,
              },
              executor: txn,
            );
        return created;
      });
      await ref.read(liveSessionsProvider.notifier).reload();
      // الفاتورة الجديدة تظهر في صفحة الفواتير فورًا بلا إعادة تشغيل.
      ref.invalidate(invoicesProvider);

      if (!mounted) {
        return;
      }
      setState(() {
        _invoice = invoice;
        _submitting = false;
      });
    } catch (error) {
      await ref.read(diagnosticsServiceProvider).log(
            level: DiagnosticsLevel.error,
            category: 'checkout',
            message: 'فشل إصدار الفاتورة',
            details: error.toString(),
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
        _error = 'تعذّر إصدار الفاتورة: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: AppBackground(child: Center(child: CircularProgressIndicator())),
      );
    }

    if (_invoice != null) {
      return _ReceiptView(
        invoice: _invoice!,
        items: _items,
        shopName: _shopName,
        onDone: () => Navigator.of(context).pop(),
      );
    }

    final sections = <Widget>[
      GlassCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: <Widget>[
            if (_hasOvertime) ...<Widget>[
              _SummaryRow(
                label: 'السعر الأساسي',
                value: _basePlay,
              ),
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'الوقت الإضافي ($_overtimeMinutes دقيقة)',
                value: _overtimeAmount,
                color: AppColors.warning,
              ),
            ] else ...<Widget>[
              _SummaryRow(
                label: 'مبلغ اللعب',
                value: _basePlay,
              ),
            ],
            if (_loyaltyDiscount > 0) ...<Widget>[
              const SizedBox(height: 8),
              _SummaryRow(
                label:
                    'خصم الولاء (${_settings.loyaltyDiscountPercent}%) — قبل الخصم',
                value: _playAmount,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'خصم الولاء',
                value: -_loyaltyDiscount,
                color: AppColors.warning,
              ),
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'مبلغ اللعب بعد الخصم',
                value: _playAmount - _loyaltyDiscount,
              ),
            ],
            const SizedBox(height: 8),
            _SummaryRow(
              label: 'الطلبات',
              value: _ordersAmount,
            ),
            if ((_discountAmount ?? 0) > 0) ...<Widget>[
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'الخصم',
                value: -(_discountAmount ?? 0),
                color: AppColors.warning,
              ),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
            _SummaryRow(
              label: 'الإجمالي المستحق',
              value: _total,
              large: true,
              color: AppColors.accent,
            ),
            const SizedBox(height: 6),
            const Text(
              'الفاتورة مجمّدة لحظة فتح الشاشة — مبلغ اللعب والطلبات لا يتحركان أثناء الدفع.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textDisabled,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
      if (_hasOvertime) ...<Widget>[
        const SizedBox(height: 16),
        const SectionHeader(title: 'الوقت الإضافي'),
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          child: Column(
            children: <Widget>[
              CheckboxListTile(
                value: _chargeOvertime,
                onChanged: (value) =>
                    setState(() => _chargeOvertime = true),
                title: Text(
                  'تحصيل الوقت الإضافي ($_overtimeMinutes دقيقة — ${Money.format(_overtimeAmount)})',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: const Text(
                  'العميل يدفع السعر الأساسي + الوقت الإضافي.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
              CheckboxListTile(
                value: !_chargeOvertime,
                onChanged: (value) =>
                    setState(() => _chargeOvertime = false),
                title: const Text(
                  'إعفاء من الوقت الإضافي',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: const Text(
                  'العميل يدفع السعر الأساسي فقط — الزيادة لا تُحصَّل.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      const SectionHeader(title: 'الخصم'),
      GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            AppTextField(
              controller: _discount,
              label: 'قيمة الخصم (EGP)',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              enabled: _canDiscount,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _discountReason,
              label: 'سبب الخصم (اختياري)',
              hint: 'تسجيله في سجل التدقيق',
              enabled: _canDiscount,
            ),
            if (!_canDiscount) ...<Widget>[
              const SizedBox(height: 8),
              const Text(
                'الخصم متاح للمالك والمدير فقط.',
                style: TextStyle(
                  color: AppColors.textDisabled,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      const SectionHeader(title: 'طريقة الدفع'),
      _PaymentSelector(
        method: _method,
        onChanged: (method) => setState(() {
          _method = method;
          _cash.clear();
          _electronic.clear();
        }),
      ),
      const SizedBox(height: 14),
      _PaymentFields(
        method: _method,
        total: _total,
        cashController: _cash,
        electronicController: _electronic,
        onChanged: () => setState(() {}),
      ),
      if (_method == PaymentMethod.cash && _changeDue > 0) ...<Widget>[
        const SizedBox(height: 12),
        _SummaryRow(
          label: 'الباقي للعميل',
          value: _changeDue,
          color: AppColors.success,
        ),
      ],
      if (_error != null) ...<Widget>[
        const SizedBox(height: 14),
        Text(
          _error!,
          style: const TextStyle(color: AppColors.danger, fontSize: 13),
        ),
      ],
      const SizedBox(height: 18),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          GradientButton(
            compact: true,
            onPressed: _submitting ? null : _confirm,
            isLoading: _submitting,
            icon: Icons.check_circle_outline,
            child: Text('تأكيد وإنهاء الجلسة — ${Money.format(_tenderedDisplay)}'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        'الوحدة: ${_partitionName ?? '—'}',
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppColors.textDisabled,
          fontSize: 12.5,
        ),
      ),
    ];

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              _header(context),
              Expanded(
                child: StaggeredListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  itemCount: sections.length,
                  itemBuilder: (context, index) => sections[index],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_forward),
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              'الدفع وإصدار الفاتورة',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.color = AppColors.textPrimary,
    this.large = false,
  });

  final String label;
  final int value;
  final Color color;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            color: large ? AppColors.textPrimary : AppColors.textSecondary,
            fontSize: large ? 15 : 13.5,
            fontWeight: large ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        const Spacer(),
        Text(
          Money.format(value),
          style: TextStyle(
            color: color,
            fontSize: large ? 22 : 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _PaymentSelector extends StatelessWidget {
  const _PaymentSelector({required this.method, required this.onChanged});

  final PaymentMethod method;
  final ValueChanged<PaymentMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (final option in PaymentMethod.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _MethodChip(
                method: option,
                selected: option == method,
                onTap: () => onChanged(option),
              ),
            ),
          ),
      ],
    );
  }
}

class _MethodChip extends StatelessWidget {
  const _MethodChip({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      borderColor: selected ? AppColors.accent : null,
      glow: selected,
      background: selected
          ? AppColors.accent.withOpacity(0.08)
          : AppColors.surface.withOpacity(0.86),
      child: Column(
        children: <Widget>[
          Icon(
            switch (method) {
              PaymentMethod.cash => Icons.payments_outlined,
              PaymentMethod.electronic => Icons.credit_card_outlined,
              PaymentMethod.mixed => Icons.swap_horiz,
            },
            size: 20,
            color: selected ? AppColors.accent : AppColors.textSecondary,
          ),
          const SizedBox(height: 6),
          Text(
            method.label,
            style: TextStyle(
              color: selected ? AppColors.accent : AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentFields extends StatelessWidget {
  const _PaymentFields({
    required this.method,
    required this.total,
    required this.cashController,
    required this.electronicController,
    required this.onChanged,
  });

  final PaymentMethod method;
  final int total;
  final TextEditingController cashController;
  final TextEditingController electronicController;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    if (method == PaymentMethod.mixed) {
      return GlassCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            Expanded(
              child: AppTextField(
                controller: cashController,
                label: 'نقدي (EGP)',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => onChanged(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppTextField(
                controller: electronicController,
                label: 'إلكتروني (EGP)',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => onChanged(),
              ),
            ),
          ],
        ),
      );
    }

    final isCash = method == PaymentMethod.cash;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: <Widget>[
          AppTextField(
            controller: isCash ? cashController : electronicController,
            label: isCash ? 'المبلغ المقدَّم نقديًا (EGP)' : 'المدفوع إلكترونيًا (EGP)',
            hint: Money.format(total),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => onChanged(),
          ),
          const SizedBox(height: 8),
          Text(
            isCash
                ? 'اترك الحقل فارغًا لتسجيل الإجمالي بالضبط (${Money.format(total)}) — لو العميل دفع أكثر، يظهر الباقي للعميل تحت.'
                : 'اترك الحقل فارغًا لتسجيل المبلغ المستحق كاملًا (${Money.format(total)}).',
            style: const TextStyle(color: AppColors.textDisabled, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ReceiptView extends StatelessWidget {
  const _ReceiptView({
    required this.invoice,
    required this.items,
    required this.shopName,
    required this.onDone,
  });

  final Invoice invoice;
  final List<OrderItem> items;
  final String shopName;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Column(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.success.withOpacity(0.15),
                    shape: BoxShape.circle,
                    border:
                        Border.all(color: AppColors.success.withOpacity(0.5)),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 30,
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'تم إنهاء الجلسة وإصدار الفاتورة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: SingleChildScrollView(
                    child: InvoiceReceipt(
                      invoice: invoice,
                      items: items,
                      shopName: shopName,
                      durationMinutes: invoice.durationMinutes,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    GradientButton(
                      compact: true,
                      onPressed: onDone,
                      child: const Text('رجوع إلى الجهاز'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
