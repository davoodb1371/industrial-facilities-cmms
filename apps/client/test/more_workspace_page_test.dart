import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/access_management_page.dart';
import 'package:industrial_facilities_cmms/src/forms_documents_page.dart';
import 'package:industrial_facilities_cmms/src/maintenance_copilot_page.dart';
import 'package:industrial_facilities_cmms/src/more_workspace_page.dart';
import 'package:industrial_facilities_cmms/src/preventive_maintenance_page.dart';
import 'package:industrial_facilities_cmms/src/reference_plant_page.dart';
import 'package:industrial_facilities_cmms/src/reports_page.dart';

void main() {
  testWidgets('more workspace exposes secondary CMMS modules and management', (tester) async {
    Widget? opened;
    var signedOut = false;
    var refreshed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: MoreWorkspacePage(
          canManageOnboarding: true,
          assets: const [],
          orders: const [],
          duePlans: const [],
          onDataChanged: () async => refreshed = true,
          onOpen: (page) => opened = page,
          onSignOut: () async => signedOut = true,
        ),
      ),
    );

    expect(find.text('برنامه PM و بازرسی'), findsOneWidget);
    expect(find.text('فرم‌ها و سوابق اجرایی'), findsOneWidget);
    expect(find.text('پیکربندی کارخانه و مرجع فنی'), findsOneWidget);
    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
    expect(find.text('کاربران و سطح دسترسی'), findsOneWidget);
    expect(find.text('تنظیم مراحل راه‌اندازی'), findsOneWidget);

    await tester.tap(find.text('برنامه PM و بازرسی'));
    expect(opened, isA<PreventiveMaintenancePage>());

    await tester.tap(find.text('فرم‌ها و سوابق اجرایی'));
    expect(opened, isA<FormsDocumentsPage>());

    await tester.tap(find.text('پیکربندی کارخانه و مرجع فنی'));
    expect(opened, isA<ReferencePlantPage>());

    await tester.tap(find.text('دستیار مهندسی نگهداری'));
    expect(opened, isA<MaintenanceCopilotPage>());

    await tester.tap(find.text('گزارش‌های مدیریتی'));
    expect(opened, isA<ReportsPage>());

    await tester.tap(find.text('کاربران و سطح دسترسی'));
    expect(opened, isA<AccessManagementPage>());

    await tester.tap(find.text('خروج امن از حساب'));
    await tester.pump();
    expect(signedOut, isTrue);
    expect(refreshed, isFalse);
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

    expect(find.text('تنظیم مراحل راه‌اندازی'), findsNothing);
    expect(find.text('برنامه PM و بازرسی'), findsOneWidget);
    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
    expect(find.text('کاربران و سطح دسترسی'), findsOneWidget);
  });
}
