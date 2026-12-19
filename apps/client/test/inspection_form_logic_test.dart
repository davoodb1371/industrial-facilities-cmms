import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/inspection_form_logic.dart';

void main() {
  group('InspectionFormLogic', () {
    const finding = <String, dynamic>{
      'code': 'leakFinding',
      'dataType': 'text',
      'conditionalOnField': 'leakage',
      'conditionalOnValue': 'نامطلوب',
      'conditionalRequired': true,
    };
    const leakage = <String, dynamic>{
      'code': 'leakage',
      'required': true,
    };

    test('hides nonconformance detail until the inspection point fails', () {
      expect(InspectionFormLogic.isVisible(finding, {}), isFalse);
      expect(
        InspectionFormLogic.isVisible(finding, {'leakage': 'مطلوب'}),
        isFalse,
      );
      expect(
        InspectionFormLogic.isVisible(finding, {'leakage': 'نامطلوب'}),
        isTrue,
      );
      expect(
        InspectionFormLogic.isRequired(finding, {'leakage': 'نامطلوب'}),
        isTrue,
      );
    });

    test('requires a reason when an inspection point is not applicable', () {
      const note = <String, dynamic>{
        'code': 'pointReason',
        'dataType': 'text',
        'conditionalOnField': 'point',
        'conditionalOnValues': ['نامطلوب', 'قابل اعمال نیست'],
        'conditionalRequired': true,
      };

      expect(
        InspectionFormLogic.isVisible(note, {'point': 'قابل اعمال نیست'}),
        isTrue,
      );
      expect(
        InspectionFormLogic.isRequired(note, {'point': 'قابل اعمال نیست'}),
        isTrue,
      );
      expect(
        InspectionFormLogic.isVisible(note, {'point': 'مطلوب'}),
        isFalse,
      );
    });

    test('supports multiple conditional parent outcomes', () {
      const field = <String, dynamic>{
        'conditionalOnField': 'condition',
        'conditionalOnValues': ['نامطلوب', 'نیازمند بررسی'],
      };
      expect(
        InspectionFormLogic.isVisible(field, {'condition': 'نیازمند بررسی'}),
        isTrue,
      );
      expect(
        InspectionFormLogic.isVisible(field, {'condition': 'مطلوب'}),
        isFalse,
      );
    });

    test('uses clear inspection labels without changing persisted values', () {
      expect(InspectionFormLogic.inspectionStateLabel('مطلوب'), 'قبول');
      expect(InspectionFormLogic.inspectionStateLabel('نامطلوب'), 'مردود');
      expect(
        InspectionFormLogic.inspectionStateLabel('قابل اعمال نیست'),
        'نامرتبط',
      );
      expect(InspectionFormLogic.inspectionStateLabel('سایر'), 'سایر');
      expect(InspectionFormLogic.isInspectionPass('مطلوب'), isTrue);
      expect(InspectionFormLogic.isInspectionFailure('نامطلوب'), isTrue);
      expect(InspectionFormLogic.isInspectionFailure('قابل اعمال نیست'), isFalse);
    });

    test('provides backward-compatible execution guidance for older templates', () {
      final guide = InspectionFormLogic.executionGuideFor({
        'code': 'pressureReading',
        'label': 'فشار خروجی',
        'dataType': 'decimal',
        'unit': 'bar',
        'instruction': 'قرائت را از گیج نصب‌شده ثبت کنید.',
        'acceptanceCriteria': 'با محدوده OEM مقایسه شود.',
      });
      expect(guide['steps'], isNotEmpty);
      expect((guide['steps'] as List).join(' '), contains('گیج'));
      expect((guide['record'] as List).join(' '), contains('bar'));
      expect(guide['safety'], isNotEmpty);
      expect(guide['stop'], isNotEmpty);
    });

    test('counts an explicit false answer but not an untouched boolean', () {
      expect(InspectionFormLogic.hasAnswer(null), isFalse);
      expect(InspectionFormLogic.hasAnswer(false), isTrue);
      expect(InspectionFormLogic.hasAnswer(true), isTrue);
    });

    test('recalculates required progress when a conditional field appears', () {
      final fields = <Map<String, dynamic>>[
        leakage,
        finding,
        {'code': 'optional', 'required': false},
      ];
      expect(InspectionFormLogic.requiredFieldCount(fields, {}), 1);
      expect(
        InspectionFormLogic.completedRequiredCount(fields, {'leakage': 'مطلوب'}),
        1,
      );
      expect(
        InspectionFormLogic.requiredFieldCount(
          fields,
          {'leakage': 'نامطلوب'},
        ),
        2,
      );
      expect(
        InspectionFormLogic.completedRequiredCount(
          fields,
          {'leakage': 'نامطلوب', 'leakFinding': 'نشتی در فلنج'},
        ),
        2,
      );
    });

    test('returns only fields whose conditions currently apply', () {
      final fields = <Map<String, dynamic>>[
        leakage,
        finding,
        {'code': 'temperature', 'dataType': 'decimal'},
      ];
      final visible = InspectionFormLogic.visibleFields(
        fields,
        {'leakage': 'مطلوب'},
      );
      expect(visible.map((field) => field['code']),
          ['leakage', 'temperature']);
    });
  });
}
