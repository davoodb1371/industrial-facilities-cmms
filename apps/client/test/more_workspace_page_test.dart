import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/access_management_page.dart';
import 'package:industrial_facilities_cmms/src/more_workspace_page.dart';
import 'package:industrial_facilities_cmms/src/reports_page.dart';

void main() {
  testWidgets('more workspace groups secondary administration separately', (tester) async {
    Widget? opened;
    var signedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        home: MoreWorkspacePage(
          canManageOnboarding: true,
          onOpen: (page) => opened = page,
          onSignOut: () async => signedOut = true,
        ),
      ),
    );

    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
    expect(find.text('کاربران و سطح دسترسی'), findsOneWidget);
    expect(find.text('تنظیم مراحل راه‌اندازی'), findsOneWidget);

    await tester.tap(find.text('گزارش‌های مدیریتی'));
    expect(opened, isA<ReportsPage>());

    await tester.tap(find.text('کاربران و سطح دسترسی'));
    expect(opened, isA<AccessManagementPage>());

    await tester.tap(find.text('خروج امن از حساب'));
    await tester.pump();
    expect(signedOut, isTrue);
  });

  testWidgets('onboarding settings are hidden from users without permission', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MoreWorkspacePage(
          canManageOnboarding: false,
          onOpen: (_) {},
          onSignOut: () async {},
        ),
      ),
    );

    expect(find.text('تنظیم مراحل راه‌اندازی'), findsNothing);
    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
    expect(find.text('کاربران و سطح دسترسی'), findsOneWidget);
  });
}
