import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/inspection_checklist_catalog.dart';

void main() {
  group('InspectionChecklistCatalog', () {
    test('provides general, compressor, pump and motor presets', () {
      expect(
        InspectionChecklistCatalog.presets.map((preset) => preset.id),
        containsAll([
          'general',
          'screw-compressor',
          'centrifugal-pump',
          'electric-motor',
        ]),
      );
    });

    test('every inspection point has three outcomes and a unique finding field', () {
      for (final preset in InspectionChecklistCatalog.presets) {
        final fieldsByCode = {
          for (final field in preset.fields) field['code'].toString(): field,
        };
        expect(fieldsByCode.length, preset.fields.length);

        final points = preset.fields.where(
          (field) => field['responseStyle'] == 'inspection-state',
        );
        expect(points, isNotEmpty);

        for (final point in points) {
          expect(point['dataType'], 'enum');
          expect(point['required'], isTrue);
          expect(point['options'], InspectionChecklistCatalog.inspectionStates);
          expect(point['instruction'], isNotEmpty);
          expect(point['acceptanceCriteria'], isNotEmpty);
          expect(['minor', 'major', 'critical'], contains(point['severity']));

          final noteCode = point['noteField'].toString();
          expect(fieldsByCode, contains(noteCode));
          final note = fieldsByCode[noteCode]!;
          expect(note['dataType'], 'text');
          expect(note['conditionalOnField'], point['code']);
          expect(note['conditionalOnValue'], 'نامطلوب');
          expect(note['conditionalRequired'], isTrue);
        }
      }
    });

    test('compressor measurements carry engineering units and criteria', () {
      final preset = InspectionChecklistCatalog.byId('screw-compressor');
      final measurements = preset.fields
          .where((field) => field['responseStyle'] == 'measurement')
          .toList();

      expect(measurements.length, greaterThanOrEqualTo(4));
      expect(
        measurements.map((field) => field['unit']),
        containsAll(['bar', '°C', 'h']),
      );
      for (final measurement in measurements) {
        expect(measurement['acceptanceCriteria'], isNotEmpty);
        expect(measurement['instruction'], isNotEmpty);
      }

      expect(preset.applicableAssetTypeCodes, contains('SCREW-COMPRESSOR'));
    });

    test('pump and motor presets are scoped to their asset type codes', () {
      expect(
        InspectionChecklistCatalog.byId('centrifugal-pump')
            .applicableAssetTypeCodes,
        ['CENTRIFUGAL-PUMP'],
      );
      expect(
        InspectionChecklistCatalog.byId('electric-motor')
            .applicableAssetTypeCodes,
        ['ELECTRIC-MOTOR'],
      );
    });

    test('general checklist is explicitly usable across asset types', () {
      final preset = InspectionChecklistCatalog.byId('general');
      expect(preset.applicableAssetTypeCodes, isEmpty);
      expect(preset.groups, isNotEmpty);
      expect(preset.fields, isNotEmpty);
    });
  });
}
