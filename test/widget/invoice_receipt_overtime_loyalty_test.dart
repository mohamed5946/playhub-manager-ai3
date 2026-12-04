import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/invoice.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/features/checkout/invoice_receipt.dart';

/// إيصال وقت إضافي بخصم ولاء يشمل الزيادة: الخصم على (الأساسي +
/// الوقت الإضافي). الفاتورة: أساسي 30 + زيادة 15 (بلوك واحد) = 45
/// لعبًا، خصم ولاء 10% = 4.50، الإجمالي 40.50.
/// ملاحظة: لا توجد لقطة نقطية هنا — التقاط صورة من حدود إعادة الرسم
/// (toImage) يعلّق في بيئة الاختبار بلا رأس على هذه الآلة (مُثبت
/// باختبار حدّ أدنى: حتى مستطيل أحمر بسيط يعلّق)، والحساب نفسه
/// مغطّى باختبارات الوحدة واختبارات شاشة الدفع.
void main() {
  testWidgets('إيصال وقت إضافي يعرض خصم ولاء يشمل الزيادة',
      (tester) async {
    final invoice = Invoice(
      id: 1,
      invoiceNumber: 'INV-00001',
      playAmount: 4500,
      extrasAmount: 0,
      additionalAmount: 0,
      discountAmount: 0,
      totalAmount: 4050,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 4050,
      electronicAmount: 0,
      createdAt: DateTime(2026, 12, 4),
      overtimeMinutes: 15,
      overtimeAmountPiasters: 1500,
      overtimeCharged: true,
      loyaltyDiscountPiasters: 450,
      customerName: 'أحمد',
      customerMobile: '01001234567',
      durationMinutes: 75,
    );
    expect(invoice.basePlayAmount, 3000);

    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: const Color(0xFF0B1220),
            body: Center(
              child: SizedBox(
                width: 800,
                child: InvoiceReceipt(
                  invoice: invoice,
                  items: const [],
                  shopName: 'PlayHub',
                  partitionName: 'Partition 1',
                  durationMinutes: 75,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // سطور الإيصال قبل/بعد الخصم تعكس الأساس الجديد.
    expect(find.text('السعر الأساسي'), findsOneWidget);
    expect(find.text('30.00 EGP'), findsOneWidget);
    expect(find.textContaining('الوقت الإضافي (15 دقيقة)'), findsOneWidget);
    expect(find.text('15.00 EGP'), findsOneWidget);
    expect(find.text('خصم الولاء'), findsOneWidget);
    expect(find.text('-4.50 EGP'), findsOneWidget);
    // الإجمالي 40.50 يظهر مرتين: سطر الإجمالي وسطر «المدفوع نقديًا».
    expect(find.text('40.50 EGP'), findsWidgets);
  });
}
