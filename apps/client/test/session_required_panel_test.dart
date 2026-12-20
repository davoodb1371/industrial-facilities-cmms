import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/session_required_panel.dart';

void main() {
  testWidgets('session recovery panel offers retry without asking for API credentials', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionRequiredPanel(
            onRetry: () async => retries++,
          ),
        ),
      ),
    );

    expect(find.text('نشست سازمانی در دسترس نیست'), findsOneWidget);
    expect(find.text('بازیابی نشست سازمانی'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('آدرس سرویس'), findsNothing);
    expect(find.textContaining('ورود آزمایشی'), findsOneWidget);

    await tester.tap(find.text('بازیابی نشست سازمانی'));
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('session recovery button is disabled while restoration is in progress', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionRequiredPanel(
            loading: true,
            onRetry: () async {},
          ),
        ),
      ),
    );

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
