import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'api_client.dart';
import 'asset_registry_page.dart';
import 'equipment_tree_action_card.dart';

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
  const AssetWorkbenchPage({
    super.key,
    required this.asset,
    this.initialTabIndex = 0,
    this.referenceMode,
    this.returnToSetupOnTreeCreated = false,
  });

  final Map<String, dynamic> asset;
  final int initialTabIndex;
  /// Optional onboarding focus: inspection or overhaul; null means all relevant maintenance suggestions.
  final String? referenceMode;
  final bool returnToSetupOnTreeCreated;

  @override
  State<AssetWorkbenchPage> createState() => _AssetWorkbenchPageState();
}

class _AssetWorkbenchPageState extends State<AssetWorkbenchPage> {
  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _templates = [];
  List<Map<String, dynamic>> _submissions = [];
  List<Map<String, dynamic>> _bomItems = [];
  List<Map<String, dynamic>> _assetRegistry = [];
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
        api.listPlans(assetId: _assetId),
        api.listWorkOrders(assetId: _assetId),
        api.listFormTemplates(assetId: _assetId),
        api.listFormSubmissions(assetId: _assetId),
        api.listAssetBom(_assetId),
        api.listAssetRegistry(),
      ]);
      if (!mounted) return;
      setState(() {
        _plans = results[0];
        _orders = results[1];
        _templates = results[2];
        _submissions = results[3];
        _bomItems = results[4];
        _assetRegistry = results[5];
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

  /// Forms are scoped to this equipment's PM plans, work orders or field submissions.
  /// The tenant-wide template library is not presented as a general catalogue here.
  List<Map<String, dynamic>> get _assetTemplates {
    final linkedIds = <String>{};
    for (final plan in _plans) {
      final id = plan['formTemplateId']?.toString();
      if (id != null && id.isNotEmpty) linkedIds.add(id);
    }
    for (final order in _orders) {
      final id = order['formTemplateId']?.toString();
      if (id != null && id.isNotEmpty) linkedIds.add(id);
    }
    for (final submission in _submissions) {
      final id = submission['templateId']?.toString();
      if (id != null && id.isNotEmpty) linkedIds.add(id);
    }
    return _templates
        .where((template) => linkedIds.contains(template['id'].toString()))
        .toList(growable: false);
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
    final templates = _assetTemplates;
    if (templates.isEmpty) return '';
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        String? selected = initialId;
        if (selected == null ||
            !templates.any((item) => item['id'].toString() == selected)) {
          selected = templates.first['id'].toString();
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
                    ...templates.map((item) => DropdownMenuItem<String?>(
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

  bool _isOverhaulSuggestion(Map<String, dynamic> item) {
    final code = item['cadenceCode']?.toString().toUpperCase() ?? '';
    final formCode = item['formCode']?.toString().toUpperCase() ?? '';
    final title = item['title']?.toString() ?? '';
    return item['isOverhaulReview'] == true ||
        code.contains('OVERHAUL') ||
        formCode.contains('OVERHAUL') ||
        title.contains('اورهال');
  }

  bool _isInspectionSuggestion(Map<String, dynamic> item) {
    final formCode = item['formCode']?.toString().toUpperCase() ?? '';
    final title = item['title']?.toString() ?? '';
    final formTitle = item['formTitle']?.toString() ?? '';
    return formCode.contains('INS') ||
        title.contains('بازرسی') ||
        title.contains('بازدید') ||
        formTitle.contains('بازرسی');
  }

  Future<void> _offerReferenceMaintenance({String? mode}) async {
    final api = _api;
    if (api == null || DemoApiSession.offlineReadOnlyMode) return;
    setState(() => _loading = true);
    try {
      final options = await api.getReferenceMaintenanceOptions(_assetId);
      var activities = (options['activities'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (mode == 'overhaul') {
        activities = activities.where(_isOverhaulSuggestion).toList();
      } else if (mode == 'inspection') {
        activities = activities.where(_isInspectionSuggestion).toList();
      }
      if (activities.isEmpty) {
        _message(
          mode == 'overhaul'
              ? 'برای نوع این تجهیز پیشنهاد اورهال مرجع تعریف نشده است؛ برنامه اورهال اختصاصی را پس از بررسی مدارک سازنده تعریف کنید.'
              : mode == 'inspection'
                  ? 'برای نوع این تجهیز قالب بازرسی مرجع موجود نیست؛ می‌توانید قالب مختص سایت را ایجاد کنید.'
                  : 'برای نوع این تجهیز بسته مرجع نگهداری و بازرسی موجود نیست؛ برنامه اختصاصی را با مدارک OEM تعریف کنید.',
        );
        return;
      }

      final choice = await showDialog<String>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text(
              mode == 'overhaul'
                  ? 'پیشنهاد اورهال برای همین تجهیز'
                  : mode == 'inspection'
                      ? 'پیشنهاد بازرسی برای همین تجهیز'
                      : 'پیشنهادهای نگهداری و بازرسی همین تجهیز',
            ),
            content: Text(
              'این پیشنهادها بر اساس نوع فنی «${widget.asset['name']}» ارائه شده‌اند، نه به‌عنوان برنامه‌های عمومی سازمان. می‌توانید همه پیشنهادهای این بخش را بارگذاری کنید، موارد مناسب را انتخاب و ویرایش کنید یا فعلاً از آن‌ها صرف‌نظر کنید. نصب پیشنهاد هیچ دستورکاری صادر نمی‌کند.',
              style: const TextStyle(height: 1.8),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'later'),
                child: const Text('فعلاً نه'),
              ),
              OutlinedButton(
                onPressed: () => Navigator.pop(dialogContext, 'custom'),
                child: const Text('انتخاب و ویرایش'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, 'full'),
                child: Text(
                  mode == null ? 'بارگذاری کامل بسته' : 'افزودن همه پیشنهادهای این بخش',
                ),
              ),
            ],
          ),
        ),
      );
      if (choice == null || choice == 'later' || !mounted) return;

      List<String>? selectedCodes;
      final overrides = <Map<String, dynamic>>[];
      if (choice == 'custom') {
        final titleControllers = <String, TextEditingController>{
          for (final item in activities)
            item['cadenceCode'].toString():
                TextEditingController(text: item['title'].toString()),
        };
        final intervalControllers = <String, TextEditingController>{
          for (final item in activities)
            item['cadenceCode'].toString(): TextEditingController(
              text: (item['intervalValue'] ?? 1).toString(),
            ),
        };
        final frequencyValues = <String, String>{
          for (final item in activities)
            item['cadenceCode'].toString():
                item['frequency']?.toString() ?? 'months',
        };
        final selectedCodesSet = activities
            .map((item) => item['cadenceCode'].toString())
            .toSet();

        final selected = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (dialogContext, setDialogState) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('انتخاب و ویرایش برنامه‌های همین تجهیز'),
                content: SizedBox(
                  width: 650,
                  height: 610,
                  child: ListView(
                    children: [
                      const Text(
                        'فقط فعالیت‌هایی را انتخاب کنید که با سازنده، مدل/سریال، شرایط کاری و الزامات سایت سازگارند. عنوان و تناوب انتخابی پیش از ثبت قابل ویرایش است.',
                        style: TextStyle(fontSize: 11, height: 1.7),
                      ),
                      const SizedBox(height: 10),
                      for (final item in activities)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: selectedCodesSet.contains(item['cadenceCode'].toString()),
                                  onChanged: (value) => setDialogState(() {
                                    final code = item['cadenceCode'].toString();
                                    if (value == true) {
                                      selectedCodesSet.add(code);
                                    } else {
                                      selectedCodesSet.remove(code);
                                    }
                                  }),
                                  title: Text(
                                    item['title'].toString(),
                                    style: const TextStyle(fontWeight: FontWeight.w900),
                                  ),
                                  subtitle: Text(
                                    'قالب مرتبط: ${item['formTitle']}'
                                    '${item['isOverhaulReview'] == true ? ' • بازنگری دامنه اورهال' : ''}',
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                  controlAffinity: ListTileControlAffinity.leading,
                                ),
                                TextField(
                                  controller: titleControllers[item['cadenceCode'].toString()],
                                  decoration: const InputDecoration(labelText: 'عنوان در برنامه سازمان'),
                                ),
                                const SizedBox(height: 7),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: intervalControllers[item['cadenceCode'].toString()],
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(labelText: 'فاصله تکرار'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 3,
                                      child: DropdownButtonFormField<String>(
                                        initialValue: frequencyValues[item['cadenceCode'].toString()],
                                        decoration: const InputDecoration(labelText: 'واحد تناوب'),
                                        items: const [
                                          DropdownMenuItem(value: 'days', child: Text('روز')),
                                          DropdownMenuItem(value: 'weeks', child: Text('هفته')),
                                          DropdownMenuItem(value: 'months', child: Text('ماه')),
                                          DropdownMenuItem(value: 'years', child: Text('سال')),
                                        ],
                                        onChanged: (value) {
                                          if (value != null) {
                                            setDialogState(() {
                                              frequencyValues[item['cadenceCode'].toString()] = value;
                                            });
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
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
                    onPressed: selectedCodesSet.isEmpty
                        ? null
                        : () {
                            final edits = <Map<String, dynamic>>[];
                            for (final item in activities) {
                              final code = item['cadenceCode'].toString();
                              if (!selectedCodesSet.contains(code)) continue;
                              final title = titleControllers[code]!.text.trim();
                              final interval = int.tryParse(intervalControllers[code]!.text.trim());
                              if (title.isEmpty || interval == null || interval < 1 || interval > 365) {
                                ScaffoldMessenger.of(dialogContext).showSnackBar(
                                  const SnackBar(
                                    content: Text('عنوان و فاصله تکرار باید معتبر باشند؛ فاصله از ۱ تا ۳۶۵ است.'),
                                  ),
                                );
                                return;
                              }
                              edits.add({
                                'cadenceCode': code,
                                'title': title,
                                'frequency': frequencyValues[code],
                                'intervalValue': interval,
                              });
                            }
                            Navigator.pop(dialogContext, {
                              'codes': selectedCodesSet.toList(),
                              'overrides': edits,
                            });
                          },
                    child: const Text('ثبت موارد انتخاب‌شده'),
                  ),
                ],
              ),
            ),
          ),
        );

        for (final controller in titleControllers.values) {
          controller.dispose();
        }
        for (final controller in intervalControllers.values) {
          controller.dispose();
        }
        if (selected == null || !mounted) return;
        selectedCodes = (selected['codes'] as List).cast<String>();
        overrides.addAll(
          (selected['overrides'] as List)
              .map((item) => Map<String, dynamic>.from(item as Map)),
        );
      } else if (mode != null) {
        selectedCodes = activities
            .map((item) => item['cadenceCode'].toString())
            .toList();
      }

      final result = await api.installStandardMaintenanceForAsset(
        _assetId,
        selectedCadenceCodes: selectedCodes,
        overrides: overrides,
      );
      final plansCreated = (result['plansCreated'] as num?)?.toInt() ?? 0;
      final formsCreated = (result['formsCreated'] as num?)?.toInt() ?? 0;
      final skipped = (result['skippedExisting'] as num?)?.toInt() ?? 0;
      _message(
        'برای همین تجهیز ثبت شد: $plansCreated برنامه و $formsCreated قالب مرتبط؛ $skipped مورد تکراری رد شد. هیچ دستورکاری صادر نشده است.',
      );
      await _load();
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
    final firstDue = TextEditingController(
      text: DateTime.now().add(const Duration(days: 30)).toIso8601String().substring(0, 10),
    );
    final interval = TextEditingController(text: '1');
    final lead = TextEditingController(text: '7');
    var frequency = 'months';
    var templateId = _assetTemplates.isEmpty ? null : _assetTemplates.first['id'].toString();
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
                      decoration: const InputDecoration(labelText: 'عنوان برنامه *'),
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
                        ..._assetTemplates.map((item) => DropdownMenuItem<String?>(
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
        ? const Color(0xFFB95048)
        : const Color(0xFF287A5A);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 7),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDCE4E7)),
      ),
      child: Row(
        children: [
          Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: const Color(0xFFF0F4F5),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.precision_manufacturing_outlined,
              color: Color(0xFF245965),
              size: 25,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.asset['name'].toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF172F3A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'کد ' + widget.asset['code'].toString() +
                      '  •  تگ ' + (widget.asset['tagNumber'] ?? '—').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: Color(0xFF73858D)),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _pill('بحرانیّت: ' + criticality, color),
                    _pill(
                      'مدل: ' + (widget.asset['model'] ?? 'ثبت نشده').toString(),
                      const Color(0xFF607D8B),
                    ),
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
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('بستن'),
                  ),
                ],
              ),
            ),
            icon: const Icon(Icons.qr_code_2_rounded),
          ),
        ],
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

  Widget _plansTab() => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(
                  'برنامه‌های همین تجهیز (' + _plans.length.toString() + ')',
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653)),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                          ? null
                          : () => _offerReferenceMaintenance(
                                mode: widget.referenceMode == 'overhaul' ? 'overhaul' : null,
                              ),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                      label: Text(
                        widget.referenceMode == 'overhaul'
                            ? 'پیشنهاد اورهال مرجع'
                            : 'پیشنهاد برنامه مرجع',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _loading || DemoApiSession.offlineReadOnlyMode ? null : _createPlan,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('برنامه اختصاصی'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _plans.isEmpty
                ? _emptyState(
                    Icons.calendar_month_outlined,
                    'برای این تجهیز برنامه‌ای وجود ندارد',
                    'برای دیدن پیشنهادهای مخصوص این تجهیز از «پیشنهاد برنامه مرجع» استفاده کن؛ یا یک برنامه اختصاصی برای همین تجهیز بساز.',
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
            const Divider(height: 18),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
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

  Widget _formsTab() => ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'قالب‌های مرتبط با همین تجهیز (' + _assetTemplates.length.toString() + ')',
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF214653)),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                    ? null
                    : () => _offerReferenceMaintenance(mode: 'inspection'),
                icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                label: const Text('پیشنهاد بازرسی'),
              ),
            ],
          ),
          const SizedBox(height: 7),
          if (_assetTemplates.isEmpty)
            const Card(
              child: ListTile(
                title: Text('هنوز قالب بازرسی یا اجرای مرتبط با این تجهیز نصب نشده است.'),
                subtitle: Text('پیشنهادها فقط بر اساس نوع همین تجهیز نمایش داده می‌شوند.'),
              ),
            ),
          for (final template in _assetTemplates)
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
                trailing: IconButton(
                  tooltip: 'ثبت فرم برای همین تجهیز',
                  onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                      ? null
                      : () => _fillForm(template: template),
                  icon: const Icon(Icons.edit_note_rounded),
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

  Future<void> _editBomItem({Map<String, dynamic>? existing}) async {
    final partNo = TextEditingController(text: existing?['partNumber']?.toString() ?? '');
    final name = TextEditingController(text: existing?['name']?.toString() ?? '');
    final description = TextEditingController(text: existing?['description']?.toString() ?? '');
    final qty = TextEditingController(text: existing == null ? '1' : existing['quantity']?.toString() ?? '');
    final unit = TextEditingController(text: existing?['unit']?.toString() ?? 'عدد');
    final manufacturer = TextEditingController(text: existing?['manufacturer']?.toString() ?? '');
    final model = TextEditingController(text: existing?['model']?.toString() ?? '');
    final revision = TextEditingController(text: existing?['revision']?.toString() ?? '');
    final reference = TextEditingController(text: existing?['referenceDocument']?.toString() ?? '');
    var parentId = existing?['parentItemId']?.toString();
    var linkedAssetId = existing?['linkedAssetId']?.toString();
    var critical = existing?['isCritical'] == true;
    var consumable = existing?['isConsumable'] == true;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text(existing == null ? 'افزودن قلم به BOM' : 'ویرایش قلم BOM'),
            content: SizedBox(
              width: 560,
              height: 590,
              child: ListView(
                children: [
                  TextField(controller: partNo, decoration: const InputDecoration(labelText: 'شماره فنی *')),
                  const SizedBox(height: 8),
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'نام قطعه یا مجموعه *')),
                  const SizedBox(height: 8),
                  TextField(
                    minLines: 2,
                    maxLines: 3,
                    controller: description,
                    decoration: const InputDecoration(labelText: 'شرح فنی'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: parentId,
                    decoration: const InputDecoration(labelText: 'والد در ساختار BOM'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('سطح اصلی')),
                      ..._bomItems.where((x) => x['id'].toString() != existing?['id']?.toString()).map(
                        (x) => DropdownMenuItem<String?>(
                          value: x['id'].toString(),
                          child: Text(x['partNumber'].toString() + ' — ' + x['name'].toString(), overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: (value) => setDialogState(() => parentId = value),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: linkedAssetId,
                    decoration: const InputDecoration(labelText: 'اتصال به زیرتجهیز واقعی (اختیاری)'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('بدون اتصال')),
                      ..._assetRegistry.where((x) =>
                        x['id'].toString() != _assetId &&
                        x['siteId'].toString() == widget.asset['siteId'].toString()
                      ).map((x) => DropdownMenuItem<String?>(
                        value: x['id'].toString(),
                        child: Text(x['code'].toString() + ' — ' + x['name'].toString(), overflow: TextOverflow.ellipsis),
                      )),
                    ],
                    onChanged: (value) => setDialogState(() => linkedAssetId = value),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: qty, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'تعداد نصب‌شده (در صورت اطلاع)'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: unit, decoration: const InputDecoration(labelText: 'واحد *'))),
                  ]),
                  const SizedBox(height: 8),
                  TextField(controller: manufacturer, decoration: const InputDecoration(labelText: 'سازنده')),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: model, decoration: const InputDecoration(labelText: 'مدل'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: revision, decoration: const InputDecoration(labelText: 'Revision'))),
                  ]),
                  const SizedBox(height: 8),
                  TextField(controller: reference, decoration: const InputDecoration(labelText: 'مرجع نقشه یا دفترچه')),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: critical,
                    onChanged: (v) => setDialogState(() => critical = v == true),
                    title: const Text('قطعه بحرانی'),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: consumable,
                    onChanged: (v) => setDialogState(() => consumable = v == true),
                    title: const Text('قطعه مصرفی'),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
              FilledButton(
                onPressed: () {
                  final rawAmount = qty.text.trim().replaceAll(',', '.');
                  final amount = rawAmount.isEmpty ? null : double.tryParse(rawAmount);
                  if (partNo.text.trim().isEmpty || name.text.trim().isEmpty ||
                      unit.text.trim().isEmpty ||
                      (rawAmount.isNotEmpty &&
                          (amount == null || !amount.isFinite || amount <= 0))) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(content: Text('شماره فنی، نام، واحد و در صورت ورود، تعداد مثبت و معتبر الزامی است.')),
                    );
                    return;
                  }
                  Navigator.pop(dialogContext, {
                    'parentItemId': parentId,
                    'linkedAssetId': linkedAssetId,
                    'partNumber': partNo.text.trim(),
                    'name': name.text.trim(),
                    'description': description.text.trim().isEmpty ? null : description.text.trim(),
                    'quantity': amount,
                    'unit': unit.text.trim(),
                    'manufacturer': manufacturer.text.trim().isEmpty ? null : manufacturer.text.trim(),
                    'model': model.text.trim().isEmpty ? null : model.text.trim(),
                    'revision': revision.text.trim().isEmpty ? null : revision.text.trim(),
                    'referenceDocument': reference.text.trim().isEmpty ? null : reference.text.trim(),
                    'isCritical': critical,
                    'isConsumable': consumable,
                    'sortOrder': existing?['sortOrder'] ?? _bomItems.length,
                    if (existing != null) 'expectedVersion': existing['version'],
                  });
                },
                child: const Text('ذخیره قلم'),
              ),
            ],
          ),
        ),
      ),
    );

    partNo.dispose();
    name.dispose();
    description.dispose();
    qty.dispose();
    unit.dispose();
    manufacturer.dispose();
    model.dispose();
    revision.dispose();
    reference.dispose();
    if (result == null || !mounted) return;
    setState(() => _loading = true);
    try {
      if (existing == null) {
        await _api!.createAssetBomItem(_assetId, result);
      } else {
        await _api!.updateAssetBomItem(_assetId, existing['id'].toString(), result);
      }
      await _load();
      _message(existing == null ? 'قلم به BOM اضافه شد.' : 'قلم BOM ویرایش شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteBomItem(Map<String, dynamic> item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف قلم BOM'),
        content: Text('«${item['partNumber']} — ${item['name']}» حذف شود؟ در صورت وجود زیرمجموعه، ابتدا باید آن را جابه‌جا کنید.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بازگشت')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      await _api!.deleteAssetBomItem(_assetId, item['id'].toString());
      await _load();
      _message('قلم BOM حذف شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Widget> _bomChildren(String? parentId, int depth, Set<String> visited) {
    final items = _bomItems.where((x) => x['parentItemId']?.toString() == parentId).toList()
      ..sort((a, b) => ((a['sortOrder'] as num?)?.toInt() ?? 0).compareTo((b['sortOrder'] as num?)?.toInt() ?? 0));
    final result = <Widget>[];
    for (final item in items) {
      final id = item['id'].toString();
      if (!visited.add(id)) continue;
      Map<String, dynamic>? linked;
      for (final asset in _assetRegistry) {
        if (asset['id'].toString() == item['linkedAssetId']?.toString()) {
          linked = asset;
          break;
        }
      }
      result.add(
        Padding(
          padding: EdgeInsetsDirectional.only(start: depth * 18.0),
          child: Card(
            margin: const EdgeInsets.only(bottom: 7),
            child: ListTile(
              leading: Icon(
                item['isCritical'] == true ? Icons.warning_amber_rounded : Icons.settings_outlined,
                color: item['isCritical'] == true ? const Color(0xFFB95C52) : const Color(0xFF447A85),
              ),
              title: Text(item['partNumber'].toString() + ' — ' + item['name'].toString()),
              subtitle: Text(
                '${item['quantity'] == null ? 'مقدار نصب‌شده: نامشخص' : '${item['quantity']} ${item['unit']}'}'
                '${item['isConsumable'] == true ? ' • مصرفی' : ''}'
                '${linked == null ? '' : ' • زیرتجهیز: ${linked['code']}'}'
                '${item['verificationStatus'] == 'NeedsReview' ? ' • نیازمند تطبیق مهندسی/OEM' : ''}',
              ),
              trailing: Wrap(
                spacing: 0,
                children: [
                  IconButton(
                    tooltip: 'ویرایش',
                    onPressed: _loading || DemoApiSession.offlineReadOnlyMode ? null : () => _editBomItem(existing: item),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: _loading || DemoApiSession.offlineReadOnlyMode ? null : () => _deleteBomItem(item),
                    icon: const Icon(Icons.delete_outline, size: 19, color: Color(0xFFB95C52)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      result.addAll(_bomChildren(id, depth + 1, Set<String>.from(visited)));
    }
    return result;
  }

  Future<void> _offerReferenceBom() async {
    final api = _api;
    if (api == null || DemoApiSession.offlineReadOnlyMode) return;
    setState(() => _loading = true);
    try {
      final options = await api.getReferenceBomOptions(_assetId);
      final items = (options['items'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (items.isEmpty) {
        _message('برای نوع این تجهیز فعلاً BOM مرجع تعریف نشده است؛ می‌توانید BOM را دستی بسازید.');
        return;
      }

      final choice = await showDialog<String>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('BOM مرجع برای همین تجهیز'),
            content: Text(
              'الگوی ساختاری پیشنهادی برای «${widget.asset['name']}» موجود است. می‌توانید همه اجزا را اضافه کنید، اجزای دلخواه را انتخاب و ویرایش کنید یا فعلاً از آن استفاده نکنید. کدهای REF شماره فنی OEM نیستند.',
              style: const TextStyle(height: 1.8),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'later'),
                child: const Text('فعلاً نه'),
              ),
              OutlinedButton(
                onPressed: () => Navigator.pop(dialogContext, 'custom'),
                child: const Text('انتخاب و ویرایش اجزا'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, 'full'),
                child: const Text('افزودن کامل BOM مرجع'),
              ),
            ],
          ),
        ),
      );
      if (choice == null || choice == 'later' || !mounted) return;

      Map<String, dynamic> result;
      if (choice == 'full') {
        result = await api.installReferenceBom(_assetId);
      } else {
        final selectedCodes = items
            .where((item) => item['isAlreadyInstalled'] != true)
            .map((item) => item['code'].toString())
            .toSet();
        if (selectedCodes.isEmpty) {
          _message('تمام اجزای این الگوی مرجع قبلاً وارد BOM تجهیز شده‌اند.');
          return;
        }

        final partNumberControllers = <String, TextEditingController>{
          for (final item in items)
            item['code'].toString(): TextEditingController(
              text: item['partNumber'].toString(),
            ),
        };
        final nameControllers = <String, TextEditingController>{
          for (final item in items)
            item['code'].toString(): TextEditingController(
              text: item['name'].toString(),
            ),
        };
        final quantityControllers = <String, TextEditingController>{
          for (final item in items)
            item['code'].toString(): TextEditingController(
              text: item['quantity'].toString(),
            ),
        };
        final unitControllers = <String, TextEditingController>{
          for (final item in items)
            item['code'].toString(): TextEditingController(
              text: item['unit'].toString(),
            ),
        };

        final selected = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (dialogContext, setDialogState) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('انتخاب و ویرایش ساختار BOM'),
                content: SizedBox(
                  width: 660,
                  height: 620,
                  child: ListView(
                    children: [
                      const Card(
                        color: Color(0xFFFFF5E5),
                        child: Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            'کدهای REF شناسه موقت کتابخانه هستند، نه شماره فنی سازنده. قبل از تأیید نهایی، شماره قطعه، مقدار و ساختار را با نقشه انفجاری، فهرست قطعات و مدل/سریال OEM تطبیق دهید.',
                            style: TextStyle(fontSize: 11, height: 1.7),
                          ),
                        ),
                      ),
                      for (final item in items)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: selectedCodes.contains(item['code'].toString()),
                                  onChanged: item['isAlreadyInstalled'] == true
                                      ? null
                                      : (value) => setDialogState(() {
                                            final code = item['code'].toString();
                                            if (value == true) {
                                              selectedCodes.add(code);
                                            } else {
                                              selectedCodes.remove(code);
                                            }
                                          }),
                                  title: Text(
                                    item['name'].toString(),
                                    style: const TextStyle(fontWeight: FontWeight.w900),
                                  ),
                                  subtitle: Text(
                                    [
                                      if (item['parentCode'] != null)
                                        'زیرمجموعه: ${item['parentCode']}',
                                      if (item['isCritical'] == true) 'قطعه بحرانی',
                                      if (item['isConsumable'] == true) 'مصرفی',
                                      if (item['isAlreadyInstalled'] == true) 'قبلاً وارد BOM شده',
                                    ].join(' • '),
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                  controlAffinity: ListTileControlAffinity.leading,
                                ),
                                if (item['isAlreadyInstalled'] != true) ...[
                                  TextField(
                                    controller: partNumberControllers[item['code'].toString()],
                                    decoration: const InputDecoration(labelText: 'شماره فنی در سازمان (کد REF را با OEM جایگزین کنید)'),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: nameControllers[item['code'].toString()],
                                    decoration: const InputDecoration(labelText: 'عنوان قطعه / مجموعه'),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: quantityControllers[item['code'].toString()],
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          decoration: const InputDecoration(labelText: 'تعداد'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: unitControllers[item['code'].toString()],
                                          decoration: const InputDecoration(labelText: 'واحد'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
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
                    onPressed: selectedCodes.isEmpty
                        ? null
                        : () {
                            final overrides = <Map<String, dynamic>>[];
                            for (final item in items) {
                              final code = item['code'].toString();
                              if (!selectedCodes.contains(code)) continue;
                              final partNo = partNumberControllers[code]!.text.trim();
                              final title = nameControllers[code]!.text.trim();
                              final quantity = double.tryParse(
                                quantityControllers[code]!.text.trim().replaceAll(',', '.'),
                              );
                              final unit = unitControllers[code]!.text.trim();
                              if (partNo.isEmpty || title.isEmpty ||
                                  quantity == null || !quantity.isFinite ||
                                  quantity <= 0 || unit.isEmpty) {
                                ScaffoldMessenger.of(dialogContext).showSnackBar(
                                  const SnackBar(
                                    content: Text('شماره فنی، عنوان، تعداد مثبت و واحد برای تمام اجزای انتخابی الزامی است.'),
                                  ),
                                );
                                return;
                              }
                              overrides.add({
                                'code': code,
                                'partNumber': partNo,
                                'name': title,
                                'quantity': quantity,
                                'unit': unit,
                              });
                            }
                            Navigator.pop(dialogContext, {
                              'selectedCodes': selectedCodes.toList(),
                              'overrides': overrides,
                            });
                          },
                    child: const Text('ثبت اجزای انتخاب‌شده'),
                  ),
                ],
              ),
            ),
          ),
        );

        for (final controller in partNumberControllers.values) {
          controller.dispose();
        }
        for (final controller in nameControllers.values) {
          controller.dispose();
        }
        for (final controller in quantityControllers.values) {
          controller.dispose();
        }
        for (final controller in unitControllers.values) {
          controller.dispose();
        }
        if (selected == null || !mounted) return;
        result = await api.installReferenceBom(
          _assetId,
          selectedCodes: (selected['selectedCodes'] as List).cast<String>(),
          overrides: (selected['overrides'] as List)
              .map((item) => Map<String, dynamic>.from(item as Map))
              .toList(),
        );
      }

      final created = (result['created'] as num?)?.toInt() ?? 0;
      final skipped = (result['skippedExisting'] as num?)?.toInt() ?? 0;
      _message('BOM مرجع ثبت شد: $created قلم جدید؛ $skipped قلم قبلاً ثبت‌شده رد شد. کدهای REF را با شماره‌های OEM تطبیق دهید.');
      await _load();
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _bomTab() => Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: const Color(0xFFDCE4E7)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 3,
                      height: 32,
                      decoration: BoxDecoration(
                        color: const Color(0xFF176B72),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ساختار قطعات و مجموعه‌ها',
                            style: TextStyle(
                              color: Color(0xFF172F3A),
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${_bomItems.length} قلم در BOM مهندسی این تجهیز',
                            style: const TextStyle(
                              color: Color(0xFF73858D),
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F5F6),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: const Color(0xFFE0E7E9)),
                      ),
                      child: Text(
                        _bomItems.length.toString(),
                        style: const TextStyle(
                          color: Color(0xFF245965),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                          ? null
                          : _offerReferenceBom,
                      icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                      label: const Text('پیشنهاد BOM مرجع'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                          ? null
                          : () => _editBomItem(),
                      icon: const Icon(Icons.add, size: 17),
                      label: const Text('افزودن قلم'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _bomItems.isEmpty
                ? _emptyState(
                    Icons.inventory_2_outlined,
                    'BOM این تجهیز ثبت نشده است',
                    'شماره فنی، تعداد نصب‌شده و زیرمجموعه‌های قطعات را ثبت کنید. موجودی قابل مصرف در ماژول انبار مدیریت می‌شود.',
                    action: OutlinedButton.icon(
                      onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                          ? null
                          : () => _editBomItem(),
                      icon: const Icon(Icons.add),
                      label: const Text('تعریف اولین قلم BOM'),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
                    children: [
                      Container(
                        margin: const EdgeInsets.only(bottom: 9),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F7F8),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: const Color(0xFFDCE4E7)),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: Color(0xFF526D78),
                              size: 17,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'BOM، ساختار مهندسی قطعات و مجموعه‌های نصب‌شده است؛ این اطلاعات به‌تنهایی موجودی انبار یا رزرو قطعه ایجاد نمی‌کند.',
                                style: TextStyle(
                                  fontSize: 10,
                                  height: 1.7,
                                  color: Color(0xFF526D78),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ..._bomChildren(null, 0, <String>{}),
                    ],
                  ),
          ),
        ],
      );

  Widget _bomMetaTag(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .07),
          border: Border.all(color: color.withValues(alpha: .18)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  List<Widget> _bomChildren(String? parentId, int depth, Set<String> visited) {
    final items = _bomItems
        .where((x) => x['parentItemId']?.toString() == parentId)
        .toList()
      ..sort(
        (a, b) => ((a['sortOrder'] as num?)?.toInt() ?? 0)
            .compareTo((b['sortOrder'] as num?)?.toInt() ?? 0),
      );
    final result = <Widget>[];
    for (final item in items) {
      final id = item['id'].toString();
      if (!visited.add(id)) continue;
      Map<String, dynamic>? linked;
      for (final asset in _assetRegistry) {
        if (asset['id'].toString() == item['linkedAssetId']?.toString()) {
          linked = asset;
          break;
        }
      }
      final needsReview = item['verificationStatus'] == 'NeedsReview';
      final critical = item['isCritical'] == true;
      final quantity = item['quantity'];
      final unit = (item['unit'] ?? '').toString();
      final quantityLabel = quantity == null
          ? 'تعداد نصب‌شده: نامشخص'
          : 'تعداد نصب‌شده: $quantity $unit'.trim();
      final tags = <Widget>[
        _bomMetaTag(
          quantityLabel,
          quantity == null
              ? const Color(0xFFB97822)
              : const Color(0xFF526D78),
        ),
        if (item['isConsumable'] == true)
          _bomMetaTag('مصرفی', const Color(0xFF4779B9)),
        if (linked != null)
          _bomMetaTag(
            'زیرتجهیز: ${linked['code']}',
            const Color(0xFF176B72),
          ),
        if (needsReview)
          _bomMetaTag(
            'نیازمند تطبیق مهندسی / OEM',
            const Color(0xFFB97822),
          ),
      ];
      result.add(
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: depth * 17.0,
            bottom: 6,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: critical
                    ? const Color(0xFFE5C8C5)
                    : const Color(0xFFDCE4E7),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 3,
                  height: 47,
                  decoration: BoxDecoration(
                    color: critical
                        ? const Color(0xFFB95048)
                        : const Color(0xFF176B72),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 9),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: critical
                        ? const Color(0xFFFFF1EF)
                        : const Color(0xFFF0F4F5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    critical
                        ? Icons.warning_amber_outlined
                        : Icons.settings_outlined,
                    color: critical
                        ? const Color(0xFFB95048)
                        : const Color(0xFF245965),
                    size: 19,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['partNumber'].toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF73858D),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item['name'].toString(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF172F3A),
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: tags,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 3),
                Column(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'ویرایش قلم',
                      onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                          ? null
                          : () => _editBomItem(existing: item),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'حذف قلم',
                      onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                          ? null
                          : () => _deleteBomItem(item),
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: Color(0xFFB95048),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      result.addAll(_bomChildren(id, depth + 1, Set<String>.from(visited)));
    }
    return result;
  }

  Widget _assetNode(
    Map<String, dynamic> asset,
    int depth,
    Set<String> path, {
    bool isLast = true,
  }) {
    final id = asset['id'].toString();
    if (!path.add(id)) return const SizedBox.shrink();
    final children = _assetRegistry
        .where((item) => item['parentAssetId']?.toString() == id)
        .toList(growable: false);
    final isCurrent = id == _assetId;
    final isCritical = asset['criticality'] == 'critical' ||
        asset['criticality'] == 'high';
    final nodeContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isCurrent
                  ? const Color(0xFF8BBABB)
                  : const Color(0xFFDCE4E7),
              width: isCurrent ? 1.3 : 1,
            ),
          ),
          child: InkWell(
            onTap: isCurrent
                ? null
                : () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => AssetWorkbenchPage(asset: asset),
                      ),
                    ),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 43,
                    decoration: BoxDecoration(
                      color: isCritical
                          ? const Color(0xFFB95048)
                          : isCurrent
                              ? const Color(0xFF176B72)
                              : const Color(0xFFB8C6CB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isCritical
                          ? const Color(0xFFFFF1EF)
                          : const Color(0xFFF0F4F5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      depth == 0
                          ? Icons.account_tree_outlined
                          : Icons.precision_manufacturing_outlined,
                      color: isCritical
                          ? const Color(0xFFB95048)
                          : const Color(0xFF245965),
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          asset['code'].toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF73858D),
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          asset['name'].toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF172F3A),
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if ((asset['model'] ?? '').toString().isNotEmpty ||
                            (asset['serialNumber'] ?? '').toString().isNotEmpty ||
                            children.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 5,
                            runSpacing: 4,
                            children: [
                              if ((asset['model'] ?? '').toString().isNotEmpty)
                                _bomMetaTag(
                                  'مدل: ${asset['model']}',
                                  const Color(0xFF607D8B),
                                ),
                              if ((asset['serialNumber'] ?? '').toString().isNotEmpty)
                                _bomMetaTag(
                                  'سریال: ${asset['serialNumber']}',
                                  const Color(0xFF607D8B),
                                ),
                              if (children.isNotEmpty)
                                _bomMetaTag(
                                  '${children.length} زیرتجهیز',
                                  const Color(0xFF176B72),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 5),
                  isCurrent
                      ? const Icon(
                          Icons.radio_button_checked_rounded,
                          color: Color(0xFF176B72),
                          size: 18,
                        )
                      : const Icon(
                          Icons.open_in_new_rounded,
                          color: Color(0xFF87969C),
                          size: 16,
                        ),
                ],
              ),
            ),
          ),
        ),
        for (var index = 0; index < children.length; index++)
          _assetNode(
            children[index],
            depth + 1,
            Set<String>.from(path),
            isLast: index == children.length - 1,
          ),
      ],
    );

    if (depth == 0) return nodeContent;

    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: depth * 18.0),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 18,
              child: CustomPaint(
                painter: _EquipmentTreeConnectorPainter(
                  isLast: isLast,
                  isRtl: isRtl,
                ),
                child: const SizedBox.expand(),
              ),
            ),
            Expanded(child: nodeContent),
          ],
        ),
      ),
    );
  }

  Future<void> _generateEngineeringProposal() async {
    final api = _api;
    if (api == null || DemoApiSession.offlineReadOnlyMode) return;
    setState(() => _loading = true);
    try {
      final proposal = await api.getAssetEngineeringProposal(_assetId);
      if (proposal['supported'] != true) {
        _message((proposal['message'] ?? 'برای این نوع تجهیز الگوی مهندسی تعریف نشده است.').toString());
        return;
      }

      final subassemblies = (proposal['subassemblies'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      final bomItems = (proposal['bomItems'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      final selectedSubassemblies = <String>{};
      final selectedBomItems = bomItems.map((item) => item['key'].toString()).toSet();

      final selection = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('پیشنهاد مهندسی ساختار و BOM'),
              content: SizedBox(
                width: 680,
                height: 580,
                child: ListView(
                  children: [
                    const Card(
                      color: Color(0xFFFFF5E5),
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'این الگو برای کمپرسور اسکرو عمومی است و با سازنده/مدل OEM تطبیق داده نشده. فقط زیرتجهیزهایی را انتخاب کنید که واقعاً مستقل و نصب‌شده هستند؛ قطعات BOM با وضعیت «نیازمند تأیید» ثبت می‌شوند.',
                          style: TextStyle(fontSize: 11, height: 1.7),
                        ),
                      ),
                    ),
                    const Text('۱) زیرتجهیزات واقعی دستگاه', style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    for (final item in subassemblies)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: selectedSubassemblies.contains(item['key'].toString()),
                        onChanged: (value) => setDialogState(() {
                          final key = item['key'].toString();
                          if (value == true) {
                            selectedSubassemblies.add(key);
                          } else {
                            selectedSubassemblies.remove(key);
                          }
                        }),
                        title: Text(item['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([
                          item['englishName'].toString(),
                          item['maintenancePackageAvailable'] == true
                              ? 'بسته PM مرجع موتور پس از تأیید نصب می‌شود؛ دستورکاری صادر نمی‌شود'
                              : 'بسته PM اختصاصی هنوز تعریف نشده است',
                        ].join(' • ')),
                      ),
                    const Divider(),
                    const Text('۲) قطعات و مواد پیشنهادی BOM', style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    for (final item in bomItems)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: selectedBomItems.contains(item['key'].toString()),
                        onChanged: (value) => setDialogState(() {
                          final key = item['key'].toString();
                          if (value == true) {
                            selectedBomItems.add(key);
                          } else {
                            selectedBomItems.remove(key);
                          }
                        }),
                        title: Text(item['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${item['englishName']} • واحد: ${item['unit']} • مقدار نصب‌شده: نامشخص',
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('انصراف'),
                ),
                FilledButton.icon(
                  onPressed: selectedSubassemblies.isEmpty && selectedBomItems.isEmpty
                      ? null
                      : () => Navigator.pop(dialogContext, {
                          'subassemblyKeys': selectedSubassemblies.toList(),
                          'bomItemCodes': selectedBomItems.toList(),
                        }),
                  icon: const Icon(Icons.playlist_add_check),
                  label: const Text('تأیید و ثبت گروهی'),
                ),
              ],
            ),
          ),
        ),
      );
      if (selection == null || !mounted) return;

      final selectedSubassemblyKeys =
          (selection['subassemblyKeys'] as List).cast<String>();
      final result = await api.applyAssetEngineeringProposal(
        _assetId,
        expectedParentVersion: (proposal['parentVersion'] as num).toInt(),
        confirmedSubassemblyKeys: selectedSubassemblyKeys,
        bomItemCodes: (selection['bomItemCodes'] as List).cast<String>(),
      );

      var maintenanceSummary = '';
      if (selectedSubassemblyKeys.contains('ELECTRIC-MOTOR')) {
        Map<String, dynamic>? motorAsset;
        for (final value in (result['selectedSubassemblies'] as List? ?? const [])) {
          final child = Map<String, dynamic>.from(value as Map);
          if (child['assetTypeCode'] == 'ELECTRIC-MOTOR') {
            motorAsset = child;
            break;
          }
        }
        if (motorAsset != null) {
          final motorId = motorAsset['id'].toString();
          try {
            final options = await api.getReferenceMaintenanceOptions(motorId);
            final activities = (options['activities'] as List? ?? const []);
            if (activities.isNotEmpty) {
              final maintenance = await api.installStandardMaintenanceForAsset(motorId);
              final plansCreated = (maintenance['plansCreated'] as num?)?.toInt() ?? 0;
              final formsCreated = (maintenance['formsCreated'] as num?)?.toInt() ?? 0;
              maintenanceSummary =
                  '؛ بسته PM مرجع موتور: $plansCreated فعالیت و $formsCreated قالب ثبت شد';
            } else {
              maintenanceSummary = '؛ برای موتور بسته PM مرجع موجود نبود';
            }
          } catch (error) {
            maintenanceSummary =
                '؛ زیرتجهیز و BOM ثبت شدند، اما نصب بسته PM موتور انجام نشد: ' +
                _errorText(error);
          }
        }
      }
      await _load();
      if (!mounted) return;

      final childCount = (result['createdSubassemblies'] as List? ?? const []).length;
      final bomCount = (result['createdBomItems'] as List? ?? const []).length;
      final skipped = (result['skippedExisting'] as num?)?.toInt() ?? 0;
      _message(
        '$childCount زیرتجهیز و $bomCount قلم BOM ثبت شد؛ $skipped مورد تکراری دوباره‌سازی نشد. '
        'مقادیر نصب‌شده و شماره OEM نامشخص، خالی و نیازمند تأیید باقی می‌مانند.' + maintenanceSummary,
      );
    } catch (error) {
      _message('تولید پیشنهاد مهندسی انجام نشد: ' + _errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
  Future<void> _addChildAsset() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AssetRegistryPage(
          initialAction: 'childAsset',
          initialParentAssetId: _assetId,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    if (mounted && created == true) {
      if (widget.returnToSetupOnTreeCreated) {
        Navigator.of(context).pop(true);
      } else {
        _message('درخت تجهیز به‌روزرسانی شد؛ زیرتجهیز جدید به والد انتخاب‌شده متصل شد.');
      }
    }
  }

  Widget _treeTab() {
    var root = widget.asset;
    final byId = {
      for (final asset in _assetRegistry) asset['id'].toString(): asset,
    };
    var parentId = root['parentAssetId']?.toString();
    final visited = <String>{_assetId};
    while (parentId != null && parentId.isNotEmpty && visited.add(parentId)) {
      final parent = byId[parentId];
      if (parent == null) break;
      root = parent;
      parentId = root['parentAssetId']?.toString();
    }
    final directChildren = _assetRegistry
        .where((item) => item['parentAssetId']?.toString() == _assetId)
        .toList(growable: false);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        EquipmentTreeActionCard(
          parentCode: widget.asset['code']?.toString() ?? '',
          parentName: widget.asset['name']?.toString() ?? '',
          directChildrenCount: directChildren.length,
          onAddChild: _loading || DemoApiSession.offlineReadOnlyMode
              ? null
              : _addChildAsset,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFDCE4E7)),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F4F5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_outlined,
                      color: Color(0xFF245965),
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'پیشنهاد مهندسی درخت و BOM',
                      style: TextStyle(
                        color: Color(0xFF172F3A),
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const Text(
                    'AI',
                    style: TextStyle(
                      color: Color(0xFF176B72),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'دابریا بر اساس نوع تجهیز و الگوهای مرجع، زیرمجموعه‌ها و قطعات اولیه را پیشنهاد می‌دهد. پیش از ثبت، سازگاری پیشنهاد را با مشخصات واقعی و مدارک سازنده بررسی کنید.',
                style: TextStyle(
                  fontSize: 10,
                  height: 1.7,
                  color: Color(0xFF687C84),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                      ? null
                      : _generateEngineeringProposal,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('تولید خودکار ساختار و BOM'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F7F8),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: const Color(0xFFDCE4E7)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.account_tree_outlined,
                color: Color(0xFF526D78),
                size: 17,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'درخت تجهیز، ارتباط فیزیکی والد و زیرتجهیز است؛ مثلاً کمپرسور ← الکتروموتور و فیلتر. برای تعریف ناحیه و خط تولید از «مکان عملکردی» و برای قطعات یدکی از «BOM قطعات» استفاده کنید. برای تکمیل این مرحله، حداقل یک زیرتجهیز واقعی ثبت کنید.',
                  style: TextStyle(
                    fontSize: 10,
                    height: 1.8,
                    color: Color(0xFF526D78),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (directChildren.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: const Color(0xFFE5D4AF)),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: Color(0xFFB97822),
                  size: 18,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'برای این تجهیز هنوز زیرتجهیزی ثبت نشده است. از دکمه بالا استفاده کنید؛ سایت و والد از قبل انتخاب می‌شوند.',
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.7,
                      color: Color(0xFF687C84),
                    ),
                  ),
                ),
              ],
            ),
          ),
        _assetNode(root, 0, <String>{}),
      ],
    );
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
                    length: 6,
                    initialIndex: widget.initialTabIndex.clamp(0, 5).toInt(),
                    child: Column(
                      children: [
                        const TabBar(
                          isScrollable: true,
                          labelColor: Color(0xFF0D7778),
                          unselectedLabelColor: Color(0xFF71858E),
                          tabs: [
                            Tab(text: 'برنامه‌های این تجهیز'),
                            Tab(text: 'درخت تجهیز'),
                            Tab(text: 'BOM قطعات'),
                            Tab(text: 'دستورکارها'),
                            Tab(text: 'فرم‌ها و سوابق'),
                            Tab(text: 'شناسنامه'),
                          ],
                        ),
                        Expanded(
                          child: TabBarView(
                            children: [
                              _plansTab(),
                              _treeTab(),
                              _bomTab(),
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

class _EquipmentTreeConnectorPainter extends CustomPainter {
  const _EquipmentTreeConnectorPainter({
    required this.isLast,
    required this.isRtl,
  });

  final bool isLast;
  final bool isRtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final line = Paint()
      ..color = const Color(0xFF83B5B7)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final trunkX = isRtl ? size.width - 6 : 6.0;
    final joinX = isRtl ? 0.0 : size.width;
    final middleY = size.height / 2;

    canvas.drawLine(
      Offset(trunkX, 0),
      Offset(trunkX, isLast ? middleY : size.height),
      line,
    );
    canvas.drawLine(Offset(trunkX, middleY), Offset(joinX, middleY), line);

    final dot = Paint()
      ..color = const Color(0xFF16877F)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(joinX, middleY), 3, dot);
  }

  @override
  bool shouldRepaint(covariant _EquipmentTreeConnectorPainter oldDelegate) =>
      oldDelegate.isLast != isLast || oldDelegate.isRtl != isRtl;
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
      // Keep clear writing space for field results on the printed checklist.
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
