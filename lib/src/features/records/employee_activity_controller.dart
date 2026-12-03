import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/audit_entry.dart';
import '../../data/models/user.dart';
import '../../data/models/user_role.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';

/// فترة المراجعة — نوافذ متدحرجة تنتهي اليوم (D2).
enum ActivityPeriod { day, week, month, year }

extension ActivityPeriodLabel on ActivityPeriod {
  String get label => switch (this) {
        ActivityPeriod.day => 'يوم',
        ActivityPeriod.week => 'أسبوع',
        ActivityPeriod.month => 'شهر',
        ActivityPeriod.year => 'سنة',
      };
}

const int _pageSize = 100;

/// حالة مراجعة نشاط الموظفين.
class EmployeeActivityState {
  const EmployeeActivityState({
    required this.employees,
    required this.currentUser,
    required this.selectedEmployeeId,
    required this.period,
    required this.selectedDay,
    required this.entries,
    required this.totalCount,
    required this.loading,
  });

  /// كل الموظفين — المالك يرى الجميع، المدير يرى الكاشير ونفسه،
  /// الكاشير يرى نفسه فقط (D1).
  final List<User> employees;
  final User currentUser;

  /// null تعني «الكل» ضمن النطاق المرئي.
  final int? selectedEmployeeId;
  final ActivityPeriod period;

  /// اليوم المختار عند فترة «يوم».
  final DateTime selectedDay;
  final List<AuditEntry> entries;
  final int totalCount;
  final bool loading;

  bool get hasMore => entries.length < totalCount;
  bool get isSelfOnly => currentUser.role == UserRole.cashier;

  List<User> get activeEmployees =>
      employees.where((user) => user.isActive).toList();
  List<User> get formerEmployees =>
      employees.where((user) => !user.isActive).toList();
}

/// مراجعة نشاط الموظفين: فلترة بالموظف والفترة + صفحات من 100.
class EmployeeActivityController extends AsyncNotifier<EmployeeActivityState> {
  @override
  Future<EmployeeActivityState> build() async {
    final currentUser =
        ref.watch(authControllerProvider).valueOrNull?.user;
    if (currentUser == null) {
      throw StateError('لا يوجد حساب نشط');
    }
    final all = await ref.read(userRepositoryProvider).listUsers();
    final employees = _visibleEmployees(currentUser, all);
    final today = _startOfDay(DateTime.now());
    final initial = EmployeeActivityState(
      employees: employees,
      currentUser: currentUser,
      selectedEmployeeId:
          currentUser.role == UserRole.cashier ? currentUser.id : null,
      period: ActivityPeriod.day,
      selectedDay: today,
      entries: const <AuditEntry>[],
      totalCount: 0,
      loading: true,
    );
    state = AsyncValue<EmployeeActivityState>.data(initial);
    await _load(reset: true);
    return state.valueOrNull ?? initial;
  }

  EmployeeActivityState get _current =>
      state.valueOrNull ?? (throw StateError('مراجعة النشاط غير جاهزة'));

  /// النطاق المرئي حسب الدور (D1).
  static List<User> _visibleEmployees(User currentUser, List<User> all) {
    switch (currentUser.role) {
      case UserRole.owner:
        return all;
      case UserRole.manager:
        return all
            .where((user) =>
                user.role == UserRole.cashier || user.id == currentUser.id)
            .toList();
      case UserRole.cashier:
        return all.where((user) => user.id == currentUser.id).toList();
    }
  }

  /// معرّفات الفاعلين للاستعلام — null تعني كل الصفوف (المالك فقط).
  List<int>? get _actorIds {
    final selected = _current.selectedEmployeeId;
    if (selected != null) {
      return <int>[selected];
    }
    if (_current.currentUser.role == UserRole.owner) {
      return null;
    }
    return _current.employees.map((user) => user.id).toList();
  }

  /// حدود الفترة — [from, to): اليوم يوم تقويمي كامل، والباقي نوافذ
  /// متدحرجة تنتهي الآن.
  (DateTime, DateTime) get _range {
    final now = DateTime.now();
    switch (_current.period) {
      case ActivityPeriod.day:
        final from = _current.selectedDay;
        return (from, from.add(const Duration(days: 1)));
      case ActivityPeriod.week:
        return (_startOfDay(now.subtract(const Duration(days: 6))), now);
      case ActivityPeriod.month:
        return (_startOfDay(now.subtract(const Duration(days: 29))), now);
      case ActivityPeriod.year:
        return (_startOfDay(now.subtract(const Duration(days: 364))), now);
    }
  }

  static DateTime _startOfDay(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  Future<void> _load({required bool reset}) async {
    final current = _current;
    final (from, to) = _range;
    final offset = reset ? 0 : current.entries.length;
    final repository = ref.read(auditRepositoryProvider);
    final entries = await repository.queryByActorAndPeriod(
      actorUserIds: _actorIds,
      from: from,
      to: to,
      limit: _pageSize,
      offset: offset,
    );
    final total = await repository.countByActorAndPeriod(
      actorUserIds: _actorIds,
      from: from,
      to: to,
    );
    state = AsyncValue<EmployeeActivityState>.data(
      EmployeeActivityState(
        employees: current.employees,
        currentUser: current.currentUser,
        selectedEmployeeId: current.selectedEmployeeId,
        period: current.period,
        selectedDay: current.selectedDay,
        entries: reset ? entries : <AuditEntry>[...current.entries, ...entries],
        totalCount: total,
        loading: false,
      ),
    );
  }

  Future<void> selectEmployee(int? employeeId) async {
    final current = _current;
    if (current.isSelfOnly) {
      return;
    }
    state = AsyncValue<EmployeeActivityState>.data(
      EmployeeActivityState(
        employees: current.employees,
        currentUser: current.currentUser,
        selectedEmployeeId: employeeId,
        period: current.period,
        selectedDay: current.selectedDay,
        entries: current.entries,
        totalCount: current.totalCount,
        loading: true,
      ),
    );
    await _load(reset: true);
  }

  Future<void> selectPeriod(ActivityPeriod period) async {
    final current = _current;
    state = AsyncValue<EmployeeActivityState>.data(
      EmployeeActivityState(
        employees: current.employees,
        currentUser: current.currentUser,
        selectedEmployeeId: current.selectedEmployeeId,
        period: period,
        selectedDay: current.selectedDay,
        entries: current.entries,
        totalCount: current.totalCount,
        loading: true,
      ),
    );
    await _load(reset: true);
  }

  Future<void> selectDay(DateTime day) async {
    final current = _current;
    final normalized = _startOfDay(day);
    state = AsyncValue<EmployeeActivityState>.data(
      EmployeeActivityState(
        employees: current.employees,
        currentUser: current.currentUser,
        selectedEmployeeId: current.selectedEmployeeId,
        period: ActivityPeriod.day,
        selectedDay: normalized,
        entries: current.entries,
        totalCount: current.totalCount,
        loading: true,
      ),
    );
    await _load(reset: true);
  }

  Future<void> loadMore() async {
    if (!_current.hasMore || _current.loading) {
      return;
    }
    await _load(reset: false);
  }

  Future<void> refresh() async {
    await _load(reset: true);
  }
}

final employeeActivityProvider =
    AsyncNotifierProvider<EmployeeActivityController, EmployeeActivityState>(
        EmployeeActivityController.new);
