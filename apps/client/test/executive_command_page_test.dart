import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../lib/src/executive_command_page.dart';

void main() {
  testWidgets('shows the redesigned command center and a connection path', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: ExecutiveCommandPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('DABERIA'), findsOneWidget);
    expect(find.text('مرکز فرمان نگهداری و دارایی‌ها'), findsOneWidget);
    expect(find.text('اتصال به محیط کاری برقرار نیست'), findsOneWidget);
    expect(find.text('ورود دمو / اتصال به سرور'), findsOneWidget);
  });
  testWidgets('mobile navigation follows the maintenance workflow and exposes secondary sections', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: ExecutiveCommandPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('خانه'), findsOneWidget);
    expect(find.text('تجهیزات'), findsOneWidget);
    expect(find.text('برنامه PM'), findsOneWidget);
    expect(find.text('دستورکار'), findsOneWidget);
    expect(find.text('بیشتر'), findsOneWidget);

    await tester.tap(find.text('برنامه PM'));
    // The PM workspace intentionally shows an indeterminate loading indicator
    // while restoring the shared session. Do not wait for an infinite animation
    // to settle; pump a bounded interval and assert the destination rendered.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('نگهداری پیشگیرانه'), findsOneWidget);

    await tester.tap(find.text('بیشتر'));
    await tester.pumpAndSettle();
    expect(find.text('گزارش عملیات'), findsOneWidget);
    expect(find.text('فرم‌ها و مدارک'), findsOneWidget);

    await tester.tap(find.text('گزارش عملیات'));
    // Reports also restore the shared session and can display a progress
    // indicator, so use bounded pumping instead of pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('گزارش‌های مدیریتی'), findsOneWidget);
  });

}
