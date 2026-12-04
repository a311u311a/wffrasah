import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wffrhasah/models/store.dart';
import 'package:wffrhasah/widgets/store_categories_field.dart';

void main() {
  test('reads several categories and falls back to the single one', () {
    expect(
      Store.categoryIdsOf({
        'category_id': 'a',
        'category_ids': ['a', 'b'],
      }),
      ['a', 'b'],
    );
    expect(Store.categoryIdsOf({'category_id': 'a'}), ['a']);
    expect(Store.categoryIdsOf({'category_id': null}), isEmpty);
  });

  testWidgets('picks several categories and requires at least one',
      (tester) async {
    final formKey = GlobalKey<FormState>();
    var ids = ['a'];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Form(
          key: formKey,
          child: StoreCategoriesField(
            categories: const [
              {'id': 'a', 'name_ar': 'نساء'},
              {'id': 'b', 'name_ar': null, 'name': 'عناية'},
            ],
            initialIds: ids,
            onChanged: (value) => ids = value,
            label: 'الفئات',
            requiredMessage: 'اختر فئة',
          ),
        ),
      ),
    ));

    await tester.tap(find.text('عناية'));
    await tester.pump();
    expect(ids, ['a', 'b']);
    expect(formKey.currentState!.validate(), isTrue);

    await tester.tap(find.text('نساء'));
    await tester.pump();
    await tester.tap(find.text('عناية'));
    await tester.pump();
    expect(ids, isEmpty);
    expect(formKey.currentState!.validate(), isFalse);
  });
}
