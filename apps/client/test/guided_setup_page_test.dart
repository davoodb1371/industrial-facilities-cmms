import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:industrial_facilities_cmms/src/guided_setup_page.dart';

void main() {
  testWidgets('all eleven setup steps remain visible with clear required and optional states', (tester) async {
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
    expect(find.text('هر ۱۱ مرحله را ببینید و قدم‌به‌قدم پیش بروید'), findsOneWidget);
    expect(find.text('آشنایی با گردش‌کار دابریا'), findsOneWidget);
    expect(find.text('ثبت شناسنامه اولین تجهیز'), findsOneWidget);
    expect(find.text('تکمیل BOM تجهیز'), findsOneWidget);
    expect(find.text('صدور اولین دستورکار'), findsOneWidget);
    expect(find.text('تعریف سایت کارخانه'), findsOneWidget);
    expect(find.text('۱۱ مرحله در کل • ۴ مرحله اجباری'), findsOneWidget);
    expect(find.text('۰ از ۴ اجباری'), findsOneWidget);
    expect(find.text('اختیاری • بعداً'), findsWidgets);
    expect(find.text('در انتظار گام قبلی'), findsWidgets);
    expect(find.text('گام اجباری بعدی'), findsOneWidget);
  });

  testWidgets('the next mandatory step unlocks only after real completion is refreshed', (tester) async {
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
    expect(find.text('تکمیل BOM تجهیز'), findsOneWidget);
    expect(find.text('در انتظار گام قبلی'), findsWidgets);

    final startAsset = find.text('ثبت تجهیز');
    await tester.ensureVisible(startAsset);
    await tester.tap(startAsset);
    await tester.pump();
    expect(opened, ['asset']);

    assetComplete = true;
    await tester.pumpWidget(page());
    expect(find.text('تکمیل و تأیید شد'), findsOneWidget);
    expect(find.text('تکمیل BOM تجهیز'), findsOneWidget);
    expect(find.text('صدور اولین دستورکار'), findsOneWidget);
    expect(find.text('۱ از ۳ اجباری'), findsOneWidget);
  });

  testWidgets('each available incomplete step exposes an explicit server verification action', (tester) async {
    var refreshCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const ['asset'],
          completion: const {'asset': false},
          onOpenStep: (_) {},
          onRefresh: () => refreshCount++,
          canManageSettings: false,
          onOpenSettings: () {},
        ),
      ),
    );

    final verify = find.text('ثبت شد؛ بررسی و تأیید').first;
    await tester.ensureVisible(verify);
    await tester.tap(verify);
    await tester.pump();

    expect(refreshCount, 1);
  });

  testWidgets('guided setup progress is derived from completed required tenant records', (tester) async {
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

    expect(find.text('۲ از ۳ اجباری'), findsOneWidget);
    expect(find.text('ایجاد دستورکار'), findsOneWidget);
    expect(find.text('تعریف سایت کارخانه'), findsOneWidget);
    expect(find.text('ثبت شناسنامه اولین تجهیز'), findsOneWidget);
    expect(find.text('تکمیل و تأیید شد'), findsWidgets);
    expect(find.text('گام اجباری بعدی'), findsOneWidget);
  });

  testWidgets('when no operational steps are required, all eleven remain available as optional tasks', (tester) async {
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

    expect(find.text('۰ از ۰ اجباری'), findsOneWidget);
    expect(find.text('۱۱ مرحله در کل • ۰ مرحله اجباری'), findsOneWidget);
    expect(find.text('هیچ مرحله عملیاتی اجباری تعیین نشده است. می‌توانید مراحل اختیاری را هر زمان لازم شد انجام دهید.'), findsOneWidget);
    expect(find.text('تعریف سایت کارخانه'), findsOneWidget);
    expect(find.text('دعوت عضو و تعیین دسترسی'), findsOneWidget);
    expect(find.text('اختیاری • بعداً'), findsWidgets);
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
  testWidgets('member can finish guided setup and enter the workspace explicitly', (tester) async {
    var continueCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const ['asset', 'workOrder'],
          completion: const {'asset': false, 'workOrder': false},
          onOpenStep: (_) {},
          onRefresh: () {},
          canManageSettings: false,
          onOpenSettings: () {},
          hasContinuedToWorkspace: false,
          onContinueToWorkspace: () => continueCount++,
        ),
      ),
    );

    final finish = find.text('پایان راه‌اندازی و ورود به داشبورد');
    await tester.ensureVisible(finish);
    await tester.tap(finish);
    await tester.pump();

    expect(continueCount, 1);
  });

  testWidgets('continued member sees a direct return-to-dashboard action', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          requiredSteps: const [],
          completion: const {},
          onOpenStep: (_) {},
          onRefresh: () {},
          canManageSettings: false,
          onOpenSettings: () {},
          hasContinuedToWorkspace: true,
          onContinueToWorkspace: () {},
        ),
      ),
    );

    expect(find.text('بازگشت به داشبورد'), findsOneWidget);
  });

}
