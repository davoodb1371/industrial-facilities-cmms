import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:industrial_facilities_cmms/src/guided_setup_page.dart';

void main() {
  testWidgets('guided setup displays only manager-selected mandatory steps', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const ['asset', 'bom', 'workOrder'],
          completion: const {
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
    expect(find.text('ثبت شناسنامه اولین تجهیز'), findsOneWidget);
    expect(find.text('تکمیل BOM تجهیز'), findsOneWidget);
    expect(find.text('صدور اولین دستورکار'), findsOneWidget);
    expect(find.text('تعریف سایت کارخانه'), findsNothing);
    expect(find.text('۰ از ۳ مرحله'), findsOneWidget);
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
    expect(find.text('تکمیل شد'), findsNWidgets(2));
    expect(find.text('ایجاد دستورکار'), findsOneWidget);
  });

  testWidgets('manager can disable every required setup step', (tester) async {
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
    expect(find.text('مدیر سازمان در حال حاضر مرحله اجباری‌ای تعیین نکرده است.'), findsOneWidget);
    expect(find.text('تعریف سایت کارخانه'), findsNothing);
  });

  testWidgets('guided setup opens the selected workflow and refreshes on request', (tester) async {
    final opened = <String>[];
    var refreshCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const ['asset', 'workOrder'],
          completion: const {'asset': false, 'workOrder': false},
          onOpenStep: opened.add,
          onRefresh: () => refreshCount++,
          canManageSettings: false,
          onOpenSettings: () {},
        ),
      ),
    );

    await tester.tap(find.text('ثبت تجهیز'));
    await tester.pump();
    expect(opened, ['asset']);

    await tester.ensureVisible(find.text('ایجاد دستورکار'));
    await tester.tap(find.text('ایجاد دستورکار'));
    await tester.pump();
    expect(opened, ['asset', 'workOrder']);

    await tester.ensureVisible(find.text('بررسی دوباره وضعیت راه‌اندازی'));
    await tester.tap(find.text('بررسی دوباره وضعیت راه‌اندازی'));
    await tester.pump();
    expect(refreshCount, 1);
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
