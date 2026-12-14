import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/app.dart';

void main() {
  testWidgets('shows the Persian CMMS application shell', (tester) async {
    await tester.pumpWidget(
      const MaterialAppForTest(),
    );

    expect(find.text('داشبورد مدیریت نگهداری و تعمیرات'), findsOneWidget);
    expect(find.text('شناسنامه و بانک تجهیزات'), findsOneWidget);
    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
  });
}

class MaterialAppForTest extends StatelessWidget {
  const MaterialAppForTest({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: AppHomePage(),
    );
  }
}
