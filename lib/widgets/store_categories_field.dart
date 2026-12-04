import 'package:flutter/material.dart';

import '../constants.dart';

/// اختيار فئة أو أكثر للمتجر، مشترك بين لوحة التطبيق ولوحة الموقع.
class StoreCategoriesField extends StatelessWidget {
  final List<Map<String, dynamic>> categories;
  final List<String> initialIds;
  final ValueChanged<List<String>> onChanged;
  final String label;

  /// رسالة الخطأ عند عدم اختيار أي فئة. إذا كانت null فالاختيار غير إلزامي.
  final String? requiredMessage;

  const StoreCategoriesField({
    super.key,
    required this.categories,
    required this.initialIds,
    required this.onChanged,
    required this.label,
    this.requiredMessage,
  });

  static String _name(Map<String, dynamic> category) {
    for (final field in ['name_ar', 'name', 'name_en']) {
      final value = (category[field] ?? '').toString().trim();
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return FormField<List<String>>(
      initialValue: initialIds,
      validator: (ids) => ids == null || ids.isEmpty ? requiredMessage : null,
      builder: (state) {
        final selected = state.value ?? const <String>[];
        return InputDecorator(
          decoration: InputDecoration(
            prefixIcon:
                Icon(Icons.category_outlined, color: Constants.primaryColor),
            labelText: label,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            errorText: state.errorText,
            filled: true,
            fillColor: Colors.grey[50],
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final category in categories)
                FilterChip(
                  label: Text(_name(category)),
                  selected: selected.contains(category['id'].toString()),
                  selectedColor: Constants.primaryColor.withValues(alpha: 0.15),
                  checkmarkColor: Constants.primaryColor,
                  onSelected: (isSelected) {
                    final id = category['id'].toString();
                    final ids = [
                      ...selected.where((other) => other != id),
                      if (isSelected) id,
                    ];
                    state.didChange(ids);
                    onChanged(ids);
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
