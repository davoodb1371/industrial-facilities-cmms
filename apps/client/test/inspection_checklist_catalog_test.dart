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
          expect(point['instruction'], isNotEmpty);
          expect(point['acceptanceCriteria'], isNotEmpty);
          expect(['minor', 'major', 'critical'], contains(point['severity']));

          final noteCode = point['noteField'].toString();
          expect(fieldsByCode, contains(noteCode));
          final note = fieldsByCode[noteCode]!;
          expect(note['dataType'], 'text');
          expect(note['conditionalOnField'], point['code']);
          expect(
            note['conditionalOnValues'],
            ['نامطلوب', 'قابل اعمال نیست'],
          );
          expect(note['conditionalRequired'], isTrue);
        }
      }
    });

    test('compressor measurements carry engineering units and criteria', () {
      final preset = InspectionChecklistCatalog.byId('screw-compressor');
      final pointCodes = preset.fields
          .where((field) => field['responseStyle'] == 'inspection-state')
          .map((field) => field['code'])
          .toSet();
      expect(
        pointCodes,
        containsAll([
          'compressorOilCoolerCondition',
          'compressorCondensateDrain',
          'compressorDriveGuard',
          'compressorControlSequence',
        ]),
      );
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

    test('every new specialist checklist has documented inspection and measurement criteria', () {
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
          expect(point['instruction'], isNotEmpty, reason: point['code'].toString());
          expect(point['acceptanceCriteria'], isNotEmpty, reason: point['code'].toString());
          expect(point['severity'], isIn(['minor', 'major', 'critical']));
        }

        for (final measurement in measurements) {
          expect(measurement['dataType'], 'decimal', reason: measurement['code'].toString());
          expect(measurement['unit'], isNotEmpty, reason: measurement['code'].toString());
          expect(measurement['instruction'], isNotEmpty, reason: measurement['code'].toString());
          expect(measurement['acceptanceCriteria'], isNotEmpty, reason: measurement['code'].toString());
        }
      }
    });

    test('every inspection item includes a technician execution guide', () {
      for (final preset in InspectionChecklistCatalog.presets) {
        final guidedFields = preset.fields.where(
          (field) =>
              field['responseStyle'] == 'inspection-state' ||
              field['responseStyle'] == 'measurement',
        );
        expect(guidedFields, isNotEmpty, reason: preset.id);
        for (final field in guidedFields) {
          final guide = Map<String, dynamic>.from(
            field['executionGuide'] as Map,
          );
          for (final key in [
            'steps',
            'tools',
            'record',
            'safety',
            'evidence',
            'stop',
          ]) {
            expect(guide[key], isA<List>(), reason: '${preset.id}/${field['code']}/$key');
            expect((guide[key] as List), isNotEmpty,
                reason: '${preset.id}/${field['code']}/$key');
          }
          expect(guide['reference'], isNotEmpty);
        }
      }
    });

    test('pressure gauge instruction explains safe reading and exact recording', () {
      final preset = InspectionChecklistCatalog.byId('air-receiver');
      final gauge = preset.fields.firstWhere(
        (field) => field['code'] == 'receiverPressureGauge',
      );
      final guide = Map<String, dynamic>.from(gauge['executionGuide'] as Map);
      final steps = (guide['steps'] as List).join(' ');
      final record = (guide['record'] as List).join(' ');
      final safety = (guide['safety'] as List).join(' ');

      expect(steps, contains('خطای دید'));
      expect(steps, contains('روب'));
      expect(record, contains('تگ ابزار'));
      expect(record, contains('گواهی کالیبراسیون'));
      expect(safety, contains('تحت فشار'));
      expect(
        preset.fields.map((field) => field['code']),
        contains('receiverSafetyValve'),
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
