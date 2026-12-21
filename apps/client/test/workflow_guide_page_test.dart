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

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.textContaining('شناسنامه تجهیز و پیشنهادهای اختصاصی'),
      180,
      scrollable: scrollable,
    );
    expect(find.textContaining('شناسنامه تجهیز و پیشنهادهای اختصاصی'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.textContaining('درخت تجهیز و BOM'),
      180,
      scrollable: scrollable,
    );
    expect(find.textContaining('درخت تجهیز و BOM'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.textContaining('دستورکار، اجرا و چاپ میدانی'),
      180,
      scrollable: scrollable,
    );
    expect(find.textContaining('دستورکار، اجرا و چاپ میدانی'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.textContaining('کدهای REF'),
      180,
      scrollable: scrollable,
    );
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
    final scrollable = find.byType(Scrollable).first;
    final continueLabel = find.textContaining('راهنما را مطالعه کردم');
    await tester.scrollUntilVisible(
      continueLabel,
      220,
      scrollable: scrollable,
    );
    expect(continueLabel, findsOneWidget);
    await tester.tap(continueLabel);
    await tester.pumpAndSettle();
    expect(completed, 1);
  });
}
