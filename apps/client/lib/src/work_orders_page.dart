import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'asset_workbench_page.dart';
import 'forms_documents_page.dart';
import 'session_required_panel.dart';

class WorkOrdersPage extends StatefulWidget {
  const WorkOrdersPage({super.key, this.typeFilter});

  final String? typeFilter;

  @override
  State<WorkOrdersPage> createState() => _WorkOrdersPageState();
}

class _WorkOrdersPageState extends State<WorkOrdersPage> {
  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _sites = [];
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _templates = [];
  List<Map<String, dynamic>> _assetTypes = [];
  List<Map<String, dynamic>> _assignees = [];
  String _statusFilter = 'active';
  String? _assetFilterId;
  bool _assignedToMe = false;
  bool _overdueOnly = false;
  bool _filtersExpanded = false;
  bool _loading = false;
  int _offlinePendingCount = 0;
  int _offlineBlockedCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreSession());
  }

  Future<void> _restoreSession() async {
    await DemoApiSession.restoreSession();
    if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
    setState(() {
      _api = DemoApiSession.client;
    });
    await _load();
  }

  Future<void> _load() async {
    DemoApiSession.beginReadCycle();
    final api = _api;
    if (api == null) return;
    if (mounted) setState(() => _loading = true);
    try {
      // Queue synchronization can involve several network operations. Start it
      // now, but do not make the user wait for it before loading the workspace.
      final syncFuture = api.syncPendingOfflineOperations().catchError(
        (_) => const OfflineSyncSummary(),
      );
      final assigneesFuture = api.listWorkOrderAssignees().catchError(
        (error) {
          if (error is ApiException && error.statusCode == 403) {
            return <Map<String, dynamic>>[];
          }
          throw error;
        },
      );
      final results = await Future.wait([
        api.listWorkOrders(
          assetId: _assetFilterId,
          assignedToMe: _assignedToMe,
          includeClosed: _statusFilter == 'closed' || _statusFilter == 'all',
        ),
        api.listSites(),
        api.listAssetRegistry(),
        api.listFormTemplates(includeInactive: true),
        api.listAssetFamilies(),
        assigneesFuture,
      ]);

      var assetTypes = <Map<String, dynamic>>[];
      try {
        final families = results[4];
        final typeLists = await Future.wait(
          families.map((family) => api.listAssetTypes(family['id'].toString())),
        );
        for (var index = 0; index < typeLists.length; index++) {
          assetTypes.addAll(typeLists[index].map(
            (assetType) => {...assetType, 'familyCode': families[index]['code']},
          ));
        }
      } catch (_) {
        // Equipment-scoped forms remain protected by server validation when type lookup fails.
      }
      if (!mounted) return;
      setState(() {
        _orders = results[0];
        _sites = results[1];
        _assets = results[2];
        _templates = results[3];
        _assetTypes = assetTypes;
        _assignees = results[5];
      });

      // The background sync updates the banner after the initial workspace is ready.
      unawaited(_refreshOfflineStatus(syncFuture, api));
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshOfflineStatus(
    Future<OfflineSyncSummary> syncFuture,
    PreventiveMaintenanceApiClient api,
  ) async {
    try {
      final summary = await syncFuture;
      if (!mounted) return;
      setState(() {
        _offlinePendingCount = summary.pendingCount;
        _offlineBlockedCount = summary.blockedCount;
      });

      // A successful queued transition may have changed order status on the
      // server, so refresh just the visible order list after sync completes.
      if (summary.syncedCount > 0) {
        final refreshedOrders = await api.listWorkOrders(
          assetId: _assetFilterId,
          assignedToMe: _assignedToMe,
          includeClosed: _statusFilter == 'closed' || _statusFilter == 'all',
        );
        if (!mounted) return;
        setState(() => _orders = refreshedOrders);
      }
    } catch (_) {
      // Initial data is already available; the next sync attempt can retry.
    }
  }

  String? _assetTypeCodeForAsset(String? assetId) {
    if (assetId == null) return null;
    Map<String, dynamic>? asset;
    for (final item in _assets) {
      if (item['id'].toString() == assetId) {
        asset = item;
        break;
      }
    }
    if (asset == null) return null;
    for (final type in _assetTypes) {
      if (type['id'].toString() == asset['assetTypeId']?.toString()) {
        return type['code']?.toString().trim().toUpperCase();
      }
    }
    return null;
  }

  List<Map<String, dynamic>> _templatesForAsset(String? assetId) {
    final typeCode = _assetTypeCodeForAsset(assetId);
    return _templates.where((template) {
      if (template['isActive'] == false) return false;
      final schema = template['schema'] as Map? ?? const {};
      final codes = (schema['applicableAssetTypeCodes'] as List? ?? const [])
          .map((value) => value.toString().trim().toUpperCase())
          .where((value) => value.isNotEmpty)
          .toSet();
      if (codes.isEmpty) return true;
      return typeCode != null && codes.contains(typeCode);
    }).toList(growable: false);
  }

  Map<String, dynamic>? _recommendedTemplateForAsset(String? assetId) {
    final candidates = _templatesForAsset(assetId);
    final typeCode = _assetTypeCodeForAsset(assetId);
    if (typeCode != null) {
      for (final template in candidates) {
        final schema = template['schema'] as Map? ?? const {};
        final codes = (schema['applicableAssetTypeCodes'] as List? ?? const [])
            .map((value) => value.toString().trim().toUpperCase());
        if (codes.contains(typeCode)) return template;
      }
    }
    for (final template in candidates) {
      final schema = template['schema'] as Map? ?? const {};
      final codes = schema['applicableAssetTypeCodes'] as List? ?? const [];
      if (codes.isEmpty) return template;
    }
    return candidates.isEmpty ? null : candidates.first;
  }

  Future<void> _createOrder() async {
    final api = _api;
    if (api == null) return;
    if (_sites.isEmpty) {
      _message('برای ثبت دستورکار، ابتدا یک سایت تعریف کنید.');
      return;
    }

    final title = TextEditingController();
    final description = TextEditingController();
    var siteId = _sites.first['id'].toString();
    String? assetId;
    var type = widget.typeFilter ?? 'corrective';
    var priority = 'medium';
    String? formTemplateId = _recommendedTemplateForAsset(null)?['id']?.toString();

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('ثبت درخواست / دستورکار'),
          content: SizedBox(
            width: (MediaQuery.sizeOf(dialogContext).width - 80)
                .clamp(240.0, 520.0)
                .toDouble(),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'عنوان کار *'),
                  ),
                  TextField(
                    controller: description,
                    minLines: 2,
                    maxLines: 4,
                    decoration:
                        const InputDecoration(labelText: 'شرح درخواست'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: siteId,
                    decoration: const InputDecoration(labelText: 'سایت'),
                    items: _sites
                        .map((item) => DropdownMenuItem<String>(
                              value: item['id'].toString(),
                              child: Text(item['name'].toString()),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() {
                        siteId = value;
                        assetId = null;
                        formTemplateId =
                            _recommendedTemplateForAsset(null)?['id']?.toString();
                      });
                    },
                  ),
                  DropdownButtonFormField<String?>(
                    initialValue: assetId,
                    decoration:
                        const InputDecoration(labelText: 'تجهیز (اختیاری)'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('بدون انتخاب تجهیز'),
                      ),
                      ..._assets
                          .where((item) => item['siteId'].toString() == siteId)
                          .map((item) => DropdownMenuItem<String?>(
                                value: item['id'].toString(),
                                child: Text(
                                  (item['code'] ?? '').toString() +
                                      ' - ' +
                                      (item['name'] ?? '').toString(),
                                ),
                              )),
                    ],
                    onChanged: (value) => setDialogState(() {
                      assetId = value;
                      formTemplateId =
                          _recommendedTemplateForAsset(value)?['id']?.toString();
                    }),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(labelText: 'نوع کار'),
                    items: const [
                      DropdownMenuItem(
                          value: 'corrective', child: Text('تعمیر اصلاحی')),
                      DropdownMenuItem(
                          value: 'preventive', child: Text('پیشگیرانه')),
                      DropdownMenuItem(
                          value: 'inspection', child: Text('بازرسی')),
                      DropdownMenuItem(
                          value: 'emergency', child: Text('اضطراری')),
                      DropdownMenuItem(
                          value: 'overhaul', child: Text('تعمیرات اساسی / اورهال')),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() {
                        type = value;
                        if (type == 'inspection' && formTemplateId == null) {
                          formTemplateId =
                              _recommendedTemplateForAsset(assetId)?['id']?.toString();
                        }
                      });
                    },
                  ),
                  if (_templatesForAsset(assetId).isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B3437),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF30494E)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.fact_check_rounded,
                                  size: 18, color: Color(0xFF16777A)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'چک‌لیست اجرایی متناسب با تجهیز',
                                  style: TextStyle(
                                    color: Color(0xFF17434D),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String?>(
                            initialValue: formTemplateId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'قالب فرم / بازرسی',
                              helperText:
                                  'قالب‌های مخصوص نوع تجهیز و قالب عمومی قابل انتخاب‌اند.',
                            ),
                            items: [
                              if (type != 'inspection')
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('بدون فرم متصل'),
                                ),
                              ..._templatesForAsset(assetId).map(
                                (template) => DropdownMenuItem<String?>(
                                  value: template['id'].toString(),
                                  child: Text(
                                    (template['title'] ?? '').toString() +
                                        ' • ' +
                                        (template['code'] ?? '').toString(),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (value) => setDialogState(
                              () => formTemplateId = value,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (type == 'inspection') ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF422B2B),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF725143)),
                      ),
                      child: const Text(
                        'برای نوع تجهیز انتخاب‌شده چک‌لیست سازگار وجود ندارد. ابتدا از بخش «فرم‌ها و مدارک» قالب همان تجهیز را منتشر کنید.',
                        style: TextStyle(
                          color: Color(0xFF965A34),
                          fontSize: 10,
                          height: 1.65,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: priority,
                    decoration: const InputDecoration(labelText: 'اولویت'),
                    items: const [
                      DropdownMenuItem(value: 'low', child: Text('کم')),
                      DropdownMenuItem(value: 'medium', child: Text('متوسط')),
                      DropdownMenuItem(value: 'high', child: Text('زیاد')),
                      DropdownMenuItem(value: 'critical', child: Text('بحرانی')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => priority = value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () {
                if (title.text.trim().isEmpty) return;
                final compatibleTemplateSelected = _templatesForAsset(assetId)
                    .any((template) => template['id'].toString() == formTemplateId);
                if (type == 'inspection' &&
                    (formTemplateId == null || !compatibleTemplateSelected)) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('برای دستورکار بازرسی، چک‌لیست سازگار با تجهیز را انتخاب کنید.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(dialogContext, {
                  'workOrderNumber':
                      'WO-' + DateTime.now().microsecondsSinceEpoch.toString(),
                  'siteId': siteId,
                  'assetId': assetId,
                  'formTemplateId': formTemplateId,
                  'title': title.text.trim(),
                  'description': description.text.trim().isEmpty
                      ? null
                      : description.text.trim(),
                  'workOrderType': type,
                  'priority': priority,
                  'scheduledStartAtUtc': null,
                  'dueAtUtc': null,
                });
              },
              child: const Text('ثبت درخواست'),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    description.dispose();
    if (body == null || !mounted) return;

    setState(() => _loading = true);
    try {
      await api.createWorkOrder(body);
      await _load();
      _message('دستورکار با فرم اجرایی متصل ثبت شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _assign(Map<String, dynamic> order) async {
    final api = _api;
    if (api == null) return;
    if (_assignees.isEmpty) {
      _message('هیچ عضو فعال با نقش اجرایی برای ارجاع پیدا نشد. ابتدا در بخش «دسترسی کاربران» عضو و نقش او را تعریف کنید.');
      return;
    }
    var selectedUserId = order['assignedToUserId']?.toString();
    if (!_assignees.any((item) => item['userId'].toString() == selectedUserId)) {
      selectedUserId = _assignees.first['userId'].toString();
    }
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('ارجاع دستورکار به نیروی اجرایی'),
          content: SizedBox(
            width: (MediaQuery.sizeOf(dialogContext).width - 80)
                .clamp(240.0, 460.0)
                .toDouble(),
            child: DropdownButtonFormField<String>(
              initialValue: selectedUserId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'کاربر / تکنسین'),
              items: _assignees.map((member) {
                final id = member['userId'].toString();
                final roles = (member['roleCodes'] as List? ?? const []).map((x) => _roleLabel(x.toString())).join('، ');
                return DropdownMenuItem(
                  value: id,
                  child: Text(
                    ((member['displayName'] ?? '').toString().trim().isEmpty
                            ? _userLabel(id)
                            : member['displayName'].toString()) +
                        (member['email'] == null || member['email'].toString().isEmpty
                            ? ''
                            : ' • ' + member['email'].toString()) +
                        ' — ' + roles,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (value) => setDialogState(() => selectedUserId = value),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
            FilledButton.icon(
              onPressed: selectedUserId == null ? null : () => Navigator.pop(dialogContext, selectedUserId),
              icon: const Icon(Icons.send_rounded),
              label: const Text('ارجاع به کاربر'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await _runAction(
      () => api.assignWorkOrder(
        order['id'].toString(),
        assignedToUserId: result,
        expectedVersion: (order['version'] as num).toInt(),
      ),
      'دستورکار به نیروی انتخاب‌شده ارسال شد؛ پس از ورود او در فهرست «کارهای ارجاعی به من» دیده می‌شود و می‌تواند برگه و چک‌لیست را چاپ کند.',
    );
  }

  String _userLabel(String id) {
    for (final member in _assignees) {
      if (member['userId'].toString() != id) continue;
      final name = (member['displayName'] ?? '').toString().trim();
      if (name.isNotEmpty) return name;
    }
    return id.length > 12
        ? 'کاربر ' + id.substring(0, 8) + '…' + id.substring(id.length - 4)
        : id;
  }

  String _roleLabel(String role) {
    switch (role) {
      case 'TenantAdmin': return 'مدیر سازمان';
      case 'AssetManager': return 'مدیر دارایی';
      case 'AssetViewer': return 'مشاهده‌گر';
      case 'MaintenancePlanner': return 'برنامه‌ریز نگهداری';
      case 'Technician': return 'تکنسین';
      default: return role;
    }
  }

  Future<void> _start(Map<String, dynamic> order) async {
    final api = _api;
    if (api == null) return;
    await _runAction(
      () => api.startWorkOrder(
        order['id'].toString(),
        expectedVersion: (order['version'] as num).toInt(),
      ),
      'اجرای دستورکار آغاز شد.',
    );
  }

  Future<void> _hold(Map<String, dynamic> order) async {
    final reason = TextEditingController();
    var validationMessage = '';
    final comment = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('توقف موقت دستورکار'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('علت توقف را ثبت کنید تا در سوابق دستورکار باقی بماند.'),
              const SizedBox(height: 10),
              TextField(
                controller: reason,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'علت توقف *',
                  border: OutlineInputBorder(),
                ),
              ),
              if (validationMessage.isNotEmpty)
                Text(
                  validationMessage,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () {
                final value = reason.text.trim();
                if (value.length < 3) {
                  setDialogState(() => validationMessage = 'علت توقف را کامل وارد کنید.');
                  return;
                }
                Navigator.pop(dialogContext, value);
              },
              child: const Text('ثبت توقف'),
            ),
          ],
        ),
      ),
    );
    reason.dispose();
    if (comment == null || !mounted) return;
    final api = _api;
    if (api == null) return;
    await _runAction(
      () => api.holdWorkOrder(
        order['id'].toString(),
        expectedVersion: (order['version'] as num).toInt(),
        reason: comment,
      ),
      'دستورکار متوقف شد و علت در سوابق ثبت شد.',
    );
  }

  Future<void> _resume(Map<String, dynamic> order) async {
    final api = _api;
    if (api == null) return;
    await _runAction(
      () => api.resumeWorkOrder(
        order['id'].toString(),
        expectedVersion: (order['version'] as num).toInt(),
        comment: 'رفع توقف و ادامه اجرای دستورکار از برنامه',
      ),
      'اجرای دستورکار از سر گرفته شد.',
    );
  }

  Future<void> _showHistory(Map<String, dynamic> order) async {
    final api = _api;
    if (api == null) return;
    try {
      final history = await api.listWorkOrderHistory(order['id'].toString());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('سوابق دستورکار ' + (order['workOrderNumber'] ?? '').toString()),
          content: SizedBox(
            width: (MediaQuery.sizeOf(dialogContext).width - 80)
                .clamp(240.0, 520.0)
                .toDouble(),
            height: (MediaQuery.sizeOf(dialogContext).height * .58)
                .clamp(240.0, 420.0)
                .toDouble(),
            child: history.isEmpty
                ? const Center(child: Text('سابقه‌ای برای این دستورکار ثبت نشده است.'))
                : ListView.separated(
                    itemCount: history.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = history[index];
                      final fromStatus = item['fromStatus'];
                      final changedAt = DateTime.tryParse(
                        (item['changedAtUtc'] ?? '').toString(),
                      )?.toLocal();
                      final timeLabel = changedAt == null
                          ? 'زمان نامشخص'
                          : changedAt.year.toString() +
                              '/' +
                              changedAt.month.toString().padLeft(2, '0') +
                              '/' +
                              changedAt.day.toString().padLeft(2, '0') +
                              '  ' +
                              changedAt.hour.toString().padLeft(2, '0') +
                              ':' +
                              changedAt.minute.toString().padLeft(2, '0');
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          child: Icon(Icons.swap_horiz_rounded, size: 18),
                        ),
                        title: Text(
                          (fromStatus == null
                                  ? 'ایجاد دستورکار'
                                  : _statusLabel(fromStatus)) +
                              '  ←  ' +
                              _statusLabel(item['toStatus']),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          ((item['comment'] ?? '').toString().trim().isEmpty
                                  ? 'بدون توضیح'
                                  : item['comment'].toString()) +
                              '\n' +
                              timeLabel,
                        ),
                        isThreeLine: true,
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('بستن'),
            ),
          ],
        ),
      );
    } catch (error) {
      _message(_errorText(error));
    }
  }

  Future<void> _complete(Map<String, dynamic> order) async {
    final api = _api;
    if (api == null) return;
    final performed = TextEditingController();
    final duration = TextEditingController(text: '60');
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ثبت نتیجه انجام کار'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: performed,
              minLines: 3,
              maxLines: 5,
              decoration:
                  const InputDecoration(labelText: 'شرح اقدامات انجام‌شده *'),
            ),
            TextField(
              controller: duration,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'مدت واقعی (دقیقه)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
              final minutes = int.tryParse(duration.text.trim());
              if (performed.text.trim().isEmpty ||
                  minutes == null ||
                  minutes < 0) {
                return;
              }
              Navigator.pop(dialogContext, {
                'workPerformed': performed.text.trim(),
                'minutes': minutes,
              });
            },
            child: const Text('ثبت تکمیل'),
          ),
        ],
      ),
    );
    performed.dispose();
    duration.dispose();
    if (result == null || !mounted) return;
    await _runAction(
      () => api.completeWorkOrder(
        order['id'].toString(),
        expectedVersion: (order['version'] as num).toInt(),
        workPerformed: result['workPerformed'] as String,
        actualDurationMinutes: result['minutes'] as int,
      ),
      'دستورکار تکمیل شد و سابقه آن ثبت شد.',
    );
  }

  Map<String, dynamic>? _templateFor(Map<String, dynamic> order) {
    final id = order['formTemplateId']?.toString();
    if (id == null) return null;
    for (final template in _templates) {
      if (template['id'].toString() == id) return template;
    }
    return null;
  }

  Map<String, dynamic>? _assetFor(Map<String, dynamic> order) {
    final id = order['assetId']?.toString();
    if (id == null) return null;
    for (final asset in _assets) {
      if (asset['id'].toString() == id) return asset;
    }
    return null;
  }

  String _assetLabel(Map<String, dynamic> order) {
    final asset = _assetFor(order);
    if (asset == null) return 'تجهیز مرتبط ثبت نشده';
    return (asset['code'] ?? '').toString() + ' — ' + (asset['name'] ?? '').toString();
  }

  Future<void> _printOrder(Map<String, dynamic> order) async {
    final asset = _assetFor(order);
    if (asset == null) {
      _message('برای چاپ برگه کار، شناسنامه تجهیز این دستورکار در دسترس نیست.');
      return;
    }
    Map<String, dynamic>? site;
    for (final item in _sites) {
      if (item['id'].toString() == order['siteId'].toString()) {
        site = item;
        break;
      }
    }
    final assignedUserId = order['assignedToUserId']?.toString();
    final printAsset = <String, dynamic>{
      ...asset,
      'siteName': site?['name'],
      'siteCode': site?['code'],
    };
    final printOrder = <String, dynamic>{
      ...order,
      'assignedToDisplayName': assignedUserId == null || assignedUserId.isEmpty
          ? 'تخصیص‌نیافته'
          : _userLabel(assignedUserId),
    };
    await showWorkOrderPrintPreview(
      context,
      asset: printAsset,
      order: printOrder,
      template: _templateFor(order),
    );
  }

  Future<void> _fillLinkedForm(Map<String, dynamic> order) async {
    final api = _api;
    final template = _templateFor(order);
    if (api == null || template == null) {
      _message('برای این دستورکار فرم اجرایی فعال متصل نشده است.');
      return;
    }
    final submission = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormSubmissionDialog(
        template: template,
        sites: _sites,
        assets: _assets,
        assetTypes: _assetTypes,
        workOrders: _orders,
        initialSiteId: order['siteId']?.toString(),
        initialAssetId: order['assetId']?.toString(),
        initialWorkOrderId: order['id']?.toString(),
        lockContext: true,
      ),
    );
    if (submission == null || !mounted) return;
    await _runAction(
      () => api.createFormSubmission(submission),
      'گزارش بازرسی به همان دستورکار و تجهیز متصل و در سوابق ثبت شد.',
    );
  }

  Future<void> _printReturnedForm(Map<String, dynamic> order) async {
    final api = _api;
    final asset = _assetFor(order);
    if (api == null || asset == null) return;
    try {
      final submissions = await api.listFormSubmissions(workOrderId: order['id'].toString());
      if (submissions.isEmpty) {
        _message('هنوز فرم تکمیل‌شده‌ای برای این دستورکار ثبت نشده است.');
        return;
      }
      await showWorkOrderPrintPreview(
        context,
        asset: asset,
        order: order,
        template: _templateFor(order),
        submission: submissions.first,
      );
    } catch (error) {
      _message(_errorText(error));
    }
  }

  Future<void> _toggleAssignedToMe(bool value) async {
    setState(() {
      _assignedToMe = value;
      _loading = true;
    });
    await _load();
  }

  Future<void> _runAction(
    Future<Map<String, dynamic>> Function() action,
    String successMessage,
  ) async {
    setState(() => _loading = true);
    try {
      final result = await action();
      await _load();
      if (result['queuedOffline'] == true) {
        _message(_offlineBlockedCount > 0
            ? 'عملیات روی دستگاه ذخیره شد؛ یک تعارض نیازمند بررسی وجود دارد.'
            : _offlinePendingCount > 0
                ? 'عملیات روی دستگاه ذخیره شد؛ هنوز به سرور ارسال نشده است.'
                : 'عملیات ذخیره محلی و سپس همگام‌سازی شد.');
      } else {
        _message(successMessage);
      }
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isOverdue(Map<String, dynamic> order) {
    final status = order['status']?.toString();
    if (status == 'completed' || status == 'cancelled') return false;
    final dueAt = DateTime.tryParse((order['dueAtUtc'] ?? '').toString());
    return dueAt != null && dueAt.toUtc().isBefore(DateTime.now().toUtc());
  }

  int _prioritySortRank(Object? priority) {
    switch (priority?.toString()) {
      case 'critical':
        return 0;
      case 'high':
        return 1;
      case 'medium':
        return 2;
      default:
        return 3;
    }
  }

  String _overdueLabel(Map<String, dynamic> order) {
    final dueAt = DateTime.tryParse(order['dueAtUtc'].toString());
    if (dueAt == null) return 'عقب‌افتاده';
    final days = DateTime.now().toUtc().difference(dueAt.toUtc()).inDays;
    return days <= 0 ? 'سررسید گذشته' : days == 1 ? '۱ روز تأخیر' : days.toString() + ' روز تأخیر';
  }

  String _statusLabel(Object? status) {
    switch (status?.toString()) {
      case 'open':
        return 'باز';
      case 'assigned':
        return 'ارجاع‌شده';
      case 'inProgress':
        return 'در حال انجام';
      case 'onHold':
        return 'متوقف';
      case 'completed':
        return 'تکمیل‌شده';
      case 'cancelled':
        return 'لغوشده';
      default:
        return status?.toString() ?? 'نامشخص';
    }
  }

  String _typeLabel(Object? type) {
    switch (type?.toString()) {
      case 'corrective':
        return 'تعمیر اصلاحی';
      case 'preventive':
        return 'پیشگیرانه';
      case 'inspection':
        return 'بازرسی';
      case 'emergency':
        return 'اضطراری';
      case 'overhaul':
        return 'اورهال';
      default:
        return type?.toString() ?? '-';
    }
  }

  String _priorityLabel(Object? priority) {
    switch (priority?.toString()) {
      case 'low':
        return 'کم';
      case 'medium':
        return 'متوسط';
      case 'high':
        return 'زیاد';
      case 'critical':
        return 'بحرانی';
      default:
        return priority?.toString() ?? '-';
    }
  }

  Color _workOrderStatusColor(String status) {
    switch (status) {
      case 'open':
        return const Color(0xFFD18B32);
      case 'assigned':
        return const Color(0xFF4779B9);
      case 'inProgress':
        return const Color(0xFF15918B);
      case 'onHold':
        return const Color(0xFFD18B32);
      case 'completed':
        return const Color(0xFF528A69);
      case 'cancelled':
        return const Color(0xFF87949A);
      default:
        return const Color(0xFF607D8B);
    }
  }

  Color _workOrderPriorityColor(Object? priority) {
    switch (priority?.toString()) {
      case 'critical':
        return const Color(0xFFB74640);
      case 'high':
        return const Color(0xFFD18B32);
      case 'medium':
        return const Color(0xFF4779B9);
      default:
        return const Color(0xFF528A69);
    }
  }

  IconData _workOrderTypeIcon(Object? type) {
    switch (type?.toString()) {
      case 'preventive':
        return Icons.calendar_month_rounded;
      case 'inspection':
        return Icons.fact_check_rounded;
      case 'emergency':
      case 'overhaul':
        return Icons.warning_amber_rounded;
      default:
        return Icons.build_circle_rounded;
    }
  }

  Widget _workOrderPill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: color.withValues(alpha: .16)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

  String _errorText(Object error) =>
      error is ApiException ? error.message : error.toString();

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final visibleOrders = _orders.where((item) {
      if (_overdueOnly && !_isOverdue(item)) return false;
      if (widget.typeFilter != null && item['workOrderType'].toString() != widget.typeFilter) return false;
      final status = item['status'].toString();
      switch (_statusFilter) {
        case 'active':
          return status == 'open' || status == 'assigned' || status == 'inProgress' || status == 'onHold';
        case 'closed':
          return status == 'completed' || status == 'cancelled';
        case 'all':
          return true;
        default:
          return status == _statusFilter;
      }
    }).toList()
      ..sort((a, b) {
        final overdueOrder = (_isOverdue(a) ? 0 : 1).compareTo(_isOverdue(b) ? 0 : 1);
        if (overdueOrder != 0) return overdueOrder;
        final priorityOrder = _prioritySortRank(a['priority']).compareTo(_prioritySortRank(b['priority']));
        if (priorityOrder != 0) return priorityOrder;
        final da = DateTime.tryParse((a['dueAtUtc'] ?? '').toString())?.toUtc() ?? DateTime.utc(9999);
        final db = DateTime.tryParse((b['dueAtUtc'] ?? '').toString())?.toUtc() ?? DateTime.utc(9999);
        return da.compareTo(db);
      });
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.typeFilter == 'overhaul'
              ? 'تعمیرات اساسی و اورهال'
              : widget.typeFilter == 'emergency'
                  ? 'تعمیرات اضطراری'
                  : 'درخواست‌ها و دستورکارها'),
          actions: [
            IconButton(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        floatingActionButton: _api == null
            ? null
            : FloatingActionButton.extended(
                onPressed: _loading ? null : _createOrder,
                icon: const Icon(Icons.add),
                label: const Text('ثبت درخواست'),
              ),
        body: SafeArea(
          child: Column(
            children: [
              if (_api == null) _connectionPanel(),
              if (_loading) const LinearProgressIndicator(),
              if (DemoApiSession.offlineReadOnlyMode) _offlineCacheBanner(),
              if (_offlinePendingCount > 0 || _offlineBlockedCount > 0)
                _offlineOutboxBanner(),
              if (_api != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
                  child: _workOrdersHero(visibleCount: visibleOrders.length),
                ),
              if (_api != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  visibleOrders.length.toString() + ' دستورکار',
                                  style: const TextStyle(
                                    color: Color(0xFF214653),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _sites.length.toString() + ' سایت سازمان',
                                  style: const TextStyle(
                                    color: Color(0xFF82949B),
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => setState(
                              () => _filtersExpanded = !_filtersExpanded,
                            ),
                            icon: Icon(
                              _filtersExpanded
                                  ? Icons.filter_list_off_rounded
                                  : Icons.filter_list_rounded,
                              size: 17,
                            ),
                            label: Text(_filtersExpanded ? 'بستن فیلترها' : 'فیلترهای بیشتر'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 6,
                        children: [
                          _statusChip('active', 'کارهای جاری'),
                          FilterChip(
                            selected: _assignedToMe,
                            avatar: const Icon(Icons.person_pin_circle_outlined, size: 16),
                            label: const Text('ارجاع‌شده به من'),
                            onSelected: _loading ? null : _toggleAssignedToMe,
                            visualDensity: VisualDensity.compact,
                          ),
                          FilterChip(
                            selected: _overdueOnly,
                            avatar: const Icon(Icons.warning_amber_rounded, size: 16),
                            label: const Text('عقب‌افتاده'),
                            onSelected: _loading
                                ? null
                                : (value) => setState(() => _overdueOnly = value),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      if (_filtersExpanded) ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          initialValue: _assetFilterId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'محدودکردن بر اساس تجهیز',
                            prefixIcon: Icon(Icons.precision_manufacturing_outlined),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('همه تجهیزات'),
                            ),
                            ..._assets.map((asset) => DropdownMenuItem<String?>(
                                  value: asset['id'].toString(),
                                  child: Text(
                                    asset['code'].toString() + ' — ' + asset['name'].toString(),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                )),
                          ],
                          onChanged: _loading
                              ? null
                              : (value) {
                                  setState(() => _assetFilterId = value);
                                  _load();
                                },
                        ),
                        const SizedBox(height: 9),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _statusChip('open', 'صادرشده'),
                            _statusChip('assigned', 'ارجاع‌شده'),
                            _statusChip('inProgress', 'در حال اجرا'),
                            _statusChip('onHold', 'متوقف'),
                            _statusChip('closed', 'بسته‌شده'),
                            _statusChip('all', 'همه سوابق'),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              Expanded(
                child: _api == null
                    ? const Center(
                        child: SizedBox.shrink(),
                      )
                    : visibleOrders.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                _assetFilterId != null
                                    ? 'برای تجهیز انتخاب‌شده در این وضعیت دستورکاری وجود ندارد. فیلتر تجهیز یا وضعیت را تغییر بده.'
                                    : _assignedToMe
                                        ? 'فعلاً دستورکاری به حساب شما ارجاع نشده است.'
                                        : 'در این فیلتر دستورکاری وجود ندارد. برای دیدن سوابق، «بسته‌شده» یا «همه» را انتخاب کن.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(height: 1.7, color: Color(0xFF71858E)),
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                              itemCount: visibleOrders.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final order = visibleOrders[index];
                                final status = order['status'].toString();
                                final statusColor = _workOrderStatusColor(status);
                                final priorityColor = _workOrderPriorityColor(order['priority']);
                                return Card(
                                  color: const Color(0xFF172A34),
                                  elevation: 1,
                                  shadowColor: const Color(0x140D3142),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    side: const BorderSide(color: Color(0xFF344A55)),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: IntrinsicHeight(
                                    child: Row(
                                      children: [
                                        Container(width: 5, color: statusColor),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.all(14),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Container(
                                                      width: 42,
                                                      height: 42,
                                                      decoration: BoxDecoration(
                                                        color: statusColor.withValues(alpha: .11),
                                                        borderRadius: BorderRadius.circular(13),
                                                      ),
                                                      child: Icon(
                                                        _workOrderTypeIcon(order['workOrderType']),
                                                        color: statusColor,
                                                        size: 22,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 11),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                          Text(
                                                            order['title'].toString(),
                                                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                                                  fontWeight: FontWeight.w800,
                                                                  color: const Color(0xFF1E414F),
                                                                ),
                                                          ),
                                                          const SizedBox(height: 3),
                                                          Text(
                                                            (order['workOrderNumber'] ?? '').toString() +
                                                                '  •  ' +
                                                                _typeLabel(order['workOrderType']),
                                                            style: const TextStyle(
                                                              fontSize: 10,
                                                              color: Color(0xFF80949D),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    _workOrderPill(_statusLabel(status), statusColor),
                                                  ],
                                                ),
                                                const SizedBox(height: 13),
                                                Wrap(
                                                  spacing: 7,
                                                  runSpacing: 7,
                                                  children: [
                                                    _workOrderPill(
                                                      'اولویت ' + _priorityLabel(order['priority']),
                                                      priorityColor,
                                                    ),
                                                    _workOrderPill(
                                                      _assetLabel(order),
                                                      const Color(0xFF607D8B),
                                                    ),
                                                    if (order['assignedToUserId'] != null)
                                                      _workOrderPill(
                                                        'مسئول: ' + _userLabel(order['assignedToUserId'].toString()),
                                                        const Color(0xFF557E70),
                                                      ),
                                                    if (order['dueAtUtc'] != null)
                                                      _workOrderPill(
                                                        'موعد: ' + order['dueAtUtc'].toString().substring(0, 10),
                                                        const Color(0xFF71858E),
                                                      ),
                                                    if (_isOverdue(order))
                                                      _workOrderPill(
                                                        _overdueLabel(order),
                                                        const Color(0xFFB64F49),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 12),
                                                _orderActions(order, status),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _workOrdersHero({required int visibleCount}) {
    final running = _orders.where((item) =>
        item['status'] == 'inProgress' || item['status'] == 'onHold').length;
    final assigned = _orders.where((item) => item['status'] == 'assigned').length;
    final overdue = _orders.where(_isOverdue).length;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF172A34),
        border: Border.all(color: const Color(0xFF344A55)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF20333D),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.assignment_outlined,
                  color: Color(0xFF58C4BE),
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'کنترل اجرای دستورکار',
                      style: TextStyle(
                        color: Color(0xFFE7EFF3),
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'صدور، ارجاع، اجرا، چاپ برگه و ثبت نتیجه',
                      style: TextStyle(
                        color: Color(0xFF73858D),
                        fontSize: 10,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D303A),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF314651)),
                ),
                child: Column(
                  children: [
                    Text(
                      visibleCount.toString(),
                      style: const TextStyle(
                        color: Color(0xFFE7EFF3),
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'نمایش',
                      style: TextStyle(color: Color(0xFF73858D), fontSize: 9),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: _workOrderHeroMetric(
                  'در حال اجرا',
                  running,
                  const Color(0xFF287A5A),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _workOrderHeroMetric(
                  'ارجاع‌شده',
                  assigned,
                  const Color(0xFFB97822),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _workOrderHeroMetric(
                  'عقب‌افتاده',
                  overdue,
                  const Color(0xFFB95048),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _workOrderHeroMetric(String label, int value, Color accent) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2B35),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF344A55)),
        ),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 28,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFA8BBC3),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              value.toString(),
              style: TextStyle(
                color: accent,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      );

  Widget _statusChip(String value, String label) => ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 10)),
        selected: _statusFilter == value,
        onSelected: (selected) {
          if (!selected) return;
          setState(() {
            _statusFilter = value;
            _loading = true;
          });
          _load();
        },
        visualDensity: VisualDensity.compact,
      );

  Widget _orderActions(Map<String, dynamic> order, String status) {
    final hasTemplate = _templateFor(order) != null;
    final Widget primaryAction = switch (status) {
      'open' when _assignees.isNotEmpty => OutlinedButton.icon(
          onPressed: _loading ? null : () => _assign(order),
          icon: const Icon(Icons.person_add_alt_1, size: 17),
          label: const Text('ارجاع به مجری'),
        ),
      'open' => OutlinedButton.icon(
          onPressed: _loading ? null : () => _printOrder(order),
          icon: const Icon(Icons.print_outlined, size: 17),
          label: const Text('چاپ برگه کار'),
        ),
      'assigned' => FilledButton.tonalIcon(
          onPressed: _loading ? null : () => _start(order),
          icon: const Icon(Icons.play_arrow_rounded, size: 17),
          label: const Text('شروع اجرا'),
        ),
      'inProgress' => FilledButton.tonalIcon(
          onPressed: _loading ? null : () => _complete(order),
          icon: const Icon(Icons.task_alt_rounded, size: 17),
          label: const Text('ثبت نتیجه و اتمام'),
        ),
      'onHold' => FilledButton.tonalIcon(
          onPressed: _loading ? null : () => _resume(order),
          icon: const Icon(Icons.play_arrow_rounded, size: 17),
          label: const Text('ادامه اجرا'),
        ),
      _ => TextButton.icon(
          onPressed: _loading ? null : () => _showHistory(order),
          icon: const Icon(Icons.history_rounded, size: 17),
          label: const Text('مشاهده سوابق'),
        ),
    };

    final menuItems = <PopupMenuEntry<String>>[
      const PopupMenuItem(
        value: 'print',
        child: ListTile(
          dense: true,
          leading: Icon(Icons.print_outlined),
          title: Text('چاپ برگه کار و چک‌لیست'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
      if ((status == 'open' || status == 'assigned') && _assignees.isNotEmpty)
        PopupMenuItem(
          value: 'assign',
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.person_add_alt_1),
            title: Text(status == 'assigned' ? 'تغییر مسئول' : 'ارجاع به نیروی اجرایی'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      if ((status == 'assigned' || status == 'inProgress') && hasTemplate)
        const PopupMenuItem(
          value: 'fill',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.fact_check_outlined),
            title: Text('ثبت فرم برگشتی'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      if ((status == 'assigned' || status == 'inProgress' || status == 'completed') && hasTemplate)
        const PopupMenuItem(
          value: 'report',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.receipt_long_outlined),
            title: Text('چاپ گزارش اجرا'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      if (status == 'inProgress')
        const PopupMenuItem(
          value: 'hold',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.pause_circle_outline_rounded),
            title: Text('توقف موقت'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      const PopupMenuItem(
        value: 'history',
        child: ListTile(
          dense: true,
          leading: Icon(Icons.history_rounded),
          title: Text('سوابق دستورکار'),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    ];

    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        primaryAction,
        PopupMenuButton<String>(
          tooltip: 'سایر عملیات دستورکار',
          enabled: !_loading,
          icon: const Icon(Icons.more_vert_rounded),
          itemBuilder: (_) => menuItems,
          onSelected: (value) {
            switch (value) {
              case 'print':
                _printOrder(order);
                break;
              case 'assign':
                _assign(order);
                break;
              case 'fill':
                _fillLinkedForm(order);
                break;
              case 'report':
                _printReturnedForm(order);
                break;
              case 'hold':
                _hold(order);
                break;
              case 'history':
                _showHistory(order);
                break;
            }
          },
        ),
      ],
    );
  }

  Widget _offlineOutboxBanner() {
    final parts = <String>[];
    if (_offlinePendingCount > 0) {
      parts.add('عملیات در انتظار ارسال: $_offlinePendingCount');
    }
    if (_offlineBlockedCount > 0) {
      parts.add('عملیات متعارض/ناموفق: $_offlineBlockedCount');
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Card(
        color: const Color(0xFF3B321F),
        margin: EdgeInsets.zero,
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.sync_problem, color: Color(0xFF9B6417)),
          title: Text(
            parts.join(' • '),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          ),
          subtitle: const Text(
            'تا زمان همگام‌سازی، وضعیت نهایی عملیات روی سرور تأیید نشده است.',
            style: TextStyle(fontSize: 11),
          ),
          trailing: IconButton(
            tooltip: 'تلاش دوباره برای همگام‌سازی',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.sync),
          ),
        ),
      ),
    );
  }

  Widget _offlineCacheBanner() => const Card(
        color: Color(0xFF3B321F),
        child: ListTile(
          dense: true,
          leading: Icon(Icons.cloud_off_outlined, color: Color(0xFF795B00)),
          title: Text('حالت آفلاین — داده‌های آخرین همگام‌سازی نمایش داده می‌شوند.'),
          subtitle: Text('مشاهده مجاز است؛ ثبت و تغییر اطلاعات تا اتصال مجدد انجام نمی‌شود.'),
        ),
      );

  Widget _connectionPanel() => SessionRequiredPanel(
        loading: _loading,
        onRetry: _restoreSession,
      );

}
