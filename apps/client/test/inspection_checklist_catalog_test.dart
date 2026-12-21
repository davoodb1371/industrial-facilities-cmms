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
          'gearbox',
          'industrial-fan',
          'reciprocating-compressor',
          'air-dryer',
          'air-receiver',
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
          expect(point.containsKey('instruction'), isFalse);
          expect(point.containsKey('acceptanceCriteria'), isFalse);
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

    test('compressor measurements keep engineering units without activity descriptions', () {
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
        expect(measurement.containsKey('instruction'), isFalse);
        expect(measurement.containsKey('acceptanceCriteria'), isFalse);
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


    test('new specialist checklists match the equipment registry type codes', () {
      const expected = <String, String>{
        'gearbox': 'GEARBOX',
        'industrial-fan': 'INDUSTRIAL-FAN',
        'reciprocating-compressor': 'RECIPROCATING-COMPRESSOR',
        'air-dryer': 'AIR-DRYER',
        'air-receiver': 'AIR-RECEIVER',
      };

      for (final entry in expected.entries) {
        final preset = InspectionChecklistCatalog.byId(entry.key);
        expect(preset.applicableAssetTypeCodes, [entry.value]);
        expect(preset.groups, isNotEmpty);
        expect(preset.fields, isNotEmpty);
      }
    });

    test('specialist checklists keep typed fields without embedded activity descriptions', () {
      for (final id in [
        'gearbox',
        'industrial-fan',
        'reciprocating-compressor',
        'air-dryer',
        'air-receiver',
      ]) {
        final preset = InspectionChecklistCatalog.byId(id);
        final inspectionPoints = preset.fields.where(
          (field) => field['responseStyle'] == 'inspection-state',
        );
        final measurements = preset.fields.where(
          (field) => field['responseStyle'] == 'measurement',
        );

        expect(inspectionPoints, isNotEmpty, reason: id);
        for (final point in inspectionPoints) {
          expect(point.containsKey('instruction'), isFalse, reason: point['code'].toString());
          expect(point.containsKey('acceptanceCriteria'), isFalse, reason: point['code'].toString());
          expect(point['severity'], isIn(['minor', 'major', 'critical']));
        }

        for (final measurement in measurements) {
          expect(measurement['dataType'], 'decimal', reason: measurement['code'].toString());
          expect(measurement['unit'], isNotEmpty, reason: measurement['code'].toString());
          expect(measurement.containsKey('instruction'), isFalse, reason: measurement['code'].toString());
          expect(measurement.containsKey('acceptanceCriteria'), isFalse, reason: measurement['code'].toString());
        }
      }
    });

    test('general checklist is explicitly usable across asset types', () {
      final preset = InspectionChecklistCatalog.byId('general');
      expect(preset.applicableAssetTypeCodes, isEmpty);
      expect(preset.groups, isNotEmpty);
      expect(preset.fields, isNotEmpty);
    });
  });
}
