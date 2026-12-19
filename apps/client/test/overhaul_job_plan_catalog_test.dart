import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/overhaul_job_plan_catalog.dart';

void main() {
  group('OverhaulJobPlanCatalog', () {
    test('provides equipment-specific overhaul plans', () {
      expect(
        OverhaulJobPlanCatalog.presets.map((plan) => plan.id),
        containsAll([
          'screw-compressor-overhaul',
          'reciprocating-compressor-overhaul',
          'centrifugal-pump-overhaul',
          'electric-motor-overhaul',
          'gearbox-overhaul',
          'industrial-fan-overhaul',
          'refrigerated-air-dryer-overhaul',
          'desiccant-air-dryer-overhaul',
          'air-receiver-overhaul',
        ]),
      );
    });

    test('every overhaul activity has execution, recording and safety details', () {
      for (final plan in OverhaulJobPlanCatalog.presets) {
        expect(plan.plannerRequirements, isNotEmpty, reason: plan.id);
        expect(plan.safetyBoundary, isNotEmpty, reason: plan.id);
        expect(plan.groups, isNotEmpty, reason: plan.id);
        expect(plan.fields, isNotEmpty, reason: plan.id);

        for (final field in plan.fields) {
          expect(field['required'], isTrue, reason: '${plan.id}/${field['code']}');
          expect(field['instruction'], isNotEmpty,
              reason: '${plan.id}/${field['code']}');
          expect(field['acceptanceCriteria'], isNotEmpty,
              reason: '${plan.id}/${field['code']}');
          final guide = Map<String, dynamic>.from(
            field['executionGuide'] as Map,
          );
          expect(guide['steps'], isNotEmpty, reason: field['code'].toString());
          expect(guide['record'], isNotEmpty, reason: field['code'].toString());
          expect(guide['safety'], isNotEmpty, reason: field['code'].toString());
          expect(guide['stop'], isNotEmpty, reason: field['code'].toString());
          expect(guide['reference'], isNotEmpty, reason: field['code'].toString());
        }
      }
    });


    test('refrigerated and desiccant dryers use different service procedures', () {
      final refrigerated = OverhaulJobPlanCatalog.byId(
        'refrigerated-air-dryer-overhaul',
      );
      final desiccant = OverhaulJobPlanCatalog.byId(
        'desiccant-air-dryer-overhaul',
      );
      expect(
        refrigerated.fields.map((field) => field['code']),
        contains('rDryerRefrigerantRepair'),
      );
      expect(
        desiccant.fields.map((field) => field['code']),
        contains('dDryerMediaReplace'),
      );
      expect(
        refrigerated.plannerRequirements.join(' '),
        contains('مبرد'),
      );
      expect(
        desiccant.plannerRequirements.join(' '),
        contains('مدیای جاذب'),
      );
    });

    test('reciprocating compressor plan records cylinder and ring clearances', () {
      final plan = OverhaulJobPlanCatalog.byId(
        'reciprocating-compressor-overhaul',
      );
      expect(
        plan.fields.map((field) => field['code']),
        containsAll(['pistonInspect', 'pistonClearances', 'pistonLubricant']),
      );
      expect(
        plan.plannerRequirements.join(' '),
        contains('رینگ‌گپ'),
      );
    });
    test('compressor lubrication is OEM-gated rather than guessed', () {
      final plan = OverhaulJobPlanCatalog.byId('screw-compressor-overhaul');
      final step = plan.fields.firstWhere(
        (field) => field['code'] == 'compLubricant',
      );
      expect(
        (step['instruction'] as String),
        contains('مدل و سریال دقیق'),
      );
      expect((step['executionGuide'] as Map)['stop'], isNotEmpty);
      expect(
        plan.plannerRequirements.join(' '),
        contains('گرید'),
      );
      expect(
        plan.plannerRequirements.join(' '),
        contains('تأیید'),
      );
    });

    test('pressure vessel plan requires qualified inspection and does not invent test pressure', () {
      final plan = OverhaulJobPlanCatalog.byId('air-receiver-overhaul');
      final steps = plan.fields.map((field) => field['instruction'].toString()).join(' ');
      expect(steps, contains('توسط بازرس/مهندس صلاحیت‌دار'));
      expect(steps, isNot(matches(RegExp(r'\d'))));
      expect(
        plan.fields
            .firstWhere((field) => field['code'] == 'receiverReturn')
            ['executionGuide'],
        isA<Map>(),
      );
      expect(plan.plannerRequirements.join(' '), contains('حداقل ضخامت مجاز'));
    });
  });
}
