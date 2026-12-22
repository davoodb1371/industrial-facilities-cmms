import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'api_client.dart';
import 'equipment_structure_page.dart';

Future<void> showWorkOrderPrintPreview(
  BuildContext context, {
  required Map<String, dynamic> asset,
  required Map<String, dynamic> order,
  Map<String, dynamic>? template,
  Map<String, dynamic>? submission,
}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _WorkOrderPrintPreview(
        asset: asset,
        order: order,
        template: template,
        submission: submission,
      ),
    ),
  );
}

class AssetWorkbenchPage extends StatefulWidget {
  const AssetWorkbenchPage({super.key, required this.asset});

  final Map<String, dynamic> asset;

  @override
  State<AssetWorkbenchPage> createState() => _AssetWorkbenchPageState();
}

class _AssetWorkbenchPageState extends State<AssetWorkbenchPage> {
  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _templates = [];
  List<Map<String, dynamic>> _referenceTemplates = [];
  Set<String> _assetLinkedTemplateIds = {};
  List<Map<String, dynamic>> _submissions = [];
  bool _loading = false;
  String? _error;

  String get _assetId => widget.asset['id'].toString();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  Future<void> _initialize() async {
    await DemoApiSession.restoreSession();
    if (!mounted) return;
    if (DemoApiSession.bearerToken.isEmpty) {
      setState(() => _error = 'نشست ورود وجود ندارد. از صفحه اصلی ابتدا به سرویس متصل شوید.');
      return;
    }
    _api = DemoApiSession.client;
    await _load();
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      DemoApiSession.beginReadCycle();
      final results = await Future.wait([
        api.listPlans(),
        api.listWorkOrders(assetId: _assetId),
        api.listFormTemplates(),
        api.listFormSubmissions(assetId: _assetId),
        api.listAssetFormTemplates(_assetId),
      ]);
      if (!mounted) return;
      final assetPlans = results[0]
          .where((item) => item['assetId'].toString() == _assetId)
          .toList()
        ..sort((a, b) => a['nextDueOn'].toString().compareTo(b['nextDueOn'].toString()));
      final catalogTemplates = results[2];
      final linkedTemplates = results[4];
      final visibleIds = <String>{
        ...linkedTemplates.map((item) => item['id'].toString()),
        ...assetPlans.map((plan) => plan['formTemplateId']?.toString())
            .whereType<String>().where((value) => value.isNotEmpty),
      };
      final byId = <String, Map<String, dynamic>>{
        for (final item in catalogTemplates)
          if (visibleIds.contains(item['id'].toString())) item['id'].toString(): item,
        for (final item in linkedTemplates) item['id'].toString(): item,
      };
      setState(() {
        _plans = assetPlans;
        _orders = results[1];
        _referenceTemplates = catalogTemplates;
        _assetLinkedTemplateIds = linkedTemplates.map((item) => item['id'].toString()).toSet();
        _templates = byId.values.toList()
          ..sort((a, b) => a['title'].toString().compareTo(b['title'].toString()));
        _submissions = results[3];
      });
    } catch (error) {
      if (mounted) setState(() => _error = _errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic>? _templateById(Object? id) {
    if (id == null) return null;
    for (final template in _templates) {
      if (template['id'].toString() == id.toString()) return template;
    }
    return null;
  }

   String _frequencyLabel(Map<String, dynamic> plan) {
    final value = plan['frequency']?.toString().toLowerCase() ?? '';
    final interval = plan['intervalValue']?.toString() ?? '1';
    final unit = switch (value) {
      'days' => 'روز',
      'weeks' => 'هفته',
      'months' => 'ماه',
      'years' => 'سال',
      _ => value,
    };
    return 'هر ' + interval + ' ' + unit;
  }

  String _activityLabel(Map<String, dynamic> plan) {
    final template = _templateById(plan['formTemplateId']);
    final code = template?['code']?.toString().toUpperCase() ?? '';
    final category = template?['category']?.toString().toLowerCase() ?? '';
    final title = plan['title']?.toString() ?? '';
    if (code.contains('OVERHAUL') || category == 'overhaul' || title.contains('اورهال')) {
      return 'اورهال / تعمیر اساسی';
    }
    if (code.contains('CALIBRATION') || category == 'calibration' || title.contains('کالیبراسیون')) {
      return 'کالیبراسیون';
    }
    if (category == 'statutory-inspection') return 'بازرسی قانونی';
    if (category == 'inspection' || title.contains('بازرسی') || title.contains('بازدید')) {
      return 'بازرسی';
    }
    return 'نگهداری پیشگیرانه';
  }

  Color _activityColor(String label) {
    if (label.contains('اورهال')) return const Color(0xFFB95C52);
    if (label.contains('کالیبراسیون')) return const Color(0xFF7864A8);
    if (label.contains('بازرسی')) return const Color(0xFFD18B32);
    return const Color(0xFF4779B9);
  }

  String _dateLabel(Object? value) {
    if (value == null) return 'تعیین نشده';
    final raw = value.toString();
    final date = DateTime.tryParse(raw);
    if (date == null) return raw;
    return date.year.toString().padLeft(4, '0') + '/' +
        date.month.toString().padLeft(2, '0') + '/' +
        date.day.toString().padLeft(2, '0');
  }

  String _workOrderStatus(Object? value) {
    switch (value?.toString()) {
      case 'open':
        return 'صادر شده';
      case 'assigned':
        return 'ارجاع شده';
      case 'inProgress':
        return 'در حال اجرا';
      case 'onHold':
        return 'متوقف';
      case 'completed':
        return 'تکمیل و بسته شده';
      case 'cancelled':
        return 'لغو شده';
      default:
        return value?.toString() ?? 'نامشخص';
    }
  }

  String _workOrderType(Object? value) {
    switch (value?.toString()) {
      case 'preventive':
        return 'نگهداری پیشگیرانه';
      case 'inspection':
        return 'بازرسی';
      case 'overhaul':
        return 'اورهال';
      case 'emergency':
        return 'اضطراری';
      default:
        return 'تعمیر اصلاحی';
    }
  }

  String _priorityLabel(Object? value) {
    switch (value?.toString()) {
      case 'critical':
        return 'بحرانی';
      case 'high':
        return 'زیاد';
      case 'low':
        return 'کم';
      default:
        return 'متوسط';
    }
  }

  String _errorText(Object error) =>
      error is ApiException ? error.message : error.toString();

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  Future<String?> _pickTemplate({String? initialId}) async {
    if (_templates.isEmpty) return '';
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        String? selected = initialId;
        if (selected == null ||
            !_templates.any((item) => item['id'].toString() == selected)) {
          selected = _templates.first['id'].toString();
        }
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('انتخاب فرم اجرایی'),
              content: SizedBox(
                width: 480,
                child: DropdownButtonFormField<String?>(
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'قالب فرم'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون فرم متصل'),
                    ),
                    ..._templates.map((item) => DropdownMenuItem<String?>(
                          value: item['id'].toString(),
                          child: Text(
                            item['title'].toString() +
                                ' — ' +
                                item['code'].toString(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                  ],
                  onChanged: (value) => setDialogState(() => selected = value),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('انصراف'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, selected ?? ''),
                  child: const Text('ادامه'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _typeForPlan(Map<String, dynamic> plan, Object? templateId) {
    final label = _activityLabel(plan);
    if (label.contains('اورهال')) return 'overhaul';
    if (label.contains('بازرسی') || label.contains('کالیبراسیون')) return 'inspection';
    return 'preventive';
  }

  String _defaultPriority() {
    switch (widget.asset['criticality']?.toString()) {
      case 'critical':
        return 'critical';
      case 'high':
        return 'high';
      default:
        return 'medium';
    }
  }

  DateTime? _dueDate(Map<String, dynamic>? plan) {
    if (plan == null) return null;
    return DateTime.tryParse(plan['nextDueOn']?.toString() ?? '');
  }

  Future<void> _issuePlanWorkOrder(Map<String, dynamic> plan) async {
    final api = _api;
    if (api == null) return;
    var templateId = plan['formTemplateId']?.toString();
    if (templateId == null || templateId.isEmpty) {
      final picked = await _pickTemplate();
      if (!mounted || picked == null) return;
      templateId = picked.isEmpty ? null : picked;
    }
    final due = _dueDate(plan);
    final dueAt = due == null
        ? null
        : DateTime.utc(due.year, due.month, due.day, 23, 59).toIso8601String();
    setState(() => _loading = true);
    try {
      final order = await api.createWorkOrder({
        'workOrderNumber': 'WO-' + DateTime.now().microsecondsSinceEpoch.toString(),
        'siteId': widget.asset['siteId'],
        'assetId': _assetId,
        'preventiveMaintenancePlanId': plan['id'],
        'formTemplateId': templateId,
        'title': plan['title'],
        'description': plan['description'],
        'workOrderType': _typeForPlan(plan, templateId),
        'priority': _defaultPriority(),
        'scheduledStartAtUtc': dueAt,
        'dueAtUtc': dueAt,
      });
      await _load();
      if (!mounted) return;
      await _printOrder(order, _templateById(templateId));
      _message('دستورکار صادر شد و به برنامه نگهداری همین تجهیز متصل است.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createManualWorkOrder() async {
    final api = _api;
    if (api == null) return;
    final title = TextEditingController();
    final description = TextEditingController();
    final dueController = TextEditingController();
    var type = 'corrective';
    var priority = _defaultPriority();
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('صدور دستورکار خارج از برنامه'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    TextField(
                      controller: title,
                      decoration: const InputDecoration(labelText: 'عنوان کار *'),
                    ),
                    TextField(
                      controller: description,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'شرح کار و محدوده اجرا'),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      decoration: const InputDecoration(labelText: 'نوع کار'),
                      items: const [
                        DropdownMenuItem(value: 'corrective', child: Text('تعمیر اصلاحی')),
                        DropdownMenuItem(value: 'inspection', child: Text('بازرسی')),
                        DropdownMenuItem(value: 'preventive', child: Text('نگهداری پیشگیرانه')),
                        DropdownMenuItem(value: 'emergency', child: Text('اضطراری')),
                        DropdownMenuItem(value: 'overhaul', child: Text('اورهال / تعمیر اساسی')),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => type = value);
                      },
                    ),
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
                        if (value != null) setDialogState(() => priority = value);
                      },
                    ),
                    TextField(
                      controller: dueController,
                      keyboardType: TextInputType.datetime,
                      decoration: const InputDecoration(
                        labelText: 'سررسید (YYYY-MM-DD، اختیاری)',
                        hintText: '2027-01-30',
                      ),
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
                  final due = dueController.text.trim();
                  if (title.text.trim().isEmpty ||
                      (due.isNotEmpty && DateTime.tryParse(due) == null)) {
                    return;
                  }
                  Navigator.pop(dialogContext, {
                    'title': title.text.trim(),
                    'description': description.text.trim(),
                    'type': type,
                    'priority': priority,
                    'due': due,
                  });
                },
                child: const Text('ادامه'),
              ),
            ],
          ),
        ),
      ),
    );
    title.dispose();
    description.dispose();
    dueController.dispose();
    if (data == null || !mounted) return;
    final picked = await _pickTemplate();
    if (!mounted || picked == null) return;
    final rawDue = data['due'].toString();
    final due = rawDue.isEmpty ? null : DateTime.parse(rawDue);
    final dueAt = due == null
        ? null
        : DateTime.utc(due.year, due.month, due.day, 23, 59).toIso8601String();
    setState(() => _loading = true);
    try {
      final order = await api.createWorkOrder({
        'workOrderNumber': 'WO-' + DateTime.now().microsecondsSinceEpoch.toString(),
        'siteId': widget.asset['siteId'],
        'assetId': _assetId,
        'title': data['title'],
        'description': data['description'].toString().isEmpty ? null : data['description'],
        'workOrderType': data['type'],
        'priority': data['priority'],
        'scheduledStartAtUtc': dueAt,
        'dueAtUtc': dueAt,
        'formTemplateId': picked.isEmpty ? null : picked,
      });
      await _load();
      if (!mounted) return;
      await _printOrder(order, _templateById(picked.isEmpty ? null : picked));
      _message('دستورکار جدید برای این تجهیز صادر شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createPlan() async {
    final api = _api;
    if (api == null) return;
    final assetCode = widget.asset['code'].toString();
    final safeAssetCode = assetCode.length > 18 ? assetCode.substring(0, 18) : assetCode;
    final code = TextEditingController(
      text: 'PM-' + safeAssetCode + '-' +
          DateTime.now().millisecondsSinceEpoch.toString().substring(7),
    );
    final title = TextEditingController();
    final description = TextEditingController();
    final firstDue = TextEditingController(
      text: DateTime.now().add(const Duration(days: 30)).toIso8601String().substring(0, 10),
    );
    final interval = TextEditingController(text: '1');
    final lead = TextEditingController(text: '7');
    var frequency = 'months';
    var templateId = _templates.isEmpty ? null : _templates.first['id'].toString();
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تعریف برنامه نگهداری برای این تجهیز'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    TextField(
                      controller: code,
                      decoration: const InputDecoration(labelText: 'کد برنامه'),
                    ),
                    TextField(
                      controller: title,
                      decoration: const InputDecoration(labelText: 'عنوان فعالیت *'),
                    ),
                    TextField(
                      controller: description,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'مراحل کار، معیار پذیرش و ملاحظات ایمنی',
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: frequency,
                      decoration: const InputDecoration(labelText: 'واحد تناوب'),
                      items: const [
                        DropdownMenuItem(value: 'days', child: Text('روز')),
                        DropdownMenuItem(value: 'weeks', child: Text('هفته')),
                        DropdownMenuItem(value: 'months', child: Text('ماه')),
                        DropdownMenuItem(value: 'years', child: Text('سال')),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => frequency = value);
                      },
                    ),
                    TextField(
                      controller: interval,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'فاصله تکرار'),
                    ),
                    TextField(
                      controller: firstDue,
                      decoration: const InputDecoration(labelText: 'اولین سررسید (YYYY-MM-DD)'),
                    ),
                    TextField(
                      controller: lead,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'روزهای هشدار قبل از سررسید'),
                    ),
                    DropdownButtonFormField<String?>(
                      initialValue: templateId,
                      decoration: const InputDecoration(labelText: 'فرم اجرایی متصل'),
                      isExpanded: true,
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('بدون فرم'),
                        ),
                        ..._templates.map((item) => DropdownMenuItem<String?>(
                              value: item['id'].toString(),
                              child: Text(item['title'].toString(), overflow: TextOverflow.ellipsis),
                            )),
                      ],
                      onChanged: (value) => setDialogState(() => templateId = value),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'برنامه در ابتدا به‌صورت پیش‌نویس اجرایی ثبت می‌شود و دستورکار خودکار صادر نمی‌کند. پس از تأیید تناوب، روش سازنده و ایمنی سایت، آن را در برنامه‌ریزی فعال کنید.',
                      style: TextStyle(fontSize: 11, height: 1.6, color: Color(0xFF71858E)),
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
                  final count = int.tryParse(interval.text.trim());
                  final leadDays = int.tryParse(lead.text.trim());
                  final dueDate = DateTime.tryParse(firstDue.text.trim());
                  if (code.text.trim().isEmpty ||
                      title.text.trim().isEmpty ||
                      count == null || count < 1 ||
                      leadDays == null || leadDays < 0 ||
                      dueDate == null) {
                    return;
                  }
                  Navigator.pop(dialogContext, {
                    'code': code.text.trim().toUpperCase(),
                    'title': title.text.trim(),
                    'description': description.text.trim().isEmpty ? null : description.text.trim(),
                    'frequency': frequency,
                    'intervalValue': count,
                    'firstDueOn': dueDate.toIso8601String().substring(0, 10),
                    'leadTimeDays': leadDays,
                    'autoGenerateWorkOrder': false,
                    'formTemplateId': templateId,
                  });
                },
                child: const Text('ثبت برنامه'),
              ),
            ],
          ),
        ),
      ),
    );
    code.dispose();
    title.dispose();
    description.dispose();
    firstDue.dispose();
    interval.dispose();
    lead.dispose();
    if (data == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.createPlan({
        ...data,
        'assetId': _assetId,
      });
      await _load();
      _message('برنامه برای همین تجهیز ثبت شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showPlanItems(Map<String, dynamic> plan) async {
    final template = _templateById(plan['formTemplateId']);
    final schema = template?['schema'] as Map? ?? const {};
    final fields = (schema['fields'] as List? ?? const [])
        .map((field) => Map<String, dynamic>.from(field as Map))
        .toList();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('آیتم‌های اجرایی — ' + plan['title'].toString()),
          content: SizedBox(
            width: 560,
            height: 480,
            child: ListView(
              children: [
                Text(
                  plan['description']?.toString() ?? 'شرح فعالیت وارد نشده است.',
                  style: const TextStyle(height: 1.7),
                ),
                const Divider(height: 24),
                Text(
                  template == null
                      ? 'فرم اجرایی متصل نیست'
                      : template['title'].toString() + ' — v' + template['version'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (fields.isEmpty)
                  const Text('برای این برنامه آیتم فرم تعریف نشده است.'),
                for (var index = 0; index < fields.length; index++)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 14,
                      child: Text((index + 1).toString()),
                    ),
                    title: Text(fields[index]['label'].toString()),
                    subtitle: Text(
                      fields[index]['dataType'].toString() +
                          (fields[index]['required'] == true ? ' • الزامی' : ''),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('بستن'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _fillForm({
    required Map<String, dynamic> template,
    String? workOrderId,
  }) async {
    final api = _api;
    if (api == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _EquipmentFormDialog(template: template),
    );
    if (values == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.createFormSubmission({
        'templateId': template['id'],
        'siteId': widget.asset['siteId'],
        'assetId': _assetId,
        'workOrderId': workOrderId,
        'values': values,
      });
      await _load();
      _message('فرم ثبت شد و در سوابق همین تجهیز قابل بازیابی است.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fillWorkOrderForm(Map<String, dynamic> order) async {
    final templateId = order['formTemplateId']?.toString();
    if (templateId == null || templateId.isEmpty) {
      _message('برای این دستورکار فرم اجرایی متصل نشده است.');
      return;
    }
    final template = _templateById(templateId);
    if (template == null) {
      _message('قالب فرم متصل در فهرست فرم‌های فعال یافت نشد.');
      return;
    }
    await _fillForm(template: template, workOrderId: order['id'].toString());
  }

  Future<void> _assignAndStart(Map<String, dynamic> order) async {
    final api = _api;
    if (api == null) return;
    setState(() => _loading = true);
    try {
      var current = order;
      if (current['status'] == 'open') {
        current = await api.assignWorkOrder(
          current['id'].toString(),
          assignedToUserId: DemoApiSession.demoUserId,
          expectedVersion: (current['version'] as num).toInt(),
        );
      }
      if (current['status'] == 'assigned') {
        current = await api.startWorkOrder(
          current['id'].toString(),
          expectedVersion: (current['version'] as num).toInt(),
        );
      }
      await _load();
      _message('دستورکار در وضعیت اجرا قرار گرفت.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _completeWorkOrder(Map<String, dynamic> order) async {
    final api = _api;
    if (api == null) return;
    final performed = TextEditingController(text: order['workPerformed']?.toString() ?? '');
    final duration = TextEditingController(text: '60');
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('بررسی نتیجه و بستن دستورکار'),
          content: SizedBox(
            width: 500,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: performed,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'شرح کار انجام‌شده و نتیجه آزمون *',
                  ),
                ),
                TextField(
                  controller: duration,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'نفر/مدت اجرا (دقیقه)'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'بستن دستورکار فقط پس از ثبت فرم اجرایی متصل امکان‌پذیر است.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF71858E)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () {
                final minutes = int.tryParse(duration.text.trim());
                if (performed.text.trim().isEmpty || minutes == null || minutes < 0) return;
                Navigator.pop(dialogContext, {
                  'performed': performed.text.trim(),
                  'minutes': minutes,
                });
              },
              child: const Text('ثبت نتیجه و بستن'),
            ),
          ],
        ),
      ),
    );
    performed.dispose();
    duration.dispose();
    if (data == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.completeWorkOrder(
        order['id'].toString(),
        expectedVersion: (order['version'] as num).toInt(),
        workPerformed: data['performed'].toString(),
        actualDurationMinutes: data['minutes'] as int,
      );
      await _load();
      _message('دستورکار تکمیل شد و سوابق آن حفظ شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showWorkOrder(Map<String, dynamic> order) async {
    final template = _templateById(order['formTemplateId']);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(order['title'].toString()),
          content: SizedBox(
            width: 500,
            child: ListView(
              shrinkWrap: true,
              children: [
                _detailRow('شماره دستورکار', order['workOrderNumber']),
                _detailRow('نوع', _workOrderType(order['workOrderType'])),
                _detailRow('وضعیت', _workOrderStatus(order['status'])),
                _detailRow('اولویت', _priorityLabel(order['priority'])),
                _detailRow('سررسید', _dateLabel(order['dueAtUtc'])),
                _detailRow('فرم اجرایی', template?['title'] ?? 'متصل نیست'),
                _detailRow('شرح کار', order['description']),
                _detailRow('نتیجه ثبت‌شده', order['workPerformed']),
              ],
            ),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext);
                _printOrder(order, template);
              },
              icon: const Icon(Icons.print_outlined),
              label: const Text('چاپ مجدد برگه کار'),
            ),
            if (order['status'] == 'open' || order['status'] == 'assigned')
              FilledButton.icon(
                onPressed: _loading
                    ? null
                    : () {
                        Navigator.pop(dialogContext);
                        _assignAndStart(order);
                      },
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(order['status'] == 'open' ? 'ارجاع و شروع اجرا' : 'شروع اجرا'),
              ),
            if (template != null && order['status'] != 'completed' && order['status'] != 'cancelled')
              FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _fillWorkOrderForm(order);
                },
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('ثبت فرم تکنسین'),
              ),
            if (order['status'] == 'inProgress')
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _completeWorkOrder(order);
                },
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('بررسی و بستن کار'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('بستن پنجره'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSubmission(Map<String, dynamic> item) async {
    final values = item['values'] as Map? ?? const {};
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(item['templateTitle'].toString()),
          content: SizedBox(
            width: 500,
            height: 420,
            child: ListView(
              children: [
                _detailRow('کد فرم', item['templateCode']),
                _detailRow('نسخه فرم', item['templateVersion']),
                _detailRow('تاریخ ثبت', _dateLabel(item['submittedAtUtc'])),
                const Divider(),
                for (final entry in values.entries)
                  _detailRow(entry.key.toString(), entry.value),
              ],
            ),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext);
                final order = _orders.cast<Map<String, dynamic>?>().firstWhere(
                  (value) => value?['id'].toString() == item['workOrderId']?.toString(),
                  orElse: () => null,
                );
                _printOrder(
                  order ?? {
                    'workOrderNumber': 'FORM-' + item['id'].toString().substring(0, 8),
                    'title': item['templateTitle'],
                    'description': 'گزارش ثبت‌شده برای تجهیز',
                    'dueAtUtc': item['submittedAtUtc'],
                    'status': 'completed',
                  },
                  null,
                  submission: item,
                );
              },
              icon: const Icon(Icons.print_outlined),
              label: const Text('چاپ گزارش ثبت‌شده'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('بستن'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _printOrder(
    Map<String, dynamic> order,
    Map<String, dynamic>? template, {
    Map<String, dynamic>? submission,
  }) async {
    await showWorkOrderPrintPreview(
      context,
      asset: widget.asset,
      order: order,
      template: template,
      submission: submission,
    );
  }

  Widget _detailRow(String label, Object? value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 115,
              child: Text(label, style: const TextStyle(color: Color(0xFF71858E), fontSize: 11)),
            ),
            Expanded(
              child: SelectableText(
                value?.toString().isNotEmpty == true ? value.toString() : '—',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      );

  Widget _pill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800),
        ),
      );

  Widget _assetHeader() {
    final criticality = widget.asset['criticality']?.toString() ?? 'medium';
    final color = criticality == 'critical' || criticality == 'high'
        ? const Color(0xFFB95C52)
        : const Color(0xFF4779B9);
    return Card(
      margin: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFFE7F2F1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.precision_manufacturing_rounded, color: Color(0xFF0D7778), size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.asset['name'].toString(),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF173F4B)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'کد ' + widget.asset['code'].toString() +
                        '  •  تگ ' + (widget.asset['tagNumber'] ?? '—').toString(),
                    style: const TextStyle(fontSize: 10, color: Color(0xFF71858E)),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _pill('بحرانیّت: ' + criticality, color),
                      _pill('مدل: ' + (widget.asset['model'] ?? 'ثبت نشده').toString(), const Color(0xFF607D8B)),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'چاپ برچسب QR',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('شناسه QR تجهیز'),
                  content: SizedBox(
                    width: 240,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QrImageView(
                          data: 'IFCMMS:ASSET:' + _assetId,
                          version: QrVersions.auto,
                          size: 190,
                        ),
                        SelectableText('IFCMMS:ASSET:' + _assetId),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن')),
                  ],
                ),
              ),
              icon: const Icon(Icons.qr_code_2_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _processGuide() => const Card(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        color: const Color(0xFFF0F6F7),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('گردش‌کار همین تجهیز', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653))),
              const SizedBox(height: 9),
              const Row(
                children: [
                  _StepChip(number: '۱', label: 'انتخاب برنامه'),
                  Icon(Icons.chevron_left, size: 16, color: Color(0xFF78909C)),
                  _StepChip(number: '۲', label: 'صدور دستورکار'),
                  Icon(Icons.chevron_left, size: 16, color: Color(0xFF78909C)),
                  _StepChip(number: '۳', label: 'اجرای تکنسین'),
                  Icon(Icons.chevron_left, size: 16, color: Color(0xFF78909C)),
                  _StepChip(number: '۴', label: 'ثبت و بستن'),
                ],
              ),
              const SizedBox(height: 5),
              const Text(
                'برگه کار را چاپ کن؛ پس از برگشت تکنسین، فرم همان دستورکار را ثبت کن و سپس نتیجه را تأیید و ببند.',
                style: TextStyle(fontSize: 10, height: 1.5, color: Color(0xFF647D87)),
              ),
            ],
          ),
        ),
      );

  Future<void> _editPlan(Map<String, dynamic> plan) async {
    final api = _api;
    if (api == null) return;
    final code = TextEditingController(text: plan['code']?.toString() ?? '');
    final title = TextEditingController(text: plan['title']?.toString() ?? '');
    final description = TextEditingController(text: plan['description']?.toString() ?? '');
    final interval = TextEditingController(text: plan['intervalValue']?.toString() ?? '1');
    final due = TextEditingController(text: plan['nextDueOn']?.toString() ?? '');
    final lead = TextEditingController(text: plan['leadTimeDays']?.toString() ?? '0');
    var frequency = plan['frequency']?.toString() ?? 'months';
    var active = plan['isActive'] == true;
    var autoGenerate = plan['autoGenerateWorkOrder'] == true;
    String? templateId = plan['formTemplateId']?.toString();
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('ویرایش برنامه همین تجهیز'),
            content: SizedBox(width: 540, child: SingleChildScrollView(child: Column(children: [
              TextField(controller: code, decoration: const InputDecoration(labelText: 'کد برنامه *')),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان برنامه *')),
              TextField(controller: description, minLines: 2, maxLines: 4,
                  decoration: const InputDecoration(labelText: 'شرح و محدوده فعالیت')),
              DropdownButtonFormField<String>(
                initialValue: frequency,
                decoration: const InputDecoration(labelText: 'واحد تناوب'),
                items: const [
                  DropdownMenuItem(value: 'days', child: Text('روز')),
                  DropdownMenuItem(value: 'weeks', child: Text('هفته')),
                  DropdownMenuItem(value: 'months', child: Text('ماه')),
                  DropdownMenuItem(value: 'years', child: Text('سال')),
                ],
                onChanged: (v) { if (v != null) setDialogState(() => frequency = v); },
              ),
              TextField(controller: interval, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'فاصله تکرار *')),
              TextField(controller: due, decoration: const InputDecoration(labelText: 'سررسید بعدی (YYYY-MM-DD)')),
              TextField(controller: lead, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'هشدار چند روز قبل از سررسید')),
              DropdownButtonFormField<String?>(
                initialValue: templateId,
                decoration: const InputDecoration(labelText: 'قالب متصل به همین تجهیز'),
                isExpanded: true,
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('بدون قالب')),
                  ..._templates.map((item) => DropdownMenuItem<String?>(
                    value: item['id'].toString(),
                    child: Text(item['title'].toString(), overflow: TextOverflow.ellipsis),
                  )),
                ],
                onChanged: (v) => setDialogState(() => templateId = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero, value: active, title: const Text('برنامه فعال باشد'),
                onChanged: (v) => setDialogState(() => active = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero, value: autoGenerate,
                title: const Text('تولید خودکار دستورکار در موعد'),
                onChanged: (v) => setDialogState(() => autoGenerate = v),
              ),
              const Text('این ویرایش فقط روی برنامه همین تجهیز اعمال می‌شود.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF71858E))),
            ]))),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
              FilledButton(onPressed: () {
                final n = int.tryParse(interval.text.trim());
                final l = int.tryParse(lead.text.trim());
                if (code.text.trim().isEmpty || title.text.trim().isEmpty ||
                    n == null || n < 1 || n > 1200 || l == null || l < 0 || l > 3650 ||
                    DateTime.tryParse(due.text.trim()) == null) return;
                Navigator.pop(dialogContext, {
                  'code': code.text.trim(), 'title': title.text.trim(),
                  'description': description.text.trim().isEmpty ? null : description.text.trim(),
                  'frequency': frequency, 'intervalValue': n, 'nextDueOn': due.text.trim(),
                  'leadTimeDays': l, 'autoGenerateWorkOrder': autoGenerate,
                  'isActive': active, 'formTemplateId': templateId,
                  'expectedVersion': plan['version'],
                });
              }, child: const Text('ذخیره تغییرات')),
            ],
          ),
        ),
      ),
    );
    for (final item in [code, title, description, interval, due, lead]) { item.dispose(); }
    if (body == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.updatePlan(plan['id'].toString(), body);
      await _load();
      _message('برنامه همین تجهیز به‌روزرسانی شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _plansTab() => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'برنامه‌های این تجهیز (' + _plans.length.toString() + ')',
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653)),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _loading || DemoApiSession.offlineReadOnlyMode ? null : _createPlan,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('برنامه جدید'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _plans.isEmpty
                ? _emptyState(
                    Icons.calendar_month_outlined,
                    'برای این تجهیز برنامه‌ای وجود ندارد',
                    'از «برنامه جدید» تناوب بازرسی، سرویس، کالیبراسیون یا اورهال را ثبت کن.',
                    action: FilledButton.icon(
                      onPressed: _loading ? null : _createPlan,
                      icon: const Icon(Icons.add),
                      label: const Text('تعریف برنامه برای تجهیز'),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                      itemCount: _plans.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) => _planCard(_plans[index]),
                    ),
                  ),
          ),
        ],
      );

  Widget _planCard(Map<String, dynamic> plan) {
    final activity = _activityLabel(plan);
    final accent = _activityColor(activity);
    final due = _dateLabel(plan['nextDueOn']);
    final template = _templateById(plan['formTemplateId']);
    final active = plan['isActive'] == true;
    final dueDate = DateTime.tryParse(plan['nextDueOn']?.toString() ?? '');
    final isOverdue = dueDate != null && dueDate.isBefore(DateTime.now()) && active;
    return Card(
      color: Colors.white,
      elevation: .6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accent.withValues(alpha: .20)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    plan['title'].toString(),
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653), fontSize: 13),
                  ),
                ),
                _pill(activity, accent),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
                _pill(_frequencyLabel(plan), const Color(0xFF4779B9)),
                _pill('موعد بعدی: ' + due, isOverdue ? const Color(0xFFB95C52) : const Color(0xFF607D8B)),
                _pill(active ? 'فعال' : 'غیرفعال', active ? const Color(0xFF528A69) : const Color(0xFF899BA2)),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              template?['title']?.toString() ?? 'فرم متصل: ندارد',
              style: const TextStyle(fontSize: 11, color: Color(0xFF536F7B)),
            ),
            if ((plan['description']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                plan['description'].toString(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, height: 1.5, color: Color(0xFF71858E)),
              ),
            ],
            const Divider(height: 18),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                      ? null : () => _editPlan(plan),
                  icon: const Icon(Icons.tune_rounded, size: 17),
                  label: const Text('ویرایش برنامه'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _showPlanItems(plan),
                  icon: const Icon(Icons.checklist_rounded, size: 17),
                  label: const Text('دیدن آیتم‌های فرم'),
                ),
                FilledButton.icon(
                  onPressed: _loading || !active || DemoApiSession.offlineReadOnlyMode
                      ? null
                      : () => _issuePlanWorkOrder(plan),
                  icon: const Icon(Icons.assignment_add, size: 17),
                  label: const Text('صدور دستورکار و برگه کار'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _ordersTab() => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'دستورکارهای این تجهیز (' + _orders.length.toString() + ')',
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653)),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _loading || DemoApiSession.offlineReadOnlyMode ? null : _createManualWorkOrder,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('کار جدید'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _orders.isEmpty
                ? _emptyState(
                    Icons.assignment_outlined,
                    'هنوز دستورکاری برای این تجهیز صادر نشده',
                    'از یک برنامه نگهداری دستورکار بساز یا کار اصلاحی/اضطراری جدید ثبت کن.',
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                      itemCount: _orders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 7),
                      itemBuilder: (context, index) => _orderCard(_orders[index]),
                    ),
                  ),
          ),
        ],
      );

  Widget _orderCard(Map<String, dynamic> order) {
    final status = order['status']?.toString() ?? '';
    final color = status == 'completed'
        ? const Color(0xFF528A69)
        : status == 'inProgress'
            ? const Color(0xFF4779B9)
            : status == 'cancelled'
                ? const Color(0xFFB95C52)
                : const Color(0xFFD18B32);
    final template = _templateById(order['formTemplateId']);
    final plan = _plans.cast<Map<String, dynamic>?>().firstWhere(
      (value) => value?['id'].toString() == order['preventiveMaintenancePlanId']?.toString(),
      orElse: () => null,
    );
    return Card(
      color: Colors.white,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: .10),
          child: Icon(Icons.assignment_turned_in_outlined, color: color),
        ),
        title: Text(
          order['title'].toString(),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF214653)),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            order['workOrderNumber'].toString() +
                '  •  ' + _workOrderType(order['workOrderType']) +
                '\n' + _workOrderStatus(status) +
                '  •  سررسید: ' + _dateLabel(order['dueAtUtc']) +
                '\nفرم: ' + (template?['title']?.toString() ?? 'ندارد') +
                (plan == null ? '' : '\nبرنامه: ' + plan['code'].toString()),
            style: const TextStyle(fontSize: 10, height: 1.6, color: Color(0xFF71858E)),
          ),
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_left),
        onTap: () => _showWorkOrder(order),
      ),
    );
  }

  Future<void> _attachReferenceForm() async {
    final api = _api;
    if (api == null) return;
    final existing = _templates.map((item) => item['id'].toString()).toSet();
    final ownPrefix = 'A' + _assetId.replaceAll('-', '').substring(0, 10).toUpperCase() + '-';
    final copied = RegExp(r'^A[0-9A-F]{10}-');
    final candidates = _referenceTemplates.where((item) {
      final code = item['code']?.toString().toUpperCase() ?? '';
      if (existing.contains(item['id'].toString())) return false;
      if (copied.hasMatch(code) && !code.startsWith(ownPrefix)) return false;
      return true;
    }).toList();
    if (candidates.isEmpty) { _message('قالب مرجع جدیدی برای این تجهیز باقی نمانده است.'); return; }
    var selected = candidates.first['id'].toString();
    final picked = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('افزودن قالب برای همین تجهیز'),
            content: SizedBox(width: 480, child: DropdownButtonFormField<String>(
              initialValue: selected, isExpanded: true,
              decoration: const InputDecoration(labelText: 'قالب مرجع'),
              items: candidates.map((item) => DropdownMenuItem<String>(
                value: item['id'].toString(),
                child: Text('${item['title']} — ${item['category']}', overflow: TextOverflow.ellipsis),
              )).toList(),
              onChanged: (v) { if (v != null) setDialogState(() => selected = v); },
            )),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('افزودن به تجهیز')),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    try {
      await api.attachAssetFormTemplate(_assetId, picked);
      await _load();
      _message('قالب به‌صورت نسخه اختصاصی همین تجهیز اضافه شد.');
    } catch (error) { _message(_errorText(error)); }
  }

  Future<void> _editAssetFormTemplate(Map<String, dynamic> template) async {
    final api = _api;
    if (api == null || !_assetLinkedTemplateIds.contains(template['id'].toString())) return;
    final schema = Map<String, dynamic>.from(template['schema'] as Map? ?? const {});
    final fields = (schema['fields'] as List? ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map)).toList();
    final title = TextEditingController(text: template['title']?.toString() ?? '');
    final category = TextEditingController(text: template['category']?.toString() ?? '');
    final description = TextEditingController(text: template['description']?.toString() ?? '');
    final labels = fields.map((item) => TextEditingController(text: item['label']?.toString() ?? '')).toList();
    final units = fields.map((item) => TextEditingController(text: item['unit']?.toString() ?? '')).toList();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('ویرایش قالب اختصاصی تجهیز'),
          content: SizedBox(
            width: 580,
            height: MediaQuery.of(dialogContext).size.height * .65,
            child: ListView(children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'عنوان قالب *')),
              TextField(controller: category, decoration: const InputDecoration(labelText: 'دسته قالب *')),
              TextField(controller: description, minLines: 1, maxLines: 3,
                  decoration: const InputDecoration(labelText: 'شرح قالب')),
              const Divider(height: 24),
              const Text('آیتم‌های چک‌لیست', style: TextStyle(fontWeight: FontWeight.w900)),
              for (var index = 0; index < fields.length; index++)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(children: [
                      Text(fields[index]['code']?.toString() ?? '',
                          style: const TextStyle(fontSize: 10, color: Color(0xFF71858E))),
                      TextField(controller: labels[index],
                          decoration: InputDecoration(labelText: 'عنوان آیتم ${index + 1}')),
                      TextField(controller: units[index],
                          decoration: const InputDecoration(labelText: 'واحد اندازه‌گیری')),
                    ]),
                  ),
                ),
              const Text(
                'کد فنی و نوع دادهٔ فیلدهای موجود حفظ می‌شود. تغییرات فقط روی نسخهٔ همین تجهیز اعمال می‌شوند.',
                style: TextStyle(fontSize: 11, height: 1.5),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
            FilledButton(
              onPressed: () {
                final editedFields = <Map<String, dynamic>>[];
                for (var i = 0; i < fields.length; i++) {
                  final label = labels[i].text.trim();
                  if (label.isEmpty) return;
                  final field = Map<String, dynamic>.from(fields[i])..['label'] = label;
                  final unit = units[i].text.trim();
                  if (unit.isEmpty) {
                    if (field['responseStyle'] == 'measurement') return;
                    field.remove('unit');
                  } else {
                    field['unit'] = unit;
                  }
                  editedFields.add(field);
                }
                if (title.text.trim().isEmpty || category.text.trim().isEmpty || editedFields.isEmpty) return;
                final nextSchema = Map<String, dynamic>.from(schema)..['fields'] = editedFields;
                Navigator.pop(dialogContext, {
                  'title': title.text.trim(),
                  'category': category.text.trim(),
                  'description': description.text.trim().isEmpty ? null : description.text.trim(),
                  'schema': nextSchema,
                });
              },
              child: const Text('ذخیره نسخه جدید'),
            ),
          ],
        ),
      ),
    );

    title.dispose();
    category.dispose();
    description.dispose();
    for (final item in labels) { item.dispose(); }
    for (final item in units) { item.dispose(); }
    if (result == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.updateAssetFormTemplate(_assetId, template['id'].toString(), {
        ...result,
        'expectedVersion': template['version'],
      });
      await _load();
      _message('نسخه جدید قالب فقط برای همین تجهیز ذخیره شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _detachReferenceForm(Map<String, dynamic> template) async {
    final api = _api;
    if (api == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('قطع اتصال قالب از تجهیز'),
        content: Text('قالب «${template['title']}» فقط از این تجهیز جدا شود؟ سوابق قبلی پاک نمی‌شوند.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('قطع اتصال')),
        ],
      ),
    );
    if (ok != true) return;
    try { await api.detachAssetFormTemplate(_assetId, template['id'].toString()); await _load(); }
    catch (error) { _message(_errorText(error)); }
  }

  Widget _formsTab() => ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'قالب‌های متصل به این تجهیز (' + _templates.length.toString() + ')',
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653)),
                ),
              ),
              IconButton(
                tooltip: 'افزودن قالب مرجع به این تجهیز',
                onPressed: _loading || DemoApiSession.offlineReadOnlyMode ? null : _attachReferenceForm,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          const SizedBox(height: 7),
          if (_templates.isEmpty)
            const Card(child: ListTile(title: Text('قالب فعالی برای اجرا وجود ندارد.'))),
          for (final template in _templates)
            Card(
              color: Colors.white,
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.fact_check_outlined)),
                title: Text(template['title'].toString()),
                subtitle: Text(
                  template['code'].toString() +
                      '  •  v' + template['version'].toString() +
                      '  •  ' + template['category'].toString(),
                  style: const TextStyle(fontSize: 10),
                ),
                trailing: Wrap(
                  spacing: 0,
                  children: [
                    if (_assetLinkedTemplateIds.contains(template['id'].toString()))
                      IconButton(
                        tooltip: 'ویرایش آیتم‌های قالب',
                        onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                            ? null : () => _editAssetFormTemplate(template),
                        icon: const Icon(Icons.tune_rounded),
                      ),
                    IconButton(
                      tooltip: 'ثبت فرم برای همین تجهیز',
                      onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                          ? null : () => _fillForm(template: template),
                      icon: const Icon(Icons.edit_note_rounded),
                    ),
                    if (_assetLinkedTemplateIds.contains(template['id'].toString()))
                      IconButton(
                        tooltip: 'قطع اتصال قالب از این تجهیز',
                        onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                            ? null : () => _detachReferenceForm(template),
                        icon: const Icon(Icons.link_off_rounded),
                      ),
                  ],
                ),
              ),
            ),
          const Divider(height: 28),
          Text(
            'سوابق ثبت‌شده برای این تجهیز (' + _submissions.length.toString() + ')',
            style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653)),
          ),
          const SizedBox(height: 7),
          if (_submissions.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.history),
                title: Text('هنوز فرم بازرسی یا اجرا برای این تجهیز ثبت نشده است.'),
              ),
            ),
          for (final item in _submissions)
            Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(item['templateTitle'].toString()),
                subtitle: Text(
                  item['templateCode'].toString() +
                      '  •  v' + item['templateVersion'].toString() +
                      '\nثبت: ' + _dateLabel(item['submittedAtUtc']),
                  style: const TextStyle(fontSize: 10, height: 1.6),
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => _showSubmission(item),
              ),
            ),
        ],
      );

  Future<void> _retireAsset() async {
    final api = _api;
    if (api == null) return;
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('بازنشسته‌سازی تجهیز'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'تجهیز از چرخه عملیاتی و برنامه‌های نگهداری خارج می‌شود؛ سوابق قبلی پاک نمی‌شوند.',
                  style: TextStyle(height: 1.6),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'علت بازنشسته‌سازی *'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () {
                final value = reasonController.text.trim();
                if (value.isNotEmpty) Navigator.pop(dialogContext, value);
              },
              child: const Text('تأیید بازنشسته‌سازی'),
            ),
          ],
        ),
      ),
    );
    reasonController.dispose();
    if (reason == null || reason.trim().isEmpty || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.retireAsset(
        _assetId,
        expectedVersion: (widget.asset['version'] as num?)?.toInt() ?? 1,
        reason: reason.trim(),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _identityTab() {
    final specifications = widget.asset['specifications'] as Map? ?? const {};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _detailRow('کد تجهیز', widget.asset['code']),
        _detailRow('تگ تجهیز', widget.asset['tagNumber']),
        _detailRow('سازنده', widget.asset['manufacturer']),
        _detailRow('مدل', widget.asset['model']),
        _detailRow('شماره سریال', widget.asset['serialNumber']),
        _detailRow('وضعیت', widget.asset['status']),
        _detailRow('بحرانیّت', widget.asset['criticality']),
        _detailRow('شناسه تجهیز', _assetId),
        _detailRow('شرح', widget.asset['description']),
        const SizedBox(height: 12),
        if (widget.asset['status'] != 'retired')
          FilledButton.icon(
            onPressed: _loading || DemoApiSession.offlineReadOnlyMode ? null : _retireAsset,
            icon: const Icon(Icons.archive_outlined),
            label: const Text('بازنشسته‌سازی تجهیز'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB95C52)),
          ),
        const Divider(),
        const Text('مشخصات فنی ثبت‌شده', style: TextStyle(fontWeight: FontWeight.w900)),
        if (specifications.isEmpty) const Text('مشخصات فنی اختصاصی تکمیل نشده است.'),
        for (final item in specifications.entries)
          _detailRow(item.key.toString(), item.value),
        const SizedBox(height: 20),
        Center(
          child: QrImageView(
            data: 'IFCMMS:ASSET:' + _assetId,
            version: QrVersions.auto,
            size: 180,
            backgroundColor: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _emptyState(IconData icon, String title, String detail, {Widget? action}) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(30),
        children: [
          const SizedBox(height: 28),
          Icon(icon, size: 52, color: const Color(0xFF91A4AB)),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653))),
          const SizedBox(height: 8),
          Text(detail, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.7, color: Color(0xFF71858E))),
          if (action != null) ...[
            const SizedBox(height: 18),
            Center(child: action),
          ],
        ],
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            title: const Text('پرونده تجهیز و گردش‌کار'),
            actions: [
              IconButton(
                tooltip: 'درخت تجهیزات و BOM',
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(builder: (_) => EquipmentStructurePage(initialAssetId: _assetId)),
                ),
                icon: const Icon(Icons.account_tree_outlined),
              ),
              IconButton(
                tooltip: 'بازخوانی',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                ? null
                : _createManualWorkOrder,
            icon: const Icon(Icons.assignment_add),
            label: const Text('صدور دستورکار'),
          ),
          body: SafeArea(
            child: Column(
              children: [
                _assetHeader(),
                _processGuide(),
                if (_loading) const LinearProgressIndicator(),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_error!, style: const TextStyle(color: Color(0xFFB95C52))),
                  ),
                if (DemoApiSession.offlineReadOnlyMode)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    child: Text(
                      'حالت آفلاین: فقط مشاهده سوابق مجاز است؛ صدور و ثبت فرم نیازمند اتصال است.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF9A6A20)),
                    ),
                  ),
                Expanded(
                  child: DefaultTabController(
                    length: 4,
                    child: Column(
                      children: [
                        const TabBar(
                          isScrollable: true,
                          labelColor: Color(0xFF0D7778),
                          unselectedLabelColor: Color(0xFF71858E),
                          tabs: [
                            Tab(text: 'برنامه‌ها و چک‌لیست'),
                            Tab(text: 'دستورکارها'),
                            Tab(text: 'فرم‌ها و سوابق'),
                            Tab(text: 'شناسنامه'),
                          ],
                        ),
                        Expanded(
                          child: TabBarView(
                            children: [
                              _plansTab(),
                              _ordersTab(),
                              _formsTab(),
                              _identityTab(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _StepChip extends StatelessWidget {
  const _StepChip({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Row(
          children: [
            CircleAvatar(
              radius: 11,
              backgroundColor: const Color(0xFF0D7778),
              child: Text(number, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Color(0xFF47636E))),
            ),
          ],
        ),
      );
}

class _EquipmentFormDialog extends StatefulWidget {
  const _EquipmentFormDialog({required this.template});

  final Map<String, dynamic> template;

  @override
  State<_EquipmentFormDialog> createState() => _EquipmentFormDialogState();
}

class _EquipmentFormDialogState extends State<_EquipmentFormDialog> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String?> _enumValues = {};
  final Map<String, bool> _booleanValues = {};
  final Set<String> _touchedBoolean = {};

  List<Map<String, dynamic>> get _fields {
    final schema = widget.template['schema'] as Map? ?? const {};
    return (schema['fields'] as List? ?? const [])
        .map((field) => Map<String, dynamic>.from(field as Map))
        .toList();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final values = <String, dynamic>{};
    String? error;
    for (final field in _fields) {
      final code = field['code'].toString();
      final dataType = field['dataType'].toString();
      final required = field['required'] == true;
      if (dataType == 'boolean') {
        if (_touchedBoolean.contains(code) || required) {
          values[code] = _booleanValues[code] ?? false;
        }
        continue;
      }
      if (dataType == 'enum') {
        final selected = _enumValues[code];
        if (required && (selected == null || selected.isEmpty)) {
          error = 'فیلد الزامی «' + field['label'].toString() + '» را انتخاب کنید.';
          break;
        }
        if (selected != null && selected.isNotEmpty) values[code] = selected;
        continue;
      }
      final raw = _controllers.putIfAbsent(code, TextEditingController.new).text.trim();
      if (raw.isEmpty) {
        if (required) {
          error = 'فیلد الزامی «' + field['label'].toString() + '» تکمیل نشده است.';
          break;
        }
        continue;
      }
      if (dataType == 'integer') {
        final parsed = int.tryParse(raw);
        if (parsed == null) {
          error = 'فیلد «' + field['label'].toString() + '» باید عدد صحیح باشد.';
          break;
        }
        values[code] = parsed;
      } else if (dataType == 'decimal') {
        final parsed = double.tryParse(raw.replaceAll(',', '.'));
        if (parsed == null) {
          error = 'فیلد «' + field['label'].toString() + '» باید عددی باشد.';
          break;
        }
        values[code] = parsed;
      } else if (dataType == 'date') {
        final parsed = DateTime.tryParse(raw);
        if (parsed == null) {
          error = 'تاریخ فیلد «' + field['label'].toString() + '» باید به شکل YYYY-MM-DD باشد.';
          break;
        }
        values[code] = parsed.toIso8601String().substring(0, 10);
      } else {
        values[code] = raw;
      }
    }
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Navigator.of(context).pop(values);
  }

  Widget _field(Map<String, dynamic> field) {
    final code = field['code'].toString();
    final label = field['label'].toString() + (field['required'] == true ? ' *' : '');
    final type = field['dataType'].toString();
    if (type == 'boolean') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: _booleanValues[code] ?? false,
        onChanged: (value) => setState(() {
          _booleanValues[code] = value;
          _touchedBoolean.add(code);
        }),
      );
    }
    if (type == 'enum') {
      final options = (field['options'] as List? ?? const [])
          .map((value) => value.toString())
          .toList();
      final selected = _enumValues[code] ??
          (field['required'] == true && options.isNotEmpty ? options.first : null);
      return DropdownButtonFormField<String?>(
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          if (field['required'] != true)
            const DropdownMenuItem<String?>(value: null, child: Text('انتخاب نشده')),
          ...options.map((value) => DropdownMenuItem<String?>(value: value, child: Text(value))),
        ],
        onChanged: (value) => setState(() => _enumValues[code] = value),
      );
    }
    final controller = _controllers.putIfAbsent(code, TextEditingController.new);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: controller,
        keyboardType: type == 'integer'
            ? TextInputType.number
            : type == 'decimal'
                ? const TextInputType.numberWithOptions(decimal: true)
                : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          hintText: type == 'date' ? 'YYYY-MM-DD' : null,
          border: const OutlineInputBorder(),
        ),
        minLines: type == 'text' ? 2 : 1,
        maxLines: type == 'text' ? 4 : 1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('ثبت فرم اجرا — ' + widget.template['title'].toString()),
          content: SizedBox(
            width: 620,
            height: 560,
            child: ListView(
              children: [
                Text(
                  widget.template['code'].toString() + '  •  نسخه ' + widget.template['version'].toString(),
                  style: const TextStyle(color: Color(0xFF71858E), fontSize: 11),
                ),
                const Divider(height: 20),
                for (final field in _fields) _field(field),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('ثبت فرم'),
            ),
          ],
        ),
      );
}

class _WorkOrderPrintPreview extends StatefulWidget {
  const _WorkOrderPrintPreview({
    required this.asset,
    required this.order,
    this.template,
    this.submission,
  });

  final Map<String, dynamic> asset;
  final Map<String, dynamic> order;
  final Map<String, dynamic>? template;
  final Map<String, dynamic>? submission;

  @override
  State<_WorkOrderPrintPreview> createState() => _WorkOrderPrintPreviewState();
}

class _WorkOrderPrintPreviewState extends State<_WorkOrderPrintPreview> {
  static const double _pageWidth = 794;
  static const double _pageHeight = 1123;
  final PageController _controller = PageController();
  List<List<Map<String, dynamic>>> _pages = [];
  List<GlobalKey> _keys = [];
  bool _printing = false;

  Map<String, dynamic> get _schema {
    if (widget.submission != null) {
      return Map<String, dynamic>.from(widget.submission!['schemaSnapshot'] as Map? ?? const {});
    }
    return Map<String, dynamic>.from(widget.template?['schema'] as Map? ?? const {});
  }

  List<Map<String, dynamic>> get _fields =>
      (_schema['fields'] as List? ?? const [])
          .map((field) => Map<String, dynamic>.from(field as Map))
          .toList();

  @override
  void initState() {
    super.initState();
    _preparePages();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _preparePages() {
    final fields = _fields;
    _pages = [];
    var start = 0;
    while (start < fields.length) {
      // Printed inspection rows now include instructions and acceptance criteria.
      // Keep fewer rows per A4 page so the text remains readable and writable.
      final capacity = _pages.isEmpty ? 4 : 6;
      final end = (start + capacity).clamp(0, fields.length);
      _pages.add(fields.sublist(start, end));
      start = end;
    }
    if (_pages.isEmpty) _pages.add([]);
    _keys = List.generate(_pages.length, (_) => GlobalKey());
  }

  String _displayDate(Object? value) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value.toString());
    if (date == null) return value.toString();
    return date.year.toString() + '/' +
        date.month.toString().padLeft(2, '0') + '/' +
        date.day.toString().padLeft(2, '0');
  }

  String _lookup(Object? value) {
    if (value == null || value.toString().isEmpty) return '—';
    return value.toString();
  }

  String _fieldValue(Map<String, dynamic> field) {
    final values = widget.submission?['values'] as Map? ?? const {};
    final value = values[field['code'].toString()];
    if (value == null) return ' ';
    if (value is bool) return value ? 'بله' : 'خیر';
    return value.toString();
  }

  String _fieldSectionTitle(Map<String, dynamic> field) {
    final section = field['section']?.toString().trim() ?? '';
    if (section.isEmpty) return 'اطلاعات تکمیلی';
    for (final rawGroup in (_schema['groups'] as List? ?? const [])) {
      if (rawGroup is! Map) continue;
      if (rawGroup['code']?.toString() == section) {
        final title = rawGroup['title']?.toString().trim();
        if (title != null && title.isNotEmpty) return title;
      }
    }
    return section;
  }

  String _severityLabel(Object? severity) {
    switch (severity?.toString()) {
      case 'critical':
        return 'بحرانی';
      case 'major':
        return 'مهم';
      case 'minor':
        return 'جزئی';
      default:
        return '';
    }
  }

  Color _severityColor(Object? severity) {
    switch (severity?.toString()) {
      case 'critical':
        return const Color(0xFFB64D48);
      case 'major':
        return const Color(0xFFB87935);
      case 'minor':
        return const Color(0xFF557E8A);
      default:
        return const Color(0xFF647780);
    }
  }

  Widget _fieldRow(Map<String, dynamic> field, int index) {
    final instruction = field['instruction']?.toString().trim() ?? '';
    final criteria = field['acceptanceCriteria']?.toString().trim() ?? '';
    final severity = field['severity'];
    final severityLabel = _severityLabel(severity);
    final unit = field['unit']?.toString().trim() ?? '';
    final responseStyle = field['responseStyle']?.toString() ?? '';
    final dataType = field['dataType']?.toString() ?? '';
    final options = (field['options'] as List? ?? const [])
        .map((option) => option.toString())
        .toList();

    Widget response;
    if (widget.submission != null) {
      response = Text(
        'نتیجه ثبت‌شده: ' +
            _fieldValue(field) +
            (unit.isEmpty ? '' : ' $unit'),
        style: const TextStyle(
          fontSize: 10,
          color: Colors.black87,
          fontWeight: FontWeight.w900,
        ),
      );
    } else if (responseStyle == 'inspection-state' || dataType == 'enum') {
      final labels = options.isEmpty
          ? const ['مطلوب', 'نامطلوب', 'نیازمند بررسی']
          : options;
      response = Wrap(
        spacing: 12,
        runSpacing: 4,
        children: labels
            .map(
              (option) => Text(
                '□ $option',
                style: const TextStyle(
                  fontSize: 9,
                  color: Colors.black87,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
            .toList(),
      );
    } else if (dataType == 'boolean') {
      response = const Text(
        '□ بله     □ خیر',
        style: TextStyle(
          fontSize: 9,
          color: Colors.black87,
          fontWeight: FontWeight.w700,
        ),
      );
    } else if (responseStyle == 'measurement') {
      response = Text(
        'قرائت: __________________________________' +
            (unit.isEmpty ? '' : '  $unit'),
        style: const TextStyle(fontSize: 9, color: Colors.black87),
      );
    } else {
      response = const Text(
        'نتیجه / شرح یافته: __________________________________________________',
        style: TextStyle(fontSize: 9, color: Colors.black87),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: index.isEven ? const Color(0xFFF4F6F7) : Colors.white,
        border: Border.all(color: const Color(0xFFBAC6CB), width: .7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  field['label'].toString(),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.black87,
                    height: 1.35,
                  ),
                ),
              ),
              if (severityLabel.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: _severityColor(severity).withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: _severityColor(severity).withValues(alpha: .38),
                    ),
                  ),
                  child: Text(
                    'ریسک $severityLabel',
                    style: TextStyle(
                      color: _severityColor(severity),
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              if (unit.isNotEmpty && responseStyle != 'measurement')
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    unit,
                    style: const TextStyle(
                      fontSize: 8,
                      color: Color(0xFF476C9A),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          if (instruction.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              'راهنمای اجرا: $instruction',
              style: const TextStyle(
                fontSize: 8.5,
                color: Color(0xFF354D58),
                height: 1.4,
              ),
            ),
          ],
          if (criteria.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'معیار پذیرش: $criteria',
              style: const TextStyle(
                fontSize: 8.5,
                color: Color(0xFF354D58),
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF0F2),
              borderRadius: BorderRadius.circular(7),
            ),
            child: response,
          ),
        ],
      ),
    );
  }

  Widget _signature(String label) => Expanded(
        child: Column(
          children: [
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
            const SizedBox(height: 54),
            const Divider(color: Colors.black54),
            const Text('نام، امضا و تاریخ', style: TextStyle(fontSize: 9, color: Colors.black54)),
          ],
        ),
      );

  Widget _printPage(int index) {
    final order = widget.order;
    final asset = widget.asset;
    final pageFields = _pages[index];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(37, 35, 37, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('DABERIA | دابریا', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.black)),
                    const SizedBox(height: 4),
                    const Text('برگه اجرایی دستورکار و چک‌لیست نگهداری', style: TextStyle(fontSize: 10, color: Colors.black54)),
                    const SizedBox(height: 3),
                    Text(
                      'سایت: ' + _lookup(asset['siteName']) + (asset['siteCode'] == null ? '' : '  •  کد سایت: ' + _lookup(asset['siteCode'])),
                      style: const TextStyle(fontSize: 9, color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                width: 185,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(border: Border.all(color: Colors.black54)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('شماره کار: ' + _lookup(order['workOrderNumber']), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('فرم: ' + _lookup(widget.template?['code'] ?? widget.submission?['templateCode']), style: const TextStyle(fontSize: 9)),
                    Text('صفحه: ' + (index + 1).toString() + ' از ' + _pages.length.toString(), style: const TextStyle(fontSize: 9)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(border: Border.all(color: Colors.black87)),
            child: Column(
              children: [
                Text(
                  widget.submission == null
                      ? 'برگه اجرای دستورکار و چک‌لیست بازرسی'
                      : 'گزارش تکمیل‌شده و ثبت نتیجه کار',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.black),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: Text('تجهیز: ' + _lookup(asset['name']), style: const TextStyle(fontSize: 10))),
                    Expanded(child: Text('کد تجهیز: ' + _lookup(asset['code']), style: const TextStyle(fontSize: 10))),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(child: Text('سازنده/مدل: ' + _lookup(asset['manufacturer']) + ' / ' + _lookup(asset['model']), style: const TextStyle(fontSize: 9))),
                    Expanded(child: Text('شماره سریال: ' + _lookup(asset['serialNumber']), style: const TextStyle(fontSize: 9))),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(child: Text('نوع کار: ' + _lookup(order['workOrderType']), style: const TextStyle(fontSize: 9))),
                    Expanded(child: Text('اولویت: ' + _lookup(order['priority']), style: const TextStyle(fontSize: 9))),
                    Expanded(child: Text('موعد: ' + _displayDate(order['dueAtUtc']), style: const TextStyle(fontSize: 9))),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(child: Text('نیروی مسئول: ' + _lookup(order['assignedToDisplayName']), style: const TextStyle(fontSize: 9))),
                    Expanded(child: Text('تاریخ صدور: ' + _displayDate(order['createdAtUtc']), style: const TextStyle(fontSize: 9))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (index == 0) ...[
            Text('عنوان: ' + _lookup(order['title']), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('شرح کار / محدوده اجرا: ' + _lookup(order['description']), style: const TextStyle(fontSize: 10, height: 1.5)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(border: Border.all(color: Colors.black54)),
              child: const Text(
                'کنترل پیش از اجرا: ارزیابی ریسک، مجوز کار، ایزولاسیون و LOTO، PPE، ابزار معتبر و هماهنگی با بهره‌برداری طبق روش اجرایی سایت بررسی شود. در صورت وضعیت ناایمن، کار متوقف و به سرپرست گزارش شود.',
                style: TextStyle(fontSize: 9, height: 1.5),
              ),
            ),
            const SizedBox(height: 10),
          ] else
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('ادامه چک‌لیست اجرایی', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
            ),
          if (pageFields.isNotEmpty) ...[
            for (var row = 0; row < pageFields.length; row++) ...[
              if (row == 0 ||
                  _fieldSectionTitle(pageFields[row]) !=
                      _fieldSectionTitle(pageFields[row - 1]))
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Text(
                    _fieldSectionTitle(pageFields[row]),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Colors.black87,
                    ),
                  ),
                ),
              _fieldRow(pageFields[row], row),
            ],
          ] else
            Container(
              height: 160,
              alignment: Alignment.center,
              decoration: BoxDecoration(border: Border.all(color: Colors.black54)),
              child: const Text('مراحل اجرا و نتایج اندازه‌گیری در این بخش ثبت شود.'),
            ),
          const SizedBox(height: 10),
          if (index == _pages.length - 1) ...[
            const Text('شرح اقدامات انجام‌شده / قطعات مصرفی / مقادیر واقعی:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
            const SizedBox(height: 60),
            const Text('نتیجه نهایی:  □ قابل قبول     □ مشروط     □ مردود     □ نیازمند دستورکار اصلاحی', style: TextStyle(fontSize: 10)),
            const SizedBox(height: 12),
            Row(
              children: [
                _signature('تکنسین / تعمیرکار'),
                _signature('بازبین فنی'),
                _signature('تحویل‌گیرنده بهره‌برداری'),
              ],
            ),
          ] else
            const SizedBox(height: 145),
          const Spacer(),
          const Divider(color: Colors.black54),
          Text(
            'نسخه اجرایی DABERIA  •  شناسه تجهیز: ' + asset['id'].toString() +
                (widget.submission == null ? '  •  نسخه خالی برای اجرا' : '  •  فرم ثبت‌شده'),
            style: const TextStyle(fontSize: 8, color: Colors.black54),
          ),
        ],
      ),
    );
  }

  Future<void> _print() async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final document = pw.Document();
      for (var index = 0; index < _pages.length; index++) {
        if (_controller.hasClients) _controller.jumpToPage(index);
        await WidgetsBinding.instance.endOfFrame;
        final renderObject = _keys[index].currentContext?.findRenderObject();
        if (renderObject is! RenderRepaintBoundary) {
          throw StateError('صفحه چاپ آماده نیست.');
        }
        final image = await renderObject.toImage(pixelRatio: 2.4);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data == null) throw StateError('تصویر صفحه قابل تولید نیست.');
        final memoryImage = pw.MemoryImage(data.buffer.asUint8List());
        document.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Center(child: pw.Image(memoryImage, fit: pw.BoxFit.contain)),
          ),
        );
      }
      final name = 'DABERIA-' + _lookup(widget.order['workOrderNumber']) + '.pdf';
      await Printing.layoutPdf(
        name: name,
        format: PdfPageFormat.a4,
        onLayout: (_) async => document.save(),
      );
      if (_controller.hasClients) _controller.jumpToPage(0);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('چاپ برگه کار ناموفق بود: ' + error.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFE8ECEF),
          appBar: AppBar(
            title: const Text('پیش‌نمایش برگه کار A4'),
            actions: [
              IconButton(
                tooltip: 'چاپ / ذخیره PDF',
                onPressed: _printing ? null : _print,
                icon: _printing
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.print_rounded),
              ),
            ],
          ),
          body: PageView.builder(
            controller: _controller,
            itemCount: _pages.length,
            itemBuilder: (context, index) => Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: _pageWidth,
                  height: _pageHeight,
                  child: RepaintBoundary(
                    key: _keys[index],
                    child: _printPage(index),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
