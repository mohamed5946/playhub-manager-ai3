import '../models/product_category.dart';

/// صنف من قائمة البداية — يضيفها الأدمن بضغطة واحدة ويعدّل أسعارها بعدين.
/// السعر بالأقروش (100 قرش = 1 جنيه).
class StarterCatalogItem {
  const StarterCatalogItem({
    required this.name,
    required this.category,
    required this.pricePiasters,
  });

  final String name;
  final ProductCategory category;

  /// سعر البيع بالأقروش.
  final int pricePiasters;
}

/// قائمة مثال يطلبها الأدمن صراحةً لتعبئة المنيو، وتبقى قابلة للتعديل.
const List<StarterCatalogItem> starterCatalog = <StarterCatalogItem>[
  StarterCatalogItem(
      name: 'شاي', category: ProductCategory.hotDrinks, pricePiasters: 500),
  StarterCatalogItem(
      name: 'نسكافيه',
      category: ProductCategory.hotDrinks,
      pricePiasters: 1000),
  StarterCatalogItem(
      name: 'كابتشينو',
      category: ProductCategory.hotDrinks,
      pricePiasters: 1200),
  StarterCatalogItem(
      name: 'شاي بالنعناع',
      category: ProductCategory.hotDrinks,
      pricePiasters: 700),
  StarterCatalogItem(
      name: 'مياه', category: ProductCategory.coldDrinks, pricePiasters: 500),
  StarterCatalogItem(
      name: 'بيبسي', category: ProductCategory.coldDrinks, pricePiasters: 700),
  StarterCatalogItem(
      name: 'عصير برتقال',
      category: ProductCategory.coldDrinks,
      pricePiasters: 1200),
  StarterCatalogItem(
      name: 'مشروب غازي',
      category: ProductCategory.coldDrinks,
      pricePiasters: 800),
  StarterCatalogItem(
      name: 'اندومي', category: ProductCategory.foods, pricePiasters: 1500),
  StarterCatalogItem(
      name: 'ساندوتش', category: ProductCategory.foods, pricePiasters: 2000),
  StarterCatalogItem(
      name: 'بطاطس', category: ProductCategory.foods, pricePiasters: 1200),
  StarterCatalogItem(
      name: 'شيبسي', category: ProductCategory.snacks, pricePiasters: 800),
  StarterCatalogItem(
      name: 'شوكولاتة', category: ProductCategory.snacks, pricePiasters: 1000),
  StarterCatalogItem(
      name: 'بسكويت', category: ProductCategory.snacks, pricePiasters: 600),
];
