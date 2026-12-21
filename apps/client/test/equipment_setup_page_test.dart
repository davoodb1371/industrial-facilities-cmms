import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:industrial_facilities_cmms/src/equipment_setup_page.dart';

void main() {
  testWidgets('equipment setup shows real equipment choices, not global PM libraries', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: EquipmentSetupPage(
          assets: const [
            {
              'id': 'asset-compressor',
              'code': 'C-101',
              'name': 'کمپرسور هوای فشرده',
              'model': 'GA-75',
              'serialNumber': 'SN-101',
            },
            {
              'id': 'asset-pump',
              'code': 'P-201',
              'name': 'پمپ آب خنک‌کن',
              'model': 'CP-40',
            },
          ],
          title: 'BOM تجهیز',
          description: 'یک تجهیز را انتخاب کنید تا فقط درخت قطعات همان تجهیز نمایش داده شود.',
          initialTabIndex: 2,
        ),
      ),
    );

    expect(find.text('کمپرسور هوای فشرده'), findsOneWidget);
    expect(find.text('پمپ آب خنک‌کن'), findsOneWidget);
    expect(find.textContaining('C-101'), findsOneWidget);
    expect(find.textContaining('P-201'), findsOneWidget);
    expect(find.text('برنامه‌های PM سازمان'), findsNothing);
    expect(find.text('فهرست کامل بازرسی‌ها'), findsNothing);
    expect(find.text('تمام برنامه‌های اورهال'), findsNothing);
  });

  testWidgets('equipment setup asks to register an asset when none exists', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: EquipmentSetupPage(
          assets: [],
          title: 'درخت تجهیزات',
          description: 'ابتدا شناسنامه یک تجهیز واقعی را ثبت کنید.',
          initialTabIndex: 1,
        ),
      ),
    );

    expect(find.text('هنوز تجهیزی ثبت نشده است.'), findsOneWidget);
    expect(find.text('ثبت اولین تجهیز'), findsOneWidget);
    expect(find.text('PM مرجع'), findsNothing);
  });
}
