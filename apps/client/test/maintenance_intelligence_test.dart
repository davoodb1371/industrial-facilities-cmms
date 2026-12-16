import 'package:flutter_test/flutter_test.dart';

import '../lib/src/maintenance_intelligence.dart';

void main() {
  group('MaintenanceIntelligence', () {
    test('ranks an emergency asset using transparent risk factors', () {
      final snapshot = MaintenanceInsightSnapshot.build(
        asOf: DateTime.utc(2026, 12, 15),
        assets: [
          {
            'id': 'asset-critical',
            'code': 'P-101',
            'name': 'پمپ اصلی',
            'status': 'inService',
            'criticality': 'critical',
            'manufacturer': 'ACME',
            'model': 'PX-1',
            'serialNumber': 'SN-101',
            'tagNumber': 'P-101',
          },
          {
            'id': 'asset-retired',
            'code': 'P-099',
            'name': 'پمپ خارج از سرویس',
            'status': 'retired',
            'criticality': 'critical',
          },
        ],
        orders: [
          {
            'id': 'wo-1',
            'workOrderNumber': 'WO-1001',
            'assetId': 'asset-critical',
            'workOrderType': 'emergency',
            'priority': 'critical',
            'status': 'open',
            'assignedToUserId': null,
            'dueAtUtc': '2026-12-10T00:00:00Z',
          },
          {
            'id': 'wo-2',
            'workOrderNumber': 'WO-1002',
            'assetId': 'asset-critical',
            'workOrderType': 'corrective',
            'priority': 'low',
            'status': 'completed',
            'assignedToUserId': null,
          },
        ],
        duePlans: [
          {
            'id': 'plan-1',
            'assetId': 'asset-critical',
            'title': 'بازرسی ماهانه',
            'nextDueOn': '2026-12-01',
          },
        ],
      );

      expect(snapshot.totalAssets, 1);
      expect(snapshot.totalOpenOrders, 1);
      expect(snapshot.unassignedOrders, hasLength(1));
      expect(snapshot.overduePlans, hasLength(1));
      expect(snapshot.risks, hasLength(1));
      expect(snapshot.risks.single.score, 86);
      expect(snapshot.risks.single.level, 'بحرانی');
      expect(snapshot.risks.single.factors.join(' '), contains('اضطراری'));
      expect(snapshot.answerLocally('کدام تجهیزات پرریسک‌اند؟'), contains('86'));
    });

    test('does not raise risk for a completed order', () {
      final snapshot = MaintenanceInsightSnapshot.build(
        asOf: DateTime.utc(2026, 12, 15),
        assets: [
          {
            'id': 'asset-1',
            'code': 'F-201',
            'name': 'فن',
            'status': 'inService',
            'criticality': 'low',
            'manufacturer': 'ACME',
            'model': 'F-1',
            'serialNumber': 'SN-1',
            'tagNumber': 'F-201',
          },
        ],
        orders: [
          {
            'id': 'wo-1',
            'workOrderNumber': 'WO-2001',
            'assetId': 'asset-1',
            'workOrderType': 'corrective',
            'priority': 'critical',
            'status': 'completed',
            'dueAtUtc': '2026-12-01T00:00:00Z',
          },
        ],
        duePlans: const [],
      );

      expect(snapshot.totalOpenOrders, 0);
      expect(snapshot.risks.single.score, 5);
      expect(snapshot.risks.single.level, 'پایین');
    });
    test('averages only completed corrective and emergency orders with duration', () {
      final snapshot = MaintenanceInsightSnapshot.build(
        assets: const [],
        duePlans: const [],
        orders: [
          {
            'status': 'completed',
            'workOrderType': 'corrective',
            'actualDurationMinutes': 180,
          },
          {
            'status': 'completed',
            'workOrderType': 'emergency',
            'actualDurationMinutes': 60,
          },
          {
            'status': 'completed',
            'workOrderType': 'corrective',
            'actualDurationMinutes': null,
          },
          {
            'status': 'completed',
            'workOrderType': 'preventive',
            'actualDurationMinutes': 500,
          },
          {
            'status': 'inProgress',
            'workOrderType': 'corrective',
            'actualDurationMinutes': 30,
          },
          {
            'status': 'cancelled',
            'workOrderType': 'emergency',
            'actualDurationMinutes': 90,
          },
        ],
      );

      expect(snapshot.completedBreakdownOrders, hasLength(3));
      expect(snapshot.completedBreakdownOrdersWithDuration, hasLength(2));
      expect(snapshot.completedBreakdownOrdersWithoutDuration, 1);
      expect(snapshot.averageRecordedRepairMinutes, 120);
    });

    test('does not invent a repair duration when no valid values exist', () {
      final snapshot = MaintenanceInsightSnapshot.build(
        assets: const [],
        duePlans: const [],
        orders: [
          {
            'status': 'completed',
            'workOrderType': 'corrective',
            'actualDurationMinutes': null,
          },
          {
            'status': 'completed',
            'workOrderType': 'emergency',
            'actualDurationMinutes': 0,
          },
        ],
      );

      expect(snapshot.averageRecordedRepairMinutes, isNull);
      expect(snapshot.completedBreakdownOrdersWithoutDuration, 2);
    });

    test('explains why MTBF and availability are not reportable yet', () {
      final snapshot = MaintenanceInsightSnapshot.build(
        assets: const [],
        orders: const [],
        duePlans: const [],
      );

      final answer = snapshot.answerLocally('MTBF و MTTR و Availability');

      expect(answer, contains('MTBF'));
      expect(answer, contains('Availability'));
      expect(answer, contains('ساعت کارکرد تجمعی'));
    });
  });
}
