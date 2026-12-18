import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../services/database_admin_service.dart';

/// قسم «قاعدة البيانات» — للمالك/الأدمن فقط: عرض الجداول وعدد
/// صفوفها، وتصفح صفوف أي جدول (القيم الحساسة مقنّعة في الخدمة
/// نفسها فلا تصل للواجهة أصلًا)، ومنطقة خطر منفصلة لحذف القاعدة
/// كلها بتأكيد مكتوب وبعد نسخة احتياطية إلزامية.
///
/// الربط في التنقل (القائمة الجانبية/الإعدادات) مسؤولية من يوصّل
/// الشاشة — هذا الملف لا يعدّل أي ملف موجود.
class DatabaseScreen extends ConsumerStatefulWidget {
  const DatabaseScreen({super.key});

  @override
  ConsumerState<DatabaseScreen> createState() => _DatabaseScreenState();
}

class _DatabaseScreenState extends ConsumerState<DatabaseScreen> {
  Future<List<DbTableInfo>>? _tablesFuture;
  String? _selectedTable;
  Future<DbTableData>? _rowsFuture;

  final _hScroll = ScrollController();
  final _vScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // لا نلمس القاعدة أصلًا إن لم يكن الداخل أدمن — الشاشة مقفولة له.
    final role = ref.read(currentUserProvider)?.role;
    if (role != null && Perm.isAdmin(role)) {
      _tablesFuture = DatabaseAdminService.tables();
    }
  }

  @override
  void dispose() {
    _hScroll.dispose();
    _vScroll.dispose();
    super.dispose();
  }

  void _reloadTables() {
    setState(() {
      _tablesFuture = DatabaseAdminService.tables();
      final selected = _selectedTable;
      _rowsFuture =
          selected == null ? null : DatabaseAdminService.tableRows(selected);
    });
  }

  void _selectTable(String name) {
    if (_selectedTable == name) return;
    setState(() {
      _selectedTable = name;
      _rowsFuture = DatabaseAdminService.tableRows(name);
    });
    if (_vScroll.hasClients) _vScroll.jumpTo(0);
    if (_hScroll.hasClients) _hScroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (user == null || !Perm.isAdmin(user.role)) {
      return ScreenPad(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PageHeader('قاعدة البيانات'),
          Glass(
            child: const EmptyState(
              icon: Icons.lock_rounded,
              title: 'هذا القسم مقفول',
              hint:
                  'قاعدة البيانات للمالك/الأدمن فقط — سجّل الدخول بحساب الأدمن لعرض الجداول أو حذف القاعدة.',
            ),
          ),
        ]),
      );
    }

    // أول دخول أدمن بعد فتح الشاشة بلا تحميل (تبديل حساب مثلًا).
    _tablesFuture ??= DatabaseAdminService.tables();

    return ScreenPad(
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageHeader(
            'قاعدة البيانات',
            subtitle:
                'كل جداول البرنامج وعدد صفوفها — القيم الحساسة (كلمات المرور والبصمات والمفاتيح) تظهر مقنّعة دائمًا.',
            actions: [
              PHButton('تحديث',
                  icon: Icons.refresh_rounded,
                  kind: BtnKind.soft,
                  onTap: _reloadTables),
            ],
          ),
          _tablesSection(),
          const SizedBox(height: SP.xl),
          _rowsSection(),
          const SizedBox(height: SP.xxl),
          _dangerSection(),
        ]),
      ),
    );
  }

  // ===== قائمة الجداول =====

  Widget _tablesSection() {
    return FutureBuilder<List<DbTableInfo>>(
      future: _tablesFuture,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Glass(
            child: Padding(
              padding: EdgeInsets.all(SP.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        if (snap.hasError) {
          return Glass(
            child: EmptyState(
              icon: Icons.error_rounded,
              title: 'تعذّر قراءة الجداول',
              hint: '${snap.error}',
              actionLabel: 'إعادة المحاولة',
              onAction: _reloadTables,
            ),
          );
        }
        final tables = snap.data ?? const <DbTableInfo>[];
        if (tables.isEmpty) {
          return const Glass(
            child: EmptyState(
              icon: Icons.storage_rounded,
              title: 'لا توجد جداول',
              hint:
                  'قاعدة البيانات بلا جداول بعد — أعد تشغيل البرنامج لإنشائها.',
            ),
          );
        }
        final totalRows = tables.fold<int>(0, (sum, t) => sum + t.rowCount);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.storage_rounded, color: C.primary, size: 22),
            const SizedBox(width: SP.sm),
            Text('الجداول', style: T.h3),
            const SizedBox(width: SP.md),
            StatusPill('${num0(tables.length)} جدول', C.primary),
            const SizedBox(width: SP.sm),
            // الأرقام تعدّ لحد قيمتها (قاعدة التصميم).
            CountUp(
              value: totalRows.toDouble(),
              style: T.body.copyWith(color: C.text2),
              format: (v) => '${num0(v)} صف إجمالًا',
            ),
          ]),
          const SizedBox(height: SP.lg),
          LayoutBuilder(builder: (context, c) {
            final columns = c.maxWidth >= 1200
                ? 4
                : c.maxWidth >= 860
                    ? 3
                    : c.maxWidth >= 560
                        ? 2
                        : 1;
            final cardWidth = (c.maxWidth - SP.gap * (columns - 1)) / columns;
            return Wrap(
              spacing: SP.gap,
              runSpacing: SP.gap,
              children: [
                for (var i = 0; i < tables.length; i++)
                  SizedBox(
                    width: cardWidth,
                    child: Staggered(
                      index: i,
                      child: _tableCard(tables[i]),
                    ),
                  ),
              ],
            );
          }),
        ]);
      },
    );
  }

  Widget _tableCard(DbTableInfo table) {
    final selected = _selectedTable == table.name;
    return Pressable(
      onTap: () => _selectTable(table.name),
      builder: (context, hovered) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(R.l),
          border: Border.all(
            color: selected ? C.primary : Colors.transparent,
            width: 1.6,
          ),
        ),
        child: Glass(
          padding: const EdgeInsets.all(SP.lg),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (selected ? C.primary : C.text3).withOpacity(.16),
                borderRadius: BorderRadius.circular(R.s),
              ),
              child: Icon(Icons.table_chart_rounded,
                  size: 21, color: selected ? C.primary : C.text2),
            ),
            const SizedBox(width: SP.md),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // اسم الجدول كامل بلا قصّ، واتجاهه لاتيني كما هو.
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: NameText(table.name,
                            style:
                                T.body.copyWith(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(height: SP.xs),
                    Text('${num0(table.rowCount)} صف', style: T.small),
                  ]),
            ),
            if (selected)
              const StatusPill('معروض', C.success,
                  icon: Icons.visibility_rounded)
            else
              const Icon(Icons.chevron_left_rounded, color: C.text3),
          ]),
        ),
      ),
    );
  }

  // ===== صفوف الجدول المختار =====

  Widget _rowsSection() {
    final selected = _selectedTable;
    if (selected == null) {
      return const Glass(
        child: EmptyState(
          icon: Icons.table_rows_rounded,
          title: 'اختر جدولًا لعرض صفوفه',
          hint:
              'اضغط أي جدول من القائمة فوق فيظهر محتواه هنا — أول 200 صف، والقيم الحساسة مقنّعة.',
        ),
      );
    }
    return FutureBuilder<DbTableData>(
      future: _rowsFuture,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Glass(
            child: Padding(
              padding: EdgeInsets.all(SP.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        if (snap.hasError) {
          return Glass(
            child: EmptyState(
              icon: Icons.error_rounded,
              title: 'تعذّر قراءة الجدول',
              hint: '${snap.error}',
              actionLabel: 'إعادة المحاولة',
              onAction: _reloadTables,
            ),
          );
        }
        final data = snap.data!;
        return Staggered(
          index: 0,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.table_rows_rounded, color: C.primary, size: 22),
              const SizedBox(width: SP.sm),
              Flexible(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: NameText(data.name, style: T.h3),
                ),
              ),
              const SizedBox(width: SP.md),
              StatusPill(
                  '${num0(data.rows.length)} من ${num0(data.totalRows)} صف',
                  C.primary),
            ]),
            if (data.truncated) ...[
              const SizedBox(height: SP.md),
              Row(children: [
                const Icon(Icons.warning_amber_rounded,
                    color: C.warning, size: 20),
                const SizedBox(width: SP.sm),
                Expanded(
                  child: Text(
                    'الجدول فيه ${num0(data.totalRows)} صف — يُعرض أول ${num0(data.limit)} صف فقط حتى لا تثقل الشاشة.',
                    style: T.small.copyWith(color: C.warning),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: SP.lg),
            if (data.rows.isEmpty)
              const Glass(
                child: EmptyState(
                  icon: Icons.inbox_rounded,
                  title: 'الجدول فارغ',
                  hint:
                      'لا توجد صفوف في هذا الجدول بعد — ستظهر هنا فور تسجيل أول بيانات فيه.',
                ),
              )
            else
              Glass(
                padding: EdgeInsets.zero,
                child: SizedBox(
                  height: 520,
                  child: Scrollbar(
                    controller: _vScroll,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _vScroll,
                      child: Scrollbar(
                        controller: _hScroll,
                        thumbVisibility: true,
                        notificationPredicate: (n) => n.depth == 1,
                        child: SingleChildScrollView(
                          controller: _hScroll,
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                                Colors.white.withOpacity(.04)),
                            dividerThickness: .6,
                            columnSpacing: SP.xl,
                            horizontalMargin: SP.lg,
                            dataRowMinHeight: SP.btnH,
                            dataRowMaxHeight: double.infinity,
                            columns: [
                              for (final col in data.columns)
                                DataColumn(
                                  label: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: NameText(col, style: T.tiny),
                                  ),
                                ),
                            ],
                            rows: [
                              for (final row in data.rows)
                                DataRow(cells: [
                                  for (final col in data.columns)
                                    DataCell(_cell(row[col])),
                                ]),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        );
      },
    );
  }

  /// خلية واحدة: القيمة كاملة تلتفّ بلا قصّ بنقط، والفارغ «—»،
  /// والمقنّع يظهر بقفل حتى يُعرف أنه مخفي عمدًا لا فارغ.
  Widget _cell(Object? value) {
    if (value == null || value.toString().isEmpty) {
      return Text('—', style: T.bodyDim);
    }
    if (value == DatabaseAdminService.maskedValue) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.lock_rounded, size: 15, color: C.warning),
        const SizedBox(width: SP.xs),
        Text(DatabaseAdminService.maskedValue,
            style: T.body.copyWith(color: C.warning)),
      ]);
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: SP.sm),
        child: SelectableText(value.toString(), style: T.body),
      ),
    );
  }

  // ===== منطقة الخطر =====

  Widget _dangerSection() {
    return Staggered(
      index: 1,
      child: Glass(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: C.danger.withOpacity(.16),
                borderRadius: BorderRadius.circular(R.s),
              ),
              child: const Icon(Icons.warning_amber_rounded,
                  color: C.danger, size: 24),
            ),
            const SizedBox(width: SP.md),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('منطقة الخطر', style: T.h3.copyWith(color: C.danger)),
                    const SizedBox(height: SP.xs),
                    Text(
                      'حذف قاعدة البيانات يمسح كل شيء ويرجع البرنامج للإعداد الأول — لا يُستخدم إلا للبدء من الصفر.',
                      style: T.small,
                    ),
                  ]),
            ),
          ]),
          const SizedBox(height: SP.lg),
          PHButton(
            'حذف قاعدة البيانات',
            icon: Icons.delete_forever_rounded,
            kind: BtnKind.danger,
            onTap: _confirmWipe,
          ),
        ]),
      ),
    );
  }

  Future<void> _confirmWipe() async {
    final controller = TextEditingController();
    var busy = false;
    String? error;

    final result = await showGlassDialog<WipeDatabaseResult>(
      context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final matches =
              controller.text == DatabaseAdminService.wipeConfirmText;
          return DialogShell(
            title: 'حذف قاعدة البيانات؟',
            subtitle: 'خطوة لا يمكن التراجع عنها إلا من النسخة الاحتياطية',
            width: 520,
            actions: [
              PHButton('إلغاء',
                  kind: BtnKind.ghost,
                  onTap: busy ? null : () => Navigator.pop(dialogContext)),
              PHButton(
                busy ? 'جارٍ الحذف...' : 'حذف قاعدة البيانات',
                icon: Icons.delete_forever_rounded,
                kind: BtnKind.danger,
                // معطّل حتى يطابق النص المكتوب حرفيًا.
                onTap: (!matches || busy)
                    ? null
                    : () async {
                        setDialogState(() {
                          busy = true;
                          error = null;
                        });
                        final r = await DatabaseAdminService.wipeDatabase(
                          typedConfirm: controller.text,
                        );
                        if (!dialogContext.mounted) return;
                        if (r.ok) {
                          Navigator.pop(dialogContext, r);
                        } else {
                          // الفشل يبقي الحوار مفتوحًا والبيانات كما هي.
                          setDialogState(() {
                            busy = false;
                            error = r.error ?? 'تعذّر حذف قاعدة البيانات.';
                          });
                        }
                      },
              ),
            ],
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _wipeBullet(Icons.backup_rounded, C.success,
                  'هتتعمل نسخة احتياطية الأول وتتأكد سلامتها — لو فشلت، الحذف بيقف وكل البيانات تفضل كما هي.'),
              _wipeBullet(Icons.delete_forever_rounded, C.danger,
                  'كل البيانات هتتمسح: الحسابات والعملاء والجلسات والفواتير والمنتجات والإعدادات وكل الجداول.'),
              _wipeBullet(Icons.restart_alt_rounded, C.warning,
                  'البرنامج هيرجع للإعداد الأول من الصفر، وتقدر ترجع من النسخة الاحتياطية بعد الإعداد لو احتجتها.'),
              const SizedBox(height: SP.lg),
              PHField(
                controller: controller,
                label: 'اكتب «${DatabaseAdminService.wipeConfirmText}» للتأكيد',
                hint: DatabaseAdminService.wipeConfirmText,
                icon: Icons.keyboard_rounded,
                autofocus: true,
                onChanged: (_) => setDialogState(() {}),
              ),
              if (error != null) ...[
                const SizedBox(height: SP.md),
                Row(children: [
                  const Icon(Icons.error_rounded, color: C.danger, size: 20),
                  const SizedBox(width: SP.sm),
                  Expanded(
                    child:
                        Text(error!, style: T.small.copyWith(color: C.danger)),
                  ),
                ]),
              ],
            ]),
          );
        },
      ),
    );
    controller.dispose();

    if (result == null || !result.ok || !mounted) return;
    final backupPath = result.backupPath ?? '';

    // نعرض مسار النسخة كاملًا قابلًا للنسخ قبل الخروج من الحساب —
    // هو طريق الرجوع الوحيد بعد الحذف.
    await showGlassDialog<void>(
      context,
      builder: (dialogContext) => DialogShell(
        title: 'اتحذفت قاعدة البيانات',
        subtitle:
            'اتعملت النسخة الاحتياطية في ${fmtDateTime(DateTime.now().millisecondsSinceEpoch)}',
        width: 520,
        actions: [
          PHButton('الانتقال للإعداد الأول',
              icon: Icons.restart_alt_rounded,
              onTap: () => Navigator.pop(dialogContext)),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.check_circle_rounded, color: C.success, size: 22),
            const SizedBox(width: SP.sm),
            Expanded(
              child: Text(
                'القاعدة الجديدة فارغة والبرنامج راجع للإعداد الأول. النسخة الاحتياطية محفوظة هنا:',
                style: T.bodyDim,
              ),
            ),
          ]),
          const SizedBox(height: SP.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(SP.md),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.05),
              borderRadius: BorderRadius.circular(R.m),
              border: Border.all(color: C.line),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(backupPath, style: T.body),
            ),
          ),
        ]),
      ),
    );
    if (!mounted) return;

    toast(context,
        'تم حذف قاعدة البيانات — النسخة الاحتياطية: ${p.basename(backupPath)}');

    // الرجوع للإعداد الأول: القاعدة فارغة وبلا أي حساب.
    ref.read(setupDoneProvider.notifier).state = false;
    ref.read(currentUserProvider.notifier).state = null;
    ref.read(settingsUnlockedProvider.notifier).state = false;
  }

  Widget _wipeBullet(IconData icon, Color color, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: SP.md),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 21),
        const SizedBox(width: SP.sm),
        Expanded(child: Text(text, style: T.bodyDim)),
      ]),
    );
  }
}
