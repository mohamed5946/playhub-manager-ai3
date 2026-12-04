import 'package:flutter/material.dart';

import '../app_colors.dart';

/// عنصر واحد في قائمة `FilterDropdown`: خيار قابل للاختيار،
/// أو عنوان قسم، أو فاصل، أو إجراء (مثل «اختر يوم»).
class FilterEntry<T> {
  const FilterEntry.item({required this.value, required this.label})
      : kind = FilterEntryKind.item,
        onTap = null,
        icon = null;

  const FilterEntry.header(this.label)
      : kind = FilterEntryKind.header,
        value = null,
        onTap = null,
        icon = null;

  const FilterEntry.divider()
      : kind = FilterEntryKind.divider,
        value = null,
        label = null,
        onTap = null,
        icon = null;

  const FilterEntry.action({
    required this.label,
    required this.onTap,
    this.icon,
  })  : kind = FilterEntryKind.action,
        value = null;

  final FilterEntryKind kind;
  final T? value;
  final String? label;
  final VoidCallback? onTap;
  final IconData? icon;
}

enum FilterEntryKind { item, header, divider, action }

/// زر فلتر بقائمة منسدلة على طابع البرنامج — يُستخدم لفلتر الفواتير
/// وفلاتر السجلات الثلاثة وحقل اسم المدير في فتح الإعدادات.
///
/// الزر يعرض التسمية + القيمة الحالية + سهم؛ القائمة تُظهر علامة صح
/// بجانب الخيار المختار.
class FilterDropdown<T> extends StatelessWidget {
  const FilterDropdown({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.currentValue,
    required this.entries,
    required this.onSelected,
    this.icon = Icons.keyboard_arrow_down,
  });

  /// تسمية الزر (مثل «الفترة»).
  final String label;

  /// نص القيمة الحالية المعروضة على الزر.
  final String valueLabel;

  /// القيمة المختارة حاليًا — تُقارن بها عناصر القائمة لعلامة الصح.
  final T? currentValue;

  final List<FilterEntry<T>> entries;

  /// تُستدعى بقيمة الخيار المختار.
  final ValueChanged<T> onSelected;

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: label,
      color: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.outline),
      ),
      offset: const Offset(0, 8),
      itemBuilder: (context) => <PopupMenuEntry<T>>[
        for (final entry in entries)
          switch (entry.kind) {
            FilterEntryKind.item => PopupMenuItem<T>(
                value: entry.value,
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.check_rounded,
                      size: 17,
                      color: entry.value == currentValue
                          ? AppColors.accent
                          : Colors.transparent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      entry.label ?? '',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            FilterEntryKind.header => PopupMenuItem<T>(
                enabled: false,
                child: Text(
                  entry.label ?? '',
                  style: const TextStyle(
                    color: AppColors.textDisabled,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            FilterEntryKind.divider => const PopupMenuDivider(),
            FilterEntryKind.action => PopupMenuItem<T>(
                onTap: entry.onTap,
                child: Row(
                  children: <Widget>[
                    if (entry.icon != null) ...<Widget>[
                      Icon(
                        entry.icon,
                        size: 17,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      entry.label ?? '',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
          },
      ],
      onSelected: onSelected,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              valueLabel,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 2),
            Icon(icon, size: 19, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
