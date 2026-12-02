/// طريقة الدفع المسجّلة على كل فاتورة.
enum PaymentMethod {
  cash('نقدي'),
  electronic('إلكتروني'),
  mixed('مختلط');

  const PaymentMethod(this.label);

  final String label;

  static PaymentMethod fromName(String value) =>
      PaymentMethod.values.firstWhere(
        (method) => method.name == value,
        orElse: () => PaymentMethod.cash,
      );
}
