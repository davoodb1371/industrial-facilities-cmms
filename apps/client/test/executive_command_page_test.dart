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
}
