import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/customer.dart';
import '../../providers.dart';

/// قائمة عملاء برنامج الولاء — يراقبها صفحة العملاء، وتُبطل
/// عند بدء جلسة بعميل أو إصدار فاتورة ولاء فتظهر بلا إعادة تشغيل.
final customersProvider = FutureProvider<List<Customer>>(
  (Ref ref) => ref.watch(customerRepositoryProvider).listAll(),
);
