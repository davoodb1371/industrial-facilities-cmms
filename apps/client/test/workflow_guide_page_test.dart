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
    expect(find.textContaining('شناسنامه تجهیز و پیشنهادهای اختصاصی'), findsOneWidget);
    expect(find.textContaining('درخت تجهیز و BOM'), findsOneWidget);
    expect(find.textContaining('دستورکار، اجرا و چاپ میدانی'), findsOneWidget);
    expect(find.textContaining('کدهای REF'), findsOneWidget);
  });

  testWidgets('workflow guide acknowledges only after explicit user confirmation', (tester) async {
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
    final continueButton = find.byType(FilledButton);
    expect(continueButton, findsOneWidget);
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(completed, 1);
  });
}
