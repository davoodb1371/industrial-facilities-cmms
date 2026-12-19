import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:industrial_facilities_cmms/src/forms_documents_page.dart';

void main() {
  testWidgets(
    'inspection workbench uses clear result labels and reveals a required finding',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final template = <String, dynamic>{
        'id': 'inspection-template-1',
        'title': 'بازرسی دوره‌ای کمپرسور اسکرو',
        'code': 'COMP-INS-01',
        'version': 1,
        'schema': <String, dynamic>{
          'applicableAssetTypeCodes': ['SCREW-COMPRESSOR'],
          'groups': [
            {'code': 'visual', 'title': 'بازدید ظاهری'},
            {'code': 'measure', 'title': 'اندازه‌گیری‌ها'},
          ],
          'fields': [
            {
              'code': 'leakage',
              'label': 'نشتی روغن و اتصالات',
              'dataType': 'enum',
              'options': ['مطلوب', 'نامطلوب', 'قابل اعمال نیست'],
              'required': true,
              'section': 'visual',
              'responseStyle': 'inspection-state',
              'severity': 'critical',
              'instruction': 'بدنه و اتصالات را از نظر آثار نشتی بررسی کنید.',
              'acceptanceCriteria': 'نبود نشتی قابل مشاهده؛ معیار مصوب سایت.',
              'executionGuide': {
                'purpose': 'آموزش اجرای صحیح بازرسی',
                'steps': ['تگ تجهیز را مشخص کنید.', 'از محل امن اتصالات را مشاهده کنید.'],
                'record': ['محل دقیق و زمان را ثبت کنید.'],
                'tools': ['چراغ بازرسی'],
                'safety': ['بدون LOTO اتصال را باز نکنید.'],
                'evidence': ['عکس واضح از محل عیب.'],
                'stop': ['در صورت خطر کار را متوقف کنید.'],
                'reference': 'دستورالعمل OEM',
              },
            },
            {
              'code': 'leakageFinding',
              'label': 'شرح یافته / دلیل عدم کاربرد و اقدام پیشنهادی',
              'dataType': 'text',
              'required': false,
              'section': 'visual',
              'conditionalOnField': 'leakage',
              'conditionalOnValues': ['نامطلوب', 'قابل اعمال نیست'],
              'conditionalRequired': true,
            },
            {
              'code': 'dischargePressure',
              'label': 'فشار خروجی',
              'dataType': 'decimal',
              'required': false,
              'section': 'measure',
              'unit': 'bar',
              'responseStyle': 'measurement',
              'instruction': 'عدد نمایشگر را در شرایط پایدار ثبت کنید.',
              'acceptanceCriteria': 'با محدوده دفترچه همان مدل و تنظیمات سایت مقایسه شود.',
            },
          ],
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: FormSubmissionDialog(
                template: template,
                sites: [
                  {'id': 'site-1', 'name': 'سایت آزمون'},
                ],
                assets: [
                  {
                    'id': 'asset-1',
                    'siteId': 'site-1',
                    'assetTypeId': 'type-1',
                    'code': 'AC-101',
                    'name': 'کمپرسور اسکرو شماره ۱',
                  },
                ],
                assetTypes: [
                  {
                    'id': 'type-1',
                    'code': 'SCREW-COMPRESSOR',
                    'name': 'کمپرسور اسکرو',
                  },
                ],
                workOrders: const [],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ثبت نتیجه بازرسی'), findsOneWidget);
      expect(find.text('راهنمای نتیجه'), findsOneWidget);
      expect(find.text('قبول'), findsOneWidget);
      expect(find.text('مردود'), findsOneWidget);
      expect(find.text('نامرتبط'), findsOneWidget);
      expect(find.text('معیار پذیرش / مرجع فنی'), findsNWidgets(2));
      expect(find.text('راهنمای اجرایی تکنسین'), findsNWidgets(2));
      expect(find.text('چه چیزی و کجا ثبت شود؟'), findsNWidgets(2));
      expect(find.text('فشار خروجی'), findsOneWidget);

      final rejectedButton = find.widgetWithText(OutlinedButton, 'مردود');
      await tester.ensureVisible(rejectedButton);
      await tester.pumpAndSettle();
      await tester.tap(rejectedButton);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('در حالت مردود، محل دقیق، وضعیت و گستره عیب'),
        findsOneWidget,
      );
      expect(
        find.textContaining('شرح یافته / دلیل عدم کاربرد و اقدام پیشنهادی'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(OutlinedButton, 'نامرتبط'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('شرح یافته / دلیل عدم کاربرد و اقدام پیشنهادی'),
        findsOneWidget,
      );
    },
  );
}
