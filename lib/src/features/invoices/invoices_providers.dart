import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/invoice.dart';
import '../../providers.dart';

/// قائمة الفواتير المشتركة — تراقبها صفحة الفواتير، ويُبطلها الدفع
/// لحظة إصدار فاتورة جديدة فتظهر بلا إعادة تشغيل.
final invoicesProvider = FutureProvider<List<Invoice>>(
  (Ref ref) => ref.watch(invoiceRepositoryProvider).listRecent(limit: 200),
);
