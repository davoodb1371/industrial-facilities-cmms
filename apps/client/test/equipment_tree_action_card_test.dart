import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:industrial_facilities_cmms/src/equipment_tree_action_card.dart';

void main() {
  testWidgets('equipment tree explains the selected parent and opens child creation', (tester) async {
    var addPressed = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EquipmentTreeActionCard(
            parentCode: 'CMP-001',
            parentName: 'کمپرسور اصلی',
            directChildrenCount: 0,
            onAddChild: () => addPressed++,
          ),
        ),
      ),
    );

    expect(find.text('تجهیز والد انتخاب‌شده'), findsOneWidget);
    expect(find.text('CMP-001 — کمپرسور اصلی'), findsOneWidget);
    expect(find.text('هنوز زیرتجهیزی برای این تجهیز ثبت نشده است.'), findsOneWidget);
    expect(find.textContaining('الکتروموتور، فیلتر و خشک‌کن'), findsOneWidget);

    await tester.tap(find.text('افزودن زیرتجهیز به این تجهیز'));
    await tester.pump();

    expect(addPressed, 1);
  });

  testWidgets('equipment tree shows the current direct-child count', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EquipmentTreeActionCard(
            parentCode: 'CMP-001',
            parentName: 'کمپرسور اصلی',
            directChildrenCount: 3,
            onAddChild: null,
          ),
        ),
      ),
    );

    expect(find.text('۳ زیرتجهیز مستقیم برای این تجهیز ثبت شده است.'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
