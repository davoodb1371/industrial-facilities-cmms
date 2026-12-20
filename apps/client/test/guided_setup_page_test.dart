import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:industrial_facilities_cmms/src/guided_setup_page.dart';

void main() {
  testWidgets('guided setup exposes the required equipment, plan and work-order steps', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          hasAssets: false,
          hasMaintenancePlans: false,
          hasWorkOrders: false,
          onOpenAssets: () {},
          onOpenWorkOrders: () {},
          onRefresh: () {},
        ),
      ),
    );

    expect(find.text('راهنمای اجباری شروع کار'), findsOneWidget);
    expect(find.text('ثبت یا انتخاب اولین تجهیز'), findsOneWidget);
    expect(find.text('تعریف برنامه برای همان تجهیز'), findsOneWidget);
    expect(find.text('صدور اولین دستورکار اجرایی'), findsOneWidget);
    expect(find.text('۰ از ۳ مرحله'), findsOneWidget);
    expect(find.text('رد کردن راه‌اندازی'), findsNothing);
  });

  testWidgets('guided setup calculates progress from persisted operational records', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          hasAssets: true,
          hasMaintenancePlans: true,
          hasWorkOrders: false,
          onOpenAssets: () {},
          onOpenWorkOrders: () {},
          onRefresh: () {},
        ),
      ),
    );

    expect(find.text('۲ از ۳ مرحله'), findsOneWidget);
    expect(find.text('تکمیل شد'), findsNWidgets(2));
    expect(find.text('ایجاد دستورکار'), findsOneWidget);
  });

  testWidgets('guided setup actions open the corresponding workflows', (tester) async {
    var assetsOpened = 0;
    var ordersOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: GuidedSetupPage(
          hasAssets: false,
          hasMaintenancePlans: false,
          hasWorkOrders: false,
          onOpenAssets: () => assetsOpened++,
          onOpenWorkOrders: () => ordersOpened++,
          onRefresh: () {},
        ),
      ),
    );

    await tester.tap(find.text('ثبت تجهیز'));
    await tester.pump();
    await tester.ensureVisible(find.text('ایجاد دستورکار'));
    await tester.tap(find.text('ایجاد دستورکار'));
    await tester.pump();

    expect(assetsOpened, 1);
    expect(ordersOpened, 1);
  });
}
