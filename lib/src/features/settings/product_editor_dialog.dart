import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_text_field.dart';
import '../../data/models/product.dart';
import '../../data/models/product_category.dart';
import '../menu/products_controller.dart';
import '../../core/widgets/gradient_button.dart';

/// إضافة أو تعديل منتج — الأدمن وحده يفتح هذه النافذة.
class ProductEditorDialog extends ConsumerStatefulWidget {
  const ProductEditorDialog({super.key, this.existing});

  final Product? existing;

  @override
  ConsumerState<ProductEditorDialog> createState() =>
      _ProductEditorDialogState();
}

class _ProductEditorDialogState extends ConsumerState<ProductEditorDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _price = TextEditingController(
    text:
        widget.existing == null ? '' : Money.number(widget.existing!.salePrice),
  );
  late final TextEditingController _purchase = TextEditingController(
    text: widget.existing?.purchasePrice == null
        ? ''
        : Money.number(widget.existing!.purchasePrice!),
  );

  late ProductCategory _category =
      widget.existing?.category ?? ProductCategory.hotDrinks;

  String? _error;

  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _purchase.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اسم المنتج مطلوب');
      return;
    }
    final price = Money.parsePiasters(_price.text);
    if (price == null || price <= 0) {
      setState(() => _error = 'سعر البيع يجب أن يكون أكبر من صفر');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await ref.read(productsProvider.notifier).save(
          existing: widget.existing,
          name: _name.text,
          category: _category,
          salePrice: price,
          purchasePrice: _purchase.text.trim().isEmpty
              ? null
              : Money.parsePiasters(_purchase.text),
        );
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.existing == null ? 'إضافة منتج' : 'تعديل منتج',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            AppTextField(
              controller: _name,
              label: 'اسم المنتج',
              hint: 'مثال: شاي',
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<ProductCategory>(
              value: _category,
              dropdownColor: AppColors.surfaceElevated,
              decoration: const InputDecoration(labelText: 'التصنيف'),
              items: <DropdownMenuItem<ProductCategory>>[
                for (final category in ProductCategory.values)
                  DropdownMenuItem<ProductCategory>(
                    value: category,
                    child: Text(category.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _category = value);
                }
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: AppTextField(
                    controller: _price,
                    label: 'سعر البيع (EGP)',
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppTextField(
                    controller: _purchase,
                    label: 'سعر الشراء (اختياري)',
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
              ],
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                GradientButton(
                  compact: true,
                  onPressed: _busy ? null : _save,
                  isLoading: _busy,
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}
