import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/access_management_page.dart';
import 'package:industrial_facilities_cmms/src/forms_documents_page.dart';
import 'package:industrial_facilities_cmms/src/maintenance_copilot_page.dart';
import 'package:industrial_facilities_cmms/src/more_workspace_page.dart';
import 'package:industrial_facilities_cmms/src/preventive_maintenance_page.dart';
import 'package:industrial_facilities_cmms/src/reference_plant_page.dart';
import 'package:industrial_facilities_cmms/src/reports_page.dart';

Future<void> tapAfterScrolling(WidgetTester tester, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      220,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.tap(target);
  await tester.pump();
}

void main() {
  testWidgets('more workspace exposes secondary CMMS modules and management', (tester) async {
    Widget? opened;
    var signedOut = false;

    await tester.pumpWidget(
      MaterialApp(
        home: MoreWorkspacePage(
          canManageOnboarding: true,
          assets: const [],
          orders: const [],
          duePlans: const [],
          onDataChanged: () async {},
          onOpen: (page) => opened = page,
          onSignOut: () async => signedOut = true,
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('کاربران و سطح دسترسی'),
      220,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('برنامه PM و بازرسی'), findsOneWidget);
    expect(find.text('فرم‌ها و سوابق اجرایی'), findsOneWidget);
    expect(find.text('پیکربندی کارخانه و مرجع فنی'), findsOneWidget);
    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
    expect(find.text('کاربران و سطح دسترسی'), findsOneWidget);
    expect(find.text('تنظیم مراحل راه‌اندازی'), findsOneWidget);

    await tapAfterScrolling(tester, 'برنامه PM و بازرسی');
    expect(opened, isA<PreventiveMaintenancePage>());

    await tapAfterScrolling(tester, 'فرم‌ها و سوابق اجرایی');
    expect(opened, isA<FormsDocumentsPage>());

    await tapAfterScrolling(tester, 'پیکربندی کارخانه و مرجع فنی');
    expect(opened, isA<ReferencePlantPage>());

    await tapAfterScrolling(tester, 'دستیار مهندسی نگهداری');
    expect(opened, isA<MaintenanceCopilotPage>());

    await tapAfterScrolling(tester, 'گزارش‌های مدیریتی');
    expect(opened, isA<ReportsPage>());

    await tapAfterScrolling(tester, 'کاربران و سطح دسترسی');
    expect(opened, isA<AccessManagementPage>());

    await tapAfterScrolling(tester, 'خروج امن از حساب');
    expect(signedOut, isTrue);
  });

  testWidgets('onboarding settings are hidden from users without permission', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MoreWorkspacePage(
          canManageOnboarding: false,
          assets: const [],
          orders: const [],
          duePlans: const [],
          onDataChanged: () async {},
          onOpen: (_) {},
          onSignOut: () async {},
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.text('کاربران و سطح دسترسی'),
      220,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('تنظیم مراحل راه‌اندازی'), findsNothing);
    expect(find.text('برنامه PM و بازرسی'), findsOneWidget);
    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
    expect(find.text('کاربران و سطح دسترسی'), findsOneWidget);
  });
}
