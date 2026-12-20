import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:industrial_facilities_cmms/src/workflow_guide_page.dart';

void main() {
  testWidgets('workflow guide explains the equipment-first process', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WorkflowGuidePage(onComplete: () async {}),
      ),
    );

    expect(find.text('آشنایی با گردش‌کار دابریا'), findsOneWidget);
    expect(find.text('شناسنامه تجهیز و پیشنهادهای اختصاصی'), findsOneWidget);
    expect(find.text('درخت تجهیز و BOM'), findsOneWidget);
    expect(find.text('دستورکار، اجرا و چاپ میدانی'), findsOneWidget);
    expect(find.text('کدهای REF شناسه مرجع موقت هستند'), findsOneWidget);
  });

  testWidgets('workflow guide acknowledges only after the user confirms', (tester) async {
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: WorkflowGuidePage(
          onComplete: () async {
            completed++;
          },
        ),
      ),
    );

    expect(completed, 0);
    await tester.tap(find.text('راهنما را مطالعه کردم؛ ادامه'));
    await tester.pumpAndSettle();
    expect(completed, 1);
  });
}
