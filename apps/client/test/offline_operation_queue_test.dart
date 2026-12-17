import 'package:flutter_test/flutter_test.dart';
import 'package:industrial_facilities_cmms/src/offline_operation_queue.dart';

void main() {
  group('OfflineOperationQueue', () {
    late _MemoryQueueStorage storage;
    late OfflineOperationQueue queue;

    setUp(() {
      storage = _MemoryQueueStorage();
      queue = OfflineOperationQueue(storage: storage);
    });

    test('persists and restores technician operations in creation order', () async {
      final first = _operation('key-1', DateTime.utc(2026, 12, 17, 8));
      final second = _operation('key-2', DateTime.utc(2026, 12, 17, 9), resourceId: '456');
      await queue.enqueue(first);
      await queue.enqueue(second);

      final restored = await queue.forSession('tenant-user-scope');

      expect(restored.map((item) => item.idempotencyKey), ['key-1', 'key-2']);
      expect(restored.first.body['expectedVersion'], 4);
    });

    test('same key with identical request is safe to enqueue twice', () async {
      final operation = _operation('key-1', DateTime.utc(2026, 12, 17));
      await queue.enqueue(operation);
      await queue.enqueue(operation);

      expect(await queue.pendingCount('tenant-user-scope'), 1);
    });

    test('same key with changed request is rejected', () async {
      await queue.enqueue(_operation('key-1', DateTime.utc(2026, 12, 17)));
      final original = _operation('key-1', DateTime.utc(2026, 12, 17));
      final changed = OfflineQueueOperation(
        idempotencyKey: original.idempotencyKey,
        sessionScope: original.sessionScope,
        method: original.method,
        path: original.path,
        body: {'expectedVersion': 5, 'comment': 'Changed request'},
        category: original.category,
        resourceId: original.resourceId,
        createdAtUtc: original.createdAtUtc,
      );

      // The persisted request data remains immutable under a reused key.
      await expectLater(
        queue.enqueue(changed),
        throwsA(isA<StateError>()),
      );
    });

    test('operations are isolated by signed-in tenant and user scope', () async {
      await queue.enqueue(_operation('key-a', DateTime.utc(2026, 12, 17)));
      final other = _operation('key-b', DateTime.utc(2026, 12, 17))
          .copyWith(lastError: 'scope is changed');
      await queue.enqueue(OfflineQueueOperation(
        idempotencyKey: other.idempotencyKey,
        sessionScope: 'another-tenant-user',
        method: other.method,
        path: other.path,
        body: other.body,
        category: other.category,
        resourceId: other.resourceId,
        createdAtUtc: other.createdAtUtc,
      ));

      expect(await queue.pendingCount('tenant-user-scope'), 1);
      expect(await queue.pendingCount('another-tenant-user'), 1);
    });

    test('recovers syncing operation as pending after process interruption', () async {
      final operation = _operation('key-1', DateTime.utc(2026, 12, 17))
          .copyWith(status: OfflineQueueStatus.syncing);
      await queue.enqueue(_operation('key-1', DateTime.utc(2026, 12, 17)));
      await queue.update(operation);

      final restored = await queue.forSession('tenant-user-scope');

      expect(restored.single.status, OfflineQueueStatus.pending);
    });
  });
}

OfflineQueueOperation _operation(
  String key,
  DateTime createdAt, {
  String resourceId = '123',
}) =>
    OfflineQueueOperation(
      idempotencyKey: key,
      sessionScope: 'tenant-user-scope',
      method: 'POST',
      path: '/api/v1/work-orders/$resourceId/start',
      body: {'expectedVersion': 4, 'comment': 'Started offline'},
      category: 'work-order-transition',
      resourceId: resourceId,
      createdAtUtc: createdAt,
    );

class _MemoryQueueStorage implements OfflineQueueStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String next) async => value = next;

  @override
  Future<void> delete() async => value = null;
}
