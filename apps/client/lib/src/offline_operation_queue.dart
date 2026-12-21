import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum OfflineQueueStatus { pending, syncing, conflict, failed, expired }

class OfflineQueueOperation {
  const OfflineQueueOperation({
    required this.idempotencyKey,
    required this.sessionScope,
    required this.method,
    required this.path,
    required this.body,
    required this.category,
    required this.resourceId,
    required this.createdAtUtc,
    this.status = OfflineQueueStatus.pending,
    this.attemptCount = 0,
    this.lastError,
  });

  final String idempotencyKey;
  final String sessionScope;
  final String method;
  final String path;
  final Map<String, dynamic> body;
  final String category;
  final String? resourceId;
  final DateTime createdAtUtc;
  final OfflineQueueStatus status;
  final int attemptCount;
  final String? lastError;

  OfflineQueueOperation copyWith({
    OfflineQueueStatus? status,
    int? attemptCount,
    String? lastError,
    bool clearLastError = false,
  }) =>
      OfflineQueueOperation(
        idempotencyKey: idempotencyKey,
        sessionScope: sessionScope,
        method: method,
        path: path,
        body: body,
        category: category,
        resourceId: resourceId,
        createdAtUtc: createdAtUtc,
        status: status ?? this.status,
        attemptCount: attemptCount ?? this.attemptCount,
        lastError: clearLastError ? null : (lastError ?? this.lastError),
      );

  Map<String, dynamic> toJson() => {
        'idempotencyKey': idempotencyKey,
        'sessionScope': sessionScope,
        'method': method,
        'path': path,
        'body': body,
        'category': category,
        'resourceId': resourceId,
        'createdAtUtc': createdAtUtc.toUtc().toIso8601String(),
        'status': status.name,
        'attemptCount': attemptCount,
        'lastError': lastError,
      };

  factory OfflineQueueOperation.fromJson(Map<String, dynamic> json) {
    final statusName = json['status']?.toString() ?? 'pending';
    OfflineQueueStatus? parsedStatus;
    for (final candidate in OfflineQueueStatus.values) {
      if (candidate.name == statusName) {
        parsedStatus = candidate;
        break;
      }
    }
    final status = parsedStatus == OfflineQueueStatus.syncing
        ? OfflineQueueStatus.pending
        : (parsedStatus ?? OfflineQueueStatus.pending);
    final createdAtUtc = DateTime.tryParse(
      json['createdAtUtc']?.toString() ?? '',
    );
    final rawBody = json['body'];
    if (createdAtUtc == null || rawBody is! Map) {
      throw const FormatException('ساختار عملیات آفلاین معتبر نیست.');
    }

    return OfflineQueueOperation(
      idempotencyKey: json['idempotencyKey'].toString(),
      sessionScope: json['sessionScope'].toString(),
      method: json['method'].toString(),
      path: json['path'].toString(),
      body: Map<String, dynamic>.from(rawBody),
      category: json['category']?.toString() ?? 'other',
      resourceId: json['resourceId']?.toString(),
      createdAtUtc: createdAtUtc.toUtc(),
      status: status,
      attemptCount: (json['attemptCount'] as num?)?.toInt() ?? 0,
      lastError: json['lastError']?.toString(),
    );
  }
}

abstract interface class OfflineQueueStorage {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class SecureOfflineQueueStorage implements OfflineQueueStorage {
  SecureOfflineQueueStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const storageKey = 'ifcmms.offline.outbox.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: storageKey);

  @override
  Future<void> write(String value) =>
      _storage.write(key: storageKey, value: value);

  @override
  Future<void> delete() => _storage.delete(key: storageKey);
}

/// Small, encrypted outbox for technician workflow mutations.
/// Operation bodies are bounded; credentials are never stored in the outbox.
class OfflineOperationQueue {
  OfflineOperationQueue({OfflineQueueStorage? storage})
      : _storage = storage ?? SecureOfflineQueueStorage();

  static const int maximumOperations = 100;
  static const int maximumEncodedBytes = 1024 * 1024;
  final OfflineQueueStorage _storage;

