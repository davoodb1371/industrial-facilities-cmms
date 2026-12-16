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

  testWidgets('opens the asset registry workspace', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());

    final card = find.text('شناسنامه و بانک تجهیزات');
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text('بانک تجهیزات و شناسنامه دارایی'), findsOneWidget);
    expect(find.text('ورود دمو و دریافت تجهیزات'), findsOneWidget);
  });

  testWidgets('opens the work order workspace', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());

    final card = find.text('درخواست و دستورکار');
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text('درخواست‌ها و دستورکارها'), findsOneWidget);
    expect(find.text('ورود دمو و دریافت دستورکارها'), findsOneWidget);
  });

  testWidgets('opens live management reports', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());

    final card = find.text('گزارش‌های مدیریتی');
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text('گزارش عملیات نگهداری'), findsOneWidget);
    expect(find.text('ورود دمو و دریافت گزارش‌ها'), findsOneWidget);
  });

  testWidgets('opens user access management from the dashboard', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());

    final card = find.text('مدیریت کاربران و دسترسی');
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text('مدیریت کاربران و سطح دسترسی'), findsOneWidget);
    expect(find.text('افزودن عضو سازمان'), findsOneWidget);
  });

  testWidgets('opens controlled forms and documents workspace', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());

    final card = find.text('فرم‌های اجرایی و سوابق');
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text('قالب‌های اجرایی و گزارش‌های ثبت‌شده'), findsOneWidget);
    expect(find.text('تفاوت قالب و گزارش چیست؟'), findsOneWidget);
    expect(find.text('ورود دمو و دریافت قالب‌ها و سوابق'), findsOneWidget);
  });
}

class MaterialAppForTest extends StatelessWidget {
  const MaterialAppForTest({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: AppHomePage());
  }
}
