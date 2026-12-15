import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/app.dart';

void main() {
  testWidgets('shows the Persian CMMS application shell', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());

    expect(find.text('داشبورد مدیریت نگهداری و تعمیرات'), findsOneWidget);
    expect(find.text('شناسنامه و بانک تجهیزات'), findsOneWidget);
    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
  });

  testWidgets('opens the preventive maintenance workspace', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());

    final maintenanceCard = find.text('برنامه نگهداری');
    await tester.ensureVisible(maintenanceCard);
    await tester.pumpAndSettle();
    await tester.tap(maintenanceCard);
    await tester.pumpAndSettle();

    expect(find.text('نگهداری پیشگیرانه'), findsOneWidget);
    expect(find.text('آدرس سرویس API'), findsOneWidget);
    expect(find.text('نام کاربری مدیر نمونه'), findsOneWidget);
    expect(find.text('رمز عبور مدیر نمونه'), findsOneWidget);
    expect(find.text('ورود دمو و دریافت اطلاعات'), findsOneWidget);
  });
}

class MaterialAppForTest extends StatelessWidget {
  const MaterialAppForTest({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: AppHomePage());
  }
}
