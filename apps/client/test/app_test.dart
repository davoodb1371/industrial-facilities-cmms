import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/app.dart';

void main() {
  testWidgets('unauthenticated users see the secure enterprise sign-in gate', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());
    await tester.pumpAndSettle();

    expect(find.text('ورود به DABERIA'), findsOneWidget);
    expect(find.text('نشانی سرور سازمان'), findsOneWidget);
    expect(find.text('ورود سازمانی امن'), findsOneWidget);
    expect(find.text('برای دسترسی به اطلاعات کارخانه، به سرور سازمان خود متصل شوید.'), findsOneWidget);
  });

  testWidgets('operational workspaces remain hidden until an authenticated session exists', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());
    await tester.pumpAndSettle();

    expect(find.text('داشبورد مدیریت نگهداری و تعمیرات'), findsNothing);
    expect(find.text('شناسنامه و بانک تجهیزات'), findsNothing);
    expect(find.text('درخواست و دستورکار'), findsNothing);
    expect(find.text('گزارش‌های مدیریتی'), findsNothing);
    expect(find.text('مدیریت کاربران و دسترسی'), findsNothing);
    expect(find.text('فرم‌های اجرایی و سوابق'), findsNothing);
  });

  testWidgets('blank issuer is rejected before starting an OIDC browser flow', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());
    await tester.pumpAndSettle();

    await tester.tap(find.text('ورود سازمانی امن'));
    await tester.pumpAndSettle();

    expect(find.text('نشانی سرور سازمان را وارد کنید.'), findsOneWidget);
    expect(find.text('ورود به DABERIA'), findsOneWidget);
  });

  testWidgets('local demo login is not exposed on non-Windows platforms', (tester) async {
    await tester.pumpWidget(const MaterialAppForTest());
    await tester.pumpAndSettle();

    // Hosted CI runs on Linux. Production Android users must never see the
    // Windows-only loopback demo credential path.
    expect(find.text('ورود دمو محلی (توسعه)'), findsNothing);
  });
}

class MaterialAppForTest extends StatelessWidget {
  const MaterialAppForTest({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: AppHomePage());
  }
}
