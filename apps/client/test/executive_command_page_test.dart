import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../lib/main.dart';

void main() {
  testWidgets('the released app entrypoint launches the unified DABERIA workspace', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const IndustrialFacilitiesApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('ورود به DABERIA'), findsOneWidget);
    expect(find.text('نشانی سرور سازمان'), findsOneWidget);

    // The old parallel command shell is no longer the production entrypoint.
    expect(find.text('مرکز فرمان نگهداری و دارایی‌ها'), findsNothing);
    expect(find.text('ورود دمو / اتصال به سرور'), findsNothing);
  });
}
