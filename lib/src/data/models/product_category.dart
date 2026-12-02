/// التصنيفات الثابتة للمنتجات — أربعة أقسامorganized في شاشة البيع.
enum ProductCategory {
  hotDrinks('مشروبات ساخنة', 'شاي، قهوة، نسكافيه'),
  coldDrinks('مشروبات ساقعة', 'مياه، عصائر، مشروبات غازية'),
  foods('مأكولات', 'أصناف طعام يعرّفها الأدمن'),
  snacks('سناكس', 'شيبسي، شوكولاتة، بسكويت');

  const ProductCategory(this.label, this.examples);

  final String label;
  final String examples;

  static ProductCategory fromName(String value) =>
      ProductCategory.values.firstWhere(
        (category) => category.name == value,
        orElse: () => ProductCategory.hotDrinks,
      );
}