  Future<List<OfflineQueueOperation>> loadAll() async {
    final encoded = await _storage.read();
    if (encoded == null || encoded.isEmpty) return <OfflineQueueOperation>[];

    final decoded = jsonDecode(encoded);
    if (decoded is! List) {
      throw const FormatException('ذخیره صف آفلاین معتبر نیست.');
    }

    final operations = decoded
        .map((item) => OfflineQueueOperation.fromJson(
              Map<String, dynamic>.from(item as Map),
            ))
        .toList();

    // A process may have stopped while an item was marked as syncing.
    // The server idempotency key makes retrying that item safe.
    if (operations.any((item) => item.status == OfflineQueueStatus.pending) &&
        decoded.any((item) =>
            item is Map && item['status']?.toString() == 'syncing')) {
      await _writeAll(operations);
    }
    return operations;
  }

  Future<void> enqueue(OfflineQueueOperation operation) async {
    final operations = await loadAll();
    final existingIndex = operations.indexWhere(
      (item) => item.idempotencyKey == operation.idempotencyKey,
    );
    if (existingIndex >= 0) {
      final existing = operations[existingIndex];
      if (existing.sessionScope == operation.sessionScope &&
          existing.method == operation.method &&
          existing.path == operation.path &&
          jsonEncode(existing.body) == jsonEncode(operation.body)) {
        return;
      }
      throw StateError('کلید عملیات آفلاین قبلاً با درخواست دیگری استفاده شده است.');
    }

    if (operations.length >= maximumOperations) {
      throw StateError('صف آفلاین پر شده است؛ ابتدا عملیات قبلی را همگام‌سازی کنید.');
    }

    if (operation.category == 'work-order-transition' &&
        operation.resourceId != null &&
        operations.any((item) =>
            item.sessionScope == operation.sessionScope &&
            item.resourceId == operation.resourceId &&
            item.category == 'work-order-transition' &&
            item.status != OfflineQueueStatus.expired)) {
      throw StateError(
        'برای این دستورکار یک تغییر وضعیت در صف آفلاین وجود دارد؛ قبل از اقدام بعدی همگام‌سازی کنید.',
      );
    }

    operations.add(operation);
    await _writeAll(operations);
  }

  Future<void> update(OfflineQueueOperation updated) async {
    final operations = await loadAll();
    final index = operations.indexWhere(
      (item) => item.idempotencyKey == updated.idempotencyKey,
    );
    if (index < 0) return;
    operations[index] = updated;
    await _writeAll(operations);
  }

  Future<void> remove(String idempotencyKey) async {
    final operations = await loadAll();
    operations.removeWhere((item) => item.idempotencyKey == idempotencyKey);
    await _writeAll(operations);
  }

  Future<List<OfflineQueueOperation>> forSession(String sessionScope) async {
    final operations = await loadAll();
    return operations
        .where((item) => item.sessionScope == sessionScope)
        .toList()
      ..sort((left, right) =>
          left.createdAtUtc.compareTo(right.createdAtUtc));
  }

  Future<int> pendingCount(String sessionScope) async {
    final operations = await forSession(sessionScope);
    return operations
        .where((item) =>
            item.status == OfflineQueueStatus.pending ||
            item.status == OfflineQueueStatus.syncing)
        .length;
  }

  Future<int> conflictCount(String sessionScope) async {
    final operations = await forSession(sessionScope);
    return operations
        .where((item) =>
            item.status == OfflineQueueStatus.conflict ||
            item.status == OfflineQueueStatus.failed ||
            item.status == OfflineQueueStatus.expired)
        .length;
  }

  Future<void> _writeAll(List<OfflineQueueOperation> operations) async {
    if (operations.isEmpty) {
      await _storage.delete();
      return;
    }
    if (operations.length > maximumOperations) {
      throw StateError('تعداد عملیات صف آفلاین از حد مجاز بیشتر است.');
    }
    final encoded = jsonEncode(operations.map((item) => item.toJson()).toList());
    if (utf8.encode(encoded).length > maximumEncodedBytes) {
      throw StateError('حجم صف آفلاین از ۱ مگابایت بیشتر شده است.');
    }
    await _storage.write(encoded);
  }
}
