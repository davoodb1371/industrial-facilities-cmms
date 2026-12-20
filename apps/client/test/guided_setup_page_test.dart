import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:industrial_facilities_cmms/src/guided_setup_page.dart';

void main() {
  testWidgets('guided setup exposes only the first incomplete required step', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const ['workflowGuide', 'asset', 'bom', 'workOrder'],
          completion: const {
            'workflowGuide': false,
            'asset': false,
            'bom': false,
            'workOrder': false,
            'site': true,
          },
          onOpenStep: (_) {},
          onRefresh: () {},
          canManageSettings: false,
          onOpenSettings: () {},
        ),
      ),
    );

    expect(find.text('راه‌اندازی سازمان'), findsOneWidget);
    expect(find.text('آشنایی با گردش‌کار دابریا'), findsOneWidget);
    expect(find.text('خواندن راهنما'), findsOneWidget);
    expect(find.text('ثبت شناسنامه اولین تجهیز'), findsNothing);
    expect(find.text('تکمیل BOM تجهیز'), findsNothing);
    expect(find.text('صدور اولین دستورکار'), findsNothing);
    expect(find.text('تعریف سایت کارخانه'), findsNothing);
    expect(find.text('۰ از ۴ مرحله'), findsOneWidget);
  });

  testWidgets('the next required step appears only after real completion is refreshed', (tester) async {
    final opened = <String>[];
    var assetComplete = false;
    Widget page() => MaterialApp(
          home: GuidedSetupPage(
            requiredSteps: const ['asset', 'bom', 'workOrder'],
            completion: {
              'asset': assetComplete,
              'bom': false,
              'workOrder': false,
            },
            onOpenStep: opened.add,
            onRefresh: () {},
            canManageSettings: false,
            onOpenSettings: () {},
          ),
        );

    await tester.pumpWidget(page());
    expect(find.text('ثبت شناسنامه اولین تجهیز'), findsOneWidget);
    expect(find.text('تکمیل BOM تجهیز'), findsNothing);

    await tester.tap(find.text('ثبت تجهیز'));
    await tester.pump();
    expect(opened, ['asset']);

    assetComplete = true;
    await tester.pumpWidget(page());
    expect(find.text('ثبت شناسنامه اولین تجهیز'), findsNothing);
    expect(find.text('تکمیل BOM تجهیز'), findsOneWidget);
    expect(find.text('صدور اولین دستورکار'), findsNothing);
    expect(find.text('۱ از ۳ مرحله'), findsOneWidget);
  });

  testWidgets('guided setup progress is derived from required tenant records', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const ['site', 'asset', 'workOrder'],
          completion: const {
            'site': true,
            'asset': true,
            'workOrder': false,
            'bom': true,
          },
          onOpenStep: (_) {},
          onRefresh: () {},
          canManageSettings: false,
          onOpenSettings: () {},
        ),
      ),
    );

    expect(find.text('۲ از ۳ مرحله'), findsOneWidget);
    expect(find.text('ایجاد دستورکار'), findsOneWidget);
    expect(find.text('تعریف سایت کارخانه'), findsNothing);
    expect(find.text('ثبت شناسنامه اولین تجهیز'), findsNothing);
    expect(find.text('تکمیل شد'), findsNothing);
  });

  testWidgets('an empty optional-step policy does not expose unrelated setup tasks', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const [],
          completion: const {},
          onOpenStep: (_) {},
          onRefresh: () {},
          canManageSettings: false,
          onOpenSettings: () {},
        ),
      ),
    );

    expect(find.text('۰ از ۰ مرحله'), findsOneWidget);
    expect(find.text('همه مراحل الزامی تکمیل شده‌اند؛ داشبورد عملیاتی آماده ورود است.'), findsOneWidget);
    expect(find.text('تعریف سایت کارخانه'), findsNothing);
  });

  testWidgets('tenant manager can open mandatory-step settings before dashboard unlock', (tester) async {
    var settingsOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const ['asset'],
          completion: const {'asset': false},
          onOpenStep: (_) {},
          onRefresh: () {},
          canManageSettings: true,
          onOpenSettings: () => settingsOpened++,
        ),
      ),
    );

    await tester.ensureVisible(find.text('تنظیم مراحل اجباری توسط مدیر'));
    await tester.tap(find.text('تنظیم مراحل اجباری توسط مدیر'));
    await tester.pump();
    expect(settingsOpened, 1);
  });
}
