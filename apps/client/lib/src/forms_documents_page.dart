import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'inspection_checklist_catalog.dart';
import 'inspection_form_logic.dart';
import 'overhaul_job_plan_catalog.dart';

class FormsDocumentsPage extends StatefulWidget {
  const FormsDocumentsPage({super.key});

  @override
  State<FormsDocumentsPage> createState() => _FormsDocumentsPageState();
}

class _FormsDocumentsPageState extends State<FormsDocumentsPage> {
  final _baseUrlController = TextEditingController(text: DemoApiSession.baseUrl);
  final _tokenController = TextEditingController(text: DemoApiSession.bearerToken);
  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _templates = [];
  List<Map<String, dynamic>> _submissions = [];
  List<Map<String, dynamic>> _sites = [];
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _assetTypes = [];
  List<Map<String, dynamic>> _orders = [];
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
      _baseUrlController.text = DemoApiSession.baseUrl;
      _tokenController.text = DemoApiSession.bearerToken;
    });
    await _load();
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() => _loading = true);
    try {
      final token = _tokenController.text.trim().isEmpty
          ? await requestDevelopmentToken(
              baseUrl: _baseUrlController.text,
              username: 'demo-admin',
              password: 'Demo-Only-2026!',
            )
          : _tokenController.text.trim();
      await DemoApiSession.configure(url: _baseUrlController.text, token: token);
      _api = DemoApiSession.client;
      _tokenController.text = token;
      await _load();
      _message('اتصال برقرار شد؛ قالب‌ها و سوابق دریافت شدند.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _load() async {
    DemoApiSession.beginReadCycle();
    final api = _api;
    if (api == null) return;
    if (mounted) setState(() => _loading = true);
    try {
      var syncSummary = const OfflineSyncSummary();
      try {
        syncSummary = await api.syncPendingOfflineOperations();
      } catch (_) {
        // Keep cached records visible when the secure outbox cannot be read.
      }
      final results = await Future.wait([
        api.listFormTemplates(),
        api.listFormSubmissions(),
        api.listSites(),
        api.listAssetRegistry(),
        api.listWorkOrders(),
      ]);

      var assetTypes = <Map<String, dynamic>>[];
      try {
        final families = await api.listAssetFamilies();
        final typeLists = await Future.wait(
          families.map(
            (family) => api.listAssetTypes(family['id'].toString()),
          ),
        );
        for (var index = 0; index < typeLists.length; index++) {
          assetTypes.addAll(typeLists[index].map(
            (type) => {...type, 'familyCode': families[index]['code']},
          ));
        }
      } catch (_) {
        // Asset-specific checklists remain safely blocked until types can be resolved.
      }

      if (!mounted) return;
      setState(() {
        _templates = results[0];
        _submissions = results[1];
        _sites = results[2];
        _assets = results[3];
        _assetTypes = assetTypes;
        _orders = results[4];
        _offlinePendingCount = syncSummary.pendingCount;
        _offlineBlockedCount = syncSummary.blockedCount;
      });
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createTemplate() async {
    final api = _api;
    if (api == null) return;
    final initialPreset = InspectionChecklistCatalog.byId('general');
    var selectedPresetId = initialPreset.id;
    var selectedOverhaulPlanId = OverhaulJobPlanCatalog.presets.first.id;
    final code = TextEditingController(text: initialPreset.code);
    final title = TextEditingController(text: initialPreset.title);
    final category = TextEditingController(text: 'inspection');
    final description = TextEditingController(text: initialPreset.description);
    final drafts = initialPreset.fields
        .map(_FormFieldDraft.fromDefinition)
        .toList();

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('طراحی قالب اجرایی نسخه‌دار'),
            content: SizedBox(
              width: (MediaQuery.sizeOf(dialogContext).width - 80)
                  .clamp(240.0, 640.0)
                  .toDouble(),
              height: (MediaQuery.sizeOf(dialogContext).height * .65)
                  .clamp(260.0, 600.0)
                  .toDouble(),
              child: ListView(
                children: [
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'کد قالب *',
                      hintText: 'مثلاً FM-MNT-001',
                    ),
                  ),
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'عنوان فرم *'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: category.text,
                    decoration: const InputDecoration(labelText: 'نوع فرم اجرایی'),
                    items: const [
                      DropdownMenuItem(value: 'inspection', child: Text('چک‌لیست بازرسی')),
                      DropdownMenuItem(value: 'maintenance', child: Text('فرم نگهداری پیشگیرانه')),
                      DropdownMenuItem(value: 'overhaul', child: Text('فرم تعمیرات اساسی / اورهال')),
                      DropdownMenuItem(value: 'safety', child: Text('ایمنی و مجوز کار')),
                      DropdownMenuItem(value: 'quality', child: Text('کنترل کیفیت')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setDialogState(() {
                        category.text = value;
                        for (final draft in drafts) {
                          draft.dispose();
                        }
                        drafts.clear();
                        if (value == 'overhaul') {
                          selectedPresetId = 'custom';
                          final plan = OverhaulJobPlanCatalog.byId(
                            selectedOverhaulPlanId,
                          );
                          code.text = plan.code;
                          title.text = plan.title;
                          description.text = plan.description;
                          drafts.addAll(
                            plan.fields.map(_FormFieldDraft.fromDefinition),
                          );
                        } else if (value == 'inspection') {
                          selectedPresetId = initialPreset.id;
                          code.text = initialPreset.code;
                          title.text = initialPreset.title;
                          description.text = initialPreset.description;
                          drafts.addAll(
                            initialPreset.fields.map(_FormFieldDraft.fromDefinition),
                          );
                        } else {
                          selectedPresetId = 'custom';
                          code.clear();
                          title.clear();
                          description.clear();
                        }
                      });
                    },
                  ),
                  TextField(
                    controller: description,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'هدف فرم و راهنمای ثبت گزارش',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedPresetId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الگوی مهندسی پیشنهادی',
                      helperText: 'الگوی تجهیز را انتخاب کنید؛ همه بندها و معیارها قابل ویرایش‌اند.',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: 'custom',
                        child: Text('طراحی از صفر'),
                      ),
                      ...InspectionChecklistCatalog.presets.map(
                        (preset) => DropdownMenuItem(
                          value: preset.id,
                          child: Text(preset.title),
                        ),
                      ),
                    ],
                    onChanged: category.text == 'inspection'
                        ? (value) {
                            if (value == null) return;
                            setDialogState(() {
                              for (final draft in drafts) {
                                draft.dispose();
                              }
                              drafts.clear();
                              selectedPresetId = value;
                              if (value == 'custom') {
                                code.clear();
                                title.clear();
                                description.clear();
                              } else {
                                final preset =
                                    InspectionChecklistCatalog.byId(value);
                                code.text = preset.code;
                                title.text = preset.title;
                                description.text = preset.description;
                                category.text = 'inspection';
                                drafts.addAll(
                                  preset.fields.map(
                                    _FormFieldDraft.fromDefinition,
                                  ),
                                );
                              }
                            });
                          }
                        : null,
                  ),
                  if (selectedPresetId != 'custom')
                    Builder(
                      builder: (context) {
                        final preset = InspectionChecklistCatalog.byId(
                          selectedPresetId,
                        );
                        final pointCount = preset.fields
                            .where((field) =>
                                field['responseStyle'] == 'inspection-state')
                            .length;
                        final measurementCount = preset.fields
                            .where((field) =>
                                field['responseStyle'] == 'measurement')
                            .length;
                        final criticalCount = preset.fields
                            .where((field) =>
                                field['responseStyle'] == 'inspection-state' &&
                                field['severity'] == 'critical')
                            .length;
                        const assetNames = <String, String>{
                          'SCREW-COMPRESSOR': 'کمپرسور اسکرو',
                          'RECIPROCATING-COMPRESSOR': 'کمپرسور پیستونی',
                          'CENTRIFUGAL-PUMP': 'پمپ سانتریفیوژ',
                          'ELECTRIC-MOTOR': 'الکتروموتور',
                          'GEARBOX': 'گیربکس صنعتی',
                          'INDUSTRIAL-FAN': 'فن صنعتی',
                          'AIR-DRYER': 'درایر هوای فشرده',
                          'AIR-RECEIVER': 'مخزن هوای فشرده',
                        };
                        final applicableTypes =
                            preset.applicableAssetTypeCodes.isEmpty
                                ? 'قابل استفاده برای همه خانواده‌های تجهیز'
                                : preset.applicableAssetTypeCodes
                                    .map((value) =>
                                        assetNames[value] ?? value)
                                    .join('، ');
                        Widget metric(
                          IconData icon,
                          String value,
                          Color color,
                        ) =>
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: .08),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: color.withValues(alpha: .16),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(icon, size: 14, color: color),
                                  const SizedBox(width: 5),
                                  Text(
                                    value,
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            );
                        return Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F6F6),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: const Color(0xFFDCE9E9),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.engineering_rounded,
                                    color: Color(0xFF16777A),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 7),
                                  const Expanded(
                                    child: Text(
                                      'خلاصه الگوی مهندسی انتخاب‌شده',
                                      style: TextStyle(
                                        color: Color(0xFF17434D),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    preset.code,
                                    style: const TextStyle(
                                      color: Color(0xFF65818A),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                preset.description,
                                style: const TextStyle(
                                  color: Color(0xFF526D78),
                                  fontSize: 10,
                                  height: 1.65,
                                ),
                              ),
                              const SizedBox(height: 9),
                              Wrap(
                                spacing: 7,
                                runSpacing: 7,
                                children: [
                                  metric(
                                    Icons.checklist_rounded,
                                    pointCount.toString() + ' قلم بازرسی',
                                    const Color(0xFF16836D),
                                  ),
                                  metric(
                                    Icons.speed_rounded,
                                    measurementCount.toString() + ' اندازه‌گیری',
                                    const Color(0xFF4779B9),
                                  ),
                                  metric(
                                    Icons.warning_amber_rounded,
                                    criticalCount.toString() + ' کنترل بحرانی',
                                    const Color(0xFFB95C52),
                                  ),
                                  metric(
                                    Icons.view_agenda_outlined,
                                    preset.groups.length.toString() + ' بخش',
                                    const Color(0xFF607D8B),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'تجهیزات مجاز: ' + applicableTypes,
                                style: const TextStyle(
                                  color: Color(0xFF496772),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  if (category.text == 'overhaul') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedOverhaulPlanId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'کتابخانه Job Plan اورهال',
                        helperText:
                            'الگوی نوع تجهیز را انتخاب کنید؛ مقادیر روغن، گشتاور و لقی باید برای مدل/سریال واقعی تأیید شوند.',
                      ),
                      items: OverhaulJobPlanCatalog.presets
                          .map((plan) => DropdownMenuItem<String>(
                                value: plan.id,
                                child: Text(plan.title),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          for (final draft in drafts) {
                            draft.dispose();
                          }
                          drafts.clear();
                          selectedOverhaulPlanId = value;
                          final plan = OverhaulJobPlanCatalog.byId(value);
                          code.text = plan.code;
                          title.text = plan.title;
                          description.text = plan.description;
                          drafts.addAll(
                            plan.fields.map(_FormFieldDraft.fromDefinition),
                          );
                        });
                      },
                    ),
                    Builder(
                      builder: (context) {
                        final plan =
                            OverhaulJobPlanCatalog.byId(selectedOverhaulPlanId);
                        return Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7E8),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: const Color(0xFFEED9AA)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'پیش‌نیازهای مهندسی پیش از صدور/شروع اورهال',
                                style: TextStyle(
                                  color: Color(0xFF815A21),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 6),
                              for (final requirement in plan.plannerRequirements)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.check_box_outline_blank,
                                          size: 15, color: Color(0xFF9B773C)),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          requirement,
                                          style: const TextStyle(
                                            color: Color(0xFF765A2D),
                                            fontSize: 10,
                                            height: 1.55,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 5),
                              const Text(
                                'تا تکمیل و تأیید این اطلاعات، هیچ مقدار روغن، گشتاور، فشار آزمون یا لقی را حدس نزنید.',
                                style: TextStyle(
                                  color: Color(0xFF9A4D32),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  const Divider(height: 28),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'فیلدهای فرم',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => setDialogState(
                          () => drafts.add(_FormFieldDraft()),
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('افزودن فیلد'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'هر فیلد هنگام ثبت گزارش اعتبارسنجی می‌شود. انتشار مجدد یک کد قالب، نسخهٔ جدید می‌سازد و گزارش‌های ثبت‌شده با نسخه قبلی را تغییر نمی‌دهد.',
                  ),
                  const SizedBox(height: 10),
                  for (var index = 0; index < drafts.length; index++)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text('فیلد ' + (index + 1).toString())),
                                IconButton(
                                  tooltip: 'حذف فیلد',
                                  onPressed: drafts.length <= 1
                                      ? null
                                      : () => setDialogState(() {
                                            drafts.removeAt(index).dispose();
                                          }),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                            TextField(
                              controller: drafts[index].code,
                              decoration: const InputDecoration(
                                labelText: 'شناسه انگلیسی *',
                                hintText: 'مثلاً measuredValue',
                              ),
                            ),
                            TextField(
                              controller: drafts[index].label,
                              decoration: const InputDecoration(
                                labelText: 'عنوان قابل نمایش *',
                                hintText: 'مثلاً مقدار اندازه‌گیری‌شده',
                              ),
                            ),
                            DropdownButtonFormField<String>(
                              initialValue: drafts[index].dataType,
                              decoration: const InputDecoration(labelText: 'نوع پاسخ'),
                              items: const [
                                DropdownMenuItem(value: 'text', child: Text('متن / شرح')),
                                DropdownMenuItem(value: 'decimal', child: Text('عدد اعشاری')),
                                DropdownMenuItem(value: 'integer', child: Text('عدد صحیح')),
                                DropdownMenuItem(value: 'boolean', child: Text('بله / خیر')),
                                DropdownMenuItem(value: 'date', child: Text('تاریخ')),
                                DropdownMenuItem(value: 'enum', child: Text('انتخاب از فهرست')),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setDialogState(() {
                                    if (!drafts[index].inspectionPoint || value == 'enum') {
                                      drafts[index].dataType = value;
                                      if (value != 'decimal' && value != 'integer') {
                                        drafts[index].measurement = false;
                                      }
                                    }
                                  });
                                }
                              },
                            ),
                            if (drafts[index].dataType == 'enum')
                              TextField(
                                controller: drafts[index].options,
                                decoration: const InputDecoration(
                                  labelText: 'گزینه‌ها با ویرگول جدا شوند *',
                                  hintText: 'مطلوب، نامطلوب، نیازمند بررسی',
                                ),
                              ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: drafts[index].inspectionPoint,
                              onChanged: (value) => setDialogState(() {
                                final draft = drafts[index];
                                draft.inspectionPoint = value ?? false;
                                if (draft.inspectionPoint) {
                                  draft.measurement = false;
                                  draft.dataType = 'enum';
                                  draft.required = true;
                                  draft.options.text =
                                      InspectionChecklistCatalog.inspectionStates.join('، ');
                                  draft.severity = 'major';
                                }
                              }),
                              title: const Text(
                                'این فیلد یک قلم بازرسی است (مطلوب / نامطلوب / قابل اعمال نیست)',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              controlAffinity: ListTileControlAffinity.leading,
                            ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: drafts[index].measurement,
                              onChanged: drafts[index].inspectionPoint
                                  ? null
                                  : (value) => setDialogState(() {
                                        final draft = drafts[index];
                                        draft.measurement = value ?? false;
                                        if (draft.measurement) {
                                          draft.dataType = 'decimal';
                                          draft.required = true;
                                          if (draft.unit.text.trim().isEmpty) {
                                            draft.unit.text = 'واحد مطابق ابزار';
                                          }
                                        }
                                      }),
                              title: const Text(
                                'این فیلد یک نقطه اندازه‌گیری است (ثبت مقدار واقعی و واحد)',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              controlAffinity: ListTileControlAffinity.leading,
                            ),
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: const Text('راهنمای مهندسی، معیار پذیرش و جزئیات'),
                              children: [
                                TextField(
                                  controller: drafts[index].section,
                                  decoration: const InputDecoration(
                                    labelText: 'بخش / گروه بازرسی',
                                    hintText: 'مثلاً روانکاری و فیلتراسیون',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].instruction,
                                  minLines: 2,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                    labelText: 'دستورالعمل انجام بازرسی',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].unit,
                                  decoration: const InputDecoration(
                                    labelText: 'واحد اندازه‌گیری (برای مقدار عددی)',
                                    hintText: 'bar، °C، A، mm/s، h',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].acceptanceCriteria,
                                  minLines: 2,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                    labelText: 'معیار پذیرش / مرجع فنی',
                                    hintText: 'حد مجاز سازنده یا استاندارد مصوب سایت',
                                  ),
                                ),
                                TextField(
                                  controller: drafts[index].placeholder,
                                  minLines: 1,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                    labelText: 'مثال/توضیح برای تکنسین هنگام ثبت مقدار',
                                    hintText: 'مثلاً: قرائت را با واحد bar و در شرایط پایدار وارد کنید.',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].guidePurpose,
                                  decoration: const InputDecoration(
                                    labelText: 'هدف فعالیت',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].executionSteps,
                                  minLines: 3,
                                  maxLines: 6,
                                  decoration: const InputDecoration(
                                    labelText: 'مراحل اجرای کار (هر مرحله در یک خط)',
                                    hintText: '۱) آماده‌سازی و ایمن‌سازی\\n۲) روش بازرسی/بازکردن\\n۳) کنترل نتیجه',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].recordingInstructions,
                                  minLines: 2,
                                  maxLines: 5,
                                  decoration: const InputDecoration(
                                    labelText: 'چه چیزی، کجا و با چه واحدی ثبت شود؟ (هر مورد در یک خط)',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].toolsRequired,
                                  minLines: 2,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                    labelText: 'ابزار و تجهیزات لازم (هر مورد در یک خط)',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].safetyPrecautions,
                                  minLines: 2,
                                  maxLines: 5,
                                  decoration: const InputDecoration(
                                    labelText: 'ایمنی، PPE، مجوز و LOTO (هر مورد در یک خط)',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].requiredEvidence,
                                  minLines: 2,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                    labelText: 'شواهد/عکس/مدرک موردنیاز (هر مورد در یک خط)',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].stopConditions,
                                  minLines: 2,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                    labelText: 'شرایط توقف و ارجاع (هر مورد در یک خط)',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: drafts[index].technicalReference,
                                  minLines: 2,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                    labelText: 'مرجع فنی / سازنده / شماره و بازنگری سند',
                                  ),
                                ),
                                if (drafts[index].inspectionPoint)
                                  DropdownButtonFormField<String>(
                                    initialValue: drafts[index].severity,
                                    decoration: const InputDecoration(
                                      labelText: 'شدت عدم‌انطباق',
                                    ),
                                    items: const [
                                      DropdownMenuItem(value: 'minor', child: Text('جزئی')),
                                      DropdownMenuItem(value: 'major', child: Text('مهم')),
                                      DropdownMenuItem(value: 'critical', child: Text('بحرانی')),
                                    ],
                                    onChanged: (value) {
                                      if (value != null) {
                                        setDialogState(
                                          () => drafts[index].severity = value,
                                        );
                                      }
                                    },
                                  ),
                              ],
                            ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: drafts[index].inspectionPoint ||
                                  drafts[index].required,
                              onChanged: drafts[index].inspectionPoint
                                  ? null
                                  : (value) => setDialogState(
                                        () => drafts[index].required =
                                            value ?? false,
                                      ),
                              title: Text(
                                drafts[index].inspectionPoint
                                    ? 'پاسخ به قلم بازرسی اجباری است'
                                    : 'تکمیل این فیلد الزامی است',
                              ),
                              controlAffinity: ListTileControlAffinity.leading,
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
                onPressed: () {
                  final documentCode = code.text.trim();
                  if (documentCode.isEmpty || title.text.trim().isEmpty) {
                    return;
                  }
                  if (!RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,39}$')
                      .hasMatch(documentCode)) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text('کد سند باید با حرف لاتین شروع شود و فقط حروف، عدد، خط تیره یا زیرخط داشته باشد.'),
                      ),
                    );
                    return;
                  }

                  final schemaFields = <Map<String, dynamic>>[];
                  final codes = <String>{};
                  String generatedFindingCode(String fieldCode) {
                    final prefix = fieldCode.length > 55
                        ? fieldCode.substring(0, 55)
                        : fieldCode;
                    return prefix + 'Finding';
                  }

                  for (final draft in drafts) {
                    final fieldCode = draft.code.text.trim();
                    final fieldLabel = draft.label.text.trim();
                    if (!RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,63}$')
                            .hasMatch(fieldCode) ||
                        fieldLabel.isEmpty ||
                        !codes.add(fieldCode.toLowerCase())) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('شناسه فیلدها باید لاتین، معتبر و غیرتکراری باشد و عنوان هر فیلد تکمیل شود.'),
                        ),
                      );
                      return;
                    }

                    final definition = <String, dynamic>{
                      'code': fieldCode,
                      'label': fieldLabel,
                      'dataType': draft.dataType,
                      'required': draft.required,
                    };
                    if (draft.dataType == 'enum') {
                      final options = draft.options.text
                          .split(RegExp(r'[,،]'))
                          .map((value) => value.trim())
                          .where((value) => value.isNotEmpty)
                          .toList();
                      if (options.isEmpty || options.toSet().length != options.length) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text('گزینه‌های فهرست انتخابی باید وارد و غیرتکراری باشند.'),
                          ),
                        );
                        return;
                      }
                      definition['options'] = options;
                    }

                    if (draft.section.text.trim().isNotEmpty) {
                      definition['section'] = draft.section.text.trim();
                    }
                    if (draft.instruction.text.trim().isNotEmpty) {
                      definition['instruction'] = draft.instruction.text.trim();
                    }
                    if (draft.unit.text.trim().isNotEmpty) {
                      definition['unit'] = draft.unit.text.trim();
                    }
                    if (draft.acceptanceCriteria.text.trim().isNotEmpty) {
                      definition['acceptanceCriteria'] =
                          draft.acceptanceCriteria.text.trim();
                    }
                    if (draft.placeholder.text.trim().isNotEmpty) {
                      definition['placeholder'] = draft.placeholder.text.trim();
                    }
                    final guide = <String, dynamic>{};
                    if (draft.guidePurpose.text.trim().isNotEmpty) {
                      guide['purpose'] = draft.guidePurpose.text.trim();
                    }
                    final steps = _FormFieldDraft._splitGuideLines(
                      draft.executionSteps.text,
                    );
                    final record = _FormFieldDraft._splitGuideLines(
                      draft.recordingInstructions.text,
                    );
                    final tools = _FormFieldDraft._splitGuideLines(
                      draft.toolsRequired.text,
                    );
                    final safety = _FormFieldDraft._splitGuideLines(
                      draft.safetyPrecautions.text,
                    );
                    final evidence = _FormFieldDraft._splitGuideLines(
                      draft.requiredEvidence.text,
                    );
                    final stop = _FormFieldDraft._splitGuideLines(
                      draft.stopConditions.text,
                    );
                    if (steps.isNotEmpty) guide['steps'] = steps;
                    if (record.isNotEmpty) guide['record'] = record;
                    if (tools.isNotEmpty) guide['tools'] = tools;
                    if (safety.isNotEmpty) guide['safety'] = safety;
                    if (evidence.isNotEmpty) guide['evidence'] = evidence;
                    if (stop.isNotEmpty) guide['stop'] = stop;
                    if (draft.technicalReference.text.trim().isNotEmpty) {
                      guide['reference'] = draft.technicalReference.text.trim();
                    }
                    if (guide.isNotEmpty) definition['executionGuide'] = guide;

                    if ((category.text == 'inspection' ||
                            category.text == 'overhaul') &&
                        (steps.isEmpty || record.isEmpty || safety.isEmpty)) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'هر فعالیت چک‌لیست/اورهال باید مراحل اجرا، روش ثبت نتیجه و نکات ایمنی داشته باشد.',
                          ),
                        ),
                      );
                      return;
                    }
                    if (draft.measurement) {
                      if (draft.dataType != 'decimal' && draft.dataType != 'integer') {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text('نقطه اندازه‌گیری باید عددی باشد.'),
                          ),
                        );
                        return;
                      }
                      if (draft.unit.text.trim().isEmpty ||
                          draft.instruction.text.trim().isEmpty ||
                          draft.acceptanceCriteria.text.trim().isEmpty) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text('برای اندازه‌گیری، واحد، روش انجام و معیار پذیرش را کامل کنید.'),
                          ),
                        );
                        return;
                      }
                      definition['responseStyle'] = 'measurement';
                    }

                    if (draft.inspectionPoint) {
                      const requiredStates =
                          InspectionChecklistCatalog.inspectionStates;
                      final options = (definition['options'] as List? ?? const [])
                          .map((value) => value.toString())
                          .toSet();
                      if (!requiredStates.every(options.contains)) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'قلم بازرسی باید سه پاسخ مطلوب، نامطلوب و قابل اعمال نیست داشته باشد.',
                            ),
                          ),
                        );
                        return;
                      }
                      definition['responseStyle'] = 'inspection-state';
                      definition['severity'] = draft.severity;
                      final noteCode = draft.noteField ??
                          generatedFindingCode(fieldCode);
                      definition['noteField'] = noteCode;
                      definition['noteRequiredFor'] =
                          const ['نامطلوب', 'قابل اعمال نیست'];
                    } else if (category.text == 'overhaul' &&
                        definition['dataType'] == 'enum') {
                      const requiredStatuses = [
                        'انجام نشد',
                        'متوقف شد',
                        'قابل اعمال نیست',
                      ];
                      final options = (definition['options'] as List? ?? const [])
                          .map((value) => value.toString())
                          .toSet();
                      if (!requiredStatuses.every(options.contains)) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'هر مرحله اورهال باید وضعیت انجام نشد، متوقف شد و قابل اعمال نیست را پشتیبانی کند.',
                            ),
                          ),
                        );
                        return;
                      }
                      definition['noteField'] =
                          generatedFindingCode(fieldCode);
                      definition['noteRequiredFor'] = requiredStatuses;
                    }
                    if (draft.conditionalOnField != null) {
                      definition['conditionalOnField'] =
                          draft.conditionalOnField;
                      if (draft.conditionalOnValues?.isNotEmpty == true) {
                        definition['conditionalOnValues'] =
                            draft.conditionalOnValues;
                      } else if (draft.conditionalOnValue != null) {
                        // Preserve the single-value contract for older templates.
                        definition['conditionalOnValue'] =
                            draft.conditionalOnValue;
                      }
                      definition['conditionalRequired'] =
                          draft.conditionalRequired;
                    }
                    schemaFields.add(definition);
                  }

                  for (final draft in drafts.where((item) =>
                      item.inspectionPoint ||
                      (category.text == 'overhaul' && item.dataType == 'enum'))) {
                    final fieldCode = draft.code.text.trim();
                    final isOverhaulStep =
                        category.text == 'overhaul' && !draft.inspectionPoint;
                    final requiredFor = isOverhaulStep
                        ? const ['انجام نشد', 'متوقف شد', 'قابل اعمال نیست']
                        : const ['نامطلوب', 'قابل اعمال نیست'];
                    final noteCode = draft.noteField ??
                        generatedFindingCode(fieldCode);
                    if (!codes.contains(noteCode.toLowerCase())) {
                      if (!RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,63}$')
                          .hasMatch(noteCode) ||
                          !codes.add(noteCode.toLowerCase())) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text('شناسه فیلد شرح عدم‌انطباق معتبر یا یکتا نیست.'),
                          ),
                        );
                        return;
                      }
                      schemaFields.add({
                        'code': noteCode,
                        'label': (isOverhaulStep
                                ? 'شرح عدم انجام / توقف / عدم کاربرد برای '
                                : 'شرح یافته / دلیل عدم کاربرد و اقدام پیشنهادی برای ') +
                            draft.label.text.trim(),
                        'dataType': 'text',
                        'required': false,
                        if (draft.section.text.trim().isNotEmpty)
                          'section': draft.section.text.trim(),
                        'instruction': isOverhaulStep
                            ? 'اگر مرحله انجام نشد، متوقف شد یا قابل اعمال نیست، علت دقیق، مرحله‌ای که کار تا آن انجام شده، وضعیت قطعات، ریسک باقی‌مانده، اقدام ایمن لازم و ارجاع/مجوز موردنیاز را ثبت کنید.'
                            : 'در حالت مردود، محل دقیق، وضعیت و گستره عیب، شرایط مشاهده، ریسک احتمالی و اقدام پیشنهادی را ثبت کنید؛ در حالت نامرتبط، علت فنی عدم کاربرد این آیتم را بنویسید.',
                        'executionGuide': {
                          'steps': [
                            'محل دقیق و نشانه عیب را توصیف کنید؛ از عبارت کلی استفاده نکنید.',
                            'شرایط کار تجهیز، شدت و گستره عیب و اثر احتمالی را ثبت کنید.',
                            'اقدام فوری ایمن و نیاز به دستورکار اصلاحی را مشخص کنید.',
                          ],
                          'record': [
                            'تگ و نقطه دقیق، تاریخ/زمان و شرایط بهره‌برداری.',
                            'مقدار واقعی و واحد در صورت وجود؛ علت نامرتبط بودن در صورت انتخاب آن نتیجه.',
                          ],
                          'evidence': ['عکس واضح و قابل ردیابی از محل عیب.'],
                          'safety': ['برای عکس‌برداری یا مشاهده، حفاظ یا اتصال را در وضعیت ناایمن باز نکنید.'],
                          'stop': ['در صورت خطر فوری، کار را متوقف و سرپرست/بهره‌بردار را مطلع کنید.'],
                          'reference': 'روش گزارش عدم انطباق و ارجاع دستورکار اصلاحی سایت.',
                        },
                        'conditionalOnField': fieldCode,
                        'conditionalOnValues': requiredFor,
                        'conditionalRequired': true,
                      });
                    }
                  }

                  final schema = <String, dynamic>{'fields': schemaFields};
                  if (category.text == 'overhaul') {
                    final plan =
                        OverhaulJobPlanCatalog.byId(selectedOverhaulPlanId);
                    schema['kind'] = 'overhaul-job-plan';
                    schema['groups'] = plan.groups;
                    schema['applicableAssetTypeCodes'] =
                        plan.applicableAssetTypeCodes;
                    schema['plannerRequirements'] = plan.plannerRequirements;
                    schema['safetyBoundary'] = plan.safetyBoundary;
                    schema['requiresEngineeringRelease'] = true;
                  } else if (selectedPresetId != 'custom') {
                    final preset = InspectionChecklistCatalog.byId(
                      selectedPresetId,
                    );
                    schema['kind'] = 'inspection-checklist';
                    schema['groups'] = preset.groups;
                    schema['applicableAssetTypeCodes'] =
                        preset.applicableAssetTypeCodes;
                  }

                  Navigator.pop(dialogContext, {
                    'code': documentCode.toUpperCase(),
                    'title': title.text.trim(),
                    'category': category.text,
                    'description': description.text.trim().isEmpty
                        ? null
                        : description.text.trim(),
                    'schema': schema,
                  });
                },
                child: const Text('انتشار نسخه ۱'),
              ),
            ],
          ),
        ),
      ),
    );

    code.dispose();
    title.dispose();
    category.dispose();
    description.dispose();
    for (final draft in drafts) {
      draft.dispose();
    }
    if (body == null || !mounted) return;

    setState(() => _loading = true);
    try {
      await api.createFormTemplate(body);
      await _load();
      _message('قالب اجرایی منتشر شد؛ نسخه قبلی برای حفظ سوابق غیرفعال شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fillTemplate(Map<String, dynamic> template) async {
    final api = _api;
    if (api == null) return;
    if (_sites.isEmpty) {
      _message('برای ثبت گزارش ابتدا باید سایت تعریف شود.');
      return;
    }
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormSubmissionDialog(
        template: template,
        sites: _sites,
        assets: _assets,
        assetTypes: _assetTypes,
        workOrders: _orders,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _loading = true);
    try {
      final submission = await api.createFormSubmission(result);
      await _load();
      if (submission['queuedOffline'] == true) {
        _message(_offlineBlockedCount > 0
            ? 'فرم روی دستگاه ذخیره شد؛ یک تعارض در صف نیازمند بررسی است.'
            : _offlinePendingCount > 0
                ? 'فرم روی دستگاه امن ذخیره شد؛ هنوز روی سرور ثبت نشده است.'
                : 'فرم ذخیره محلی و سپس همگام‌سازی شد.');
      } else {
        _message('گزارش ثبت شد و در سوابق قابل بازیابی است.');
      }
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSubmission(Map<String, dynamic> item) {
    final values = item['values'] as Map? ?? const {};
    final snapshot = item['schemaSnapshot'] as Map? ?? const {};
    final fields = (snapshot['fields'] as List? ?? const [])
        .map((field) => Map<String, dynamic>.from(field as Map))
        .toList();
    final labels = <String, String>{
      for (final field in fields)
        field['code'].toString(): field['label'].toString(),
    };
    final submittedAt = DateTime.tryParse(
      (item['submittedAtUtc'] ?? '').toString(),
    )?.toLocal();
    final dateText = submittedAt == null
        ? (item['submittedAtUtc'] ?? '—').toString()
        : submittedAt.year.toString() + '/' +
            submittedAt.month.toString().padLeft(2, '0') + '/' +
            submittedAt.day.toString().padLeft(2, '0') + '  ' +
            submittedAt.hour.toString().padLeft(2, '0') + ':' +
            submittedAt.minute.toString().padLeft(2, '0');

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'گزارش: ' + (item['templateTitle'] ?? 'گزارش ثبت‌شده').toString(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'کد قالب: ' + item['templateCode'].toString() +
                      '  •  نسخه: ' + item['templateVersion'].toString(),
                ),
                const SizedBox(height: 5),
                Text('زمان ثبت: ' + dateText),
                const SizedBox(height: 5),
                Text('سایت: ' + _relatedName(_sites, item['siteId'])),
                Text('تجهیز: ' + _relatedName(_assets, item['assetId'])),
                Text('دستورکار: ' + _relatedName(_orders, item['workOrderId'])),
                const Divider(height: 24),
                const Text(
                  'نتایج ثبت‌شده',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                for (final entry in values.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F8F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            labels[entry.key.toString()] ?? entry.key.toString(),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF607780),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            _submissionValueText(entry.value),
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF213F4A),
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
        actions: [
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _PrintableFormPage(
                    item: item,
                    sites: _sites,
                    assets: _assets,
                    workOrders: _orders,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.print_outlined),
            label: const Text('چاپ گزارش A4 / PDF'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }

  String _errorText(Object error) =>
      error is ApiException ? error.message : error.toString();

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Widget _inspectionOverviewCard() {
    var pointCount = 0;
    var measurementCount = 0;
    var criticalCount = 0;
    for (final template in _templates) {
      final schema = template['schema'] as Map? ?? const {};
      final fields = schema['fields'] as List? ?? const [];
      for (final raw in fields) {
        if (raw is! Map) continue;
        if (raw['responseStyle'] == 'inspection-state') {
          pointCount++;
          if (raw['severity'] == 'critical') criticalCount++;
        }
        if (raw['responseStyle'] == 'measurement') measurementCount++;
      }
    }

    Widget metric(String value, String label, IconData icon) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: Colors.white.withValues(alpha: .13)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: const Color(0xFF9BE5D8)),
              const SizedBox(width: 6),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFD6E8E8),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF123441), Color(0xFF0F7778)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1C123441),
            blurRadius: 22,
            offset: Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.fact_check_rounded,
                  color: Color(0xFFA5E6DA),
                  size: 24,
                ),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مرکز کنترل بازرسی و فرم‌های اجرایی',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'چک‌لیست مهندسی، اندازه‌گیری، عدم‌انطباق و سوابق نسخه‌دار',
                      style: TextStyle(
                        color: Color(0xFFD0E4E4),
                        fontSize: 10,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              metric(_templates.length.toString(), 'قالب فعال', Icons.library_books_outlined),
              metric(pointCount.toString(), 'قلم بازرسی', Icons.checklist_rounded),
              metric(measurementCount.toString(), 'فیلد اندازه‌گیری', Icons.speed_rounded),
              metric(criticalCount.toString(), 'کنترل بحرانی', Icons.warning_amber_rounded),
            ],
          ),
          const SizedBox(height: 13),
          const Text(
            'هر قلم بازرسی دستورالعمل، معیار پذیرش و سطح اهمیت دارد؛ رد شدن یک قلم بدون ثبت یافته و اقدام پیشنهادی قابل ثبت نیست.',
            style: TextStyle(
              color: Color(0xFFE1EEEE),
              fontSize: 11,
              height: 1.7,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('قالب‌های اجرایی و گزارش‌های ثبت‌شده'),
            actions: [
              if (_api != null)
                IconButton(
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'بازخوانی',
                ),
            ],
          ),
          floatingActionButton: _api == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: _loading ? null : _createTemplate,
                  icon: const Icon(Icons.post_add),
                  label: const Text('قالب جدید'),
                ),
          body: SafeArea(
            child: Column(
              children: [
                if (_api == null) _connectionPanel(),
                if (_loading) const LinearProgressIndicator(),
              if (DemoApiSession.offlineReadOnlyMode) _offlineCacheBanner(),
              if (_offlinePendingCount > 0 || _offlineBlockedCount > 0)
                _offlineOutboxBanner(),
                Expanded(
                  child: _api == null
                      ? const Center(
                          child: Text('برای مدیریت فرم‌ها به سرویس دمو متصل شوید.'),
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                            children: [
                              _inspectionOverviewCard(),
                              const SizedBox(height: 14),
                              Text(
                                'قالب‌های آماده ثبت گزارش (' + _templates.length.toString() + ')',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              if (_templates.isEmpty)
                                const Card(
                                  child: Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text('هنوز قالب اجرایی منتشر نشده است. ابتدا قالبی برای بازدید، سرویس، تعمیرات یا ایمنی بسازید.'),
                                  ),
                                ),
                              ..._templates.map(_templateCard),
                              const SizedBox(height: 20),
                              Text(
                                'گزارش‌های ثبت‌شده (' + _submissions.length.toString() + ')',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              if (_submissions.isEmpty)
                                const Card(
                                  child: Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text('هنوز گزارشی ثبت نشده است. پس از انتخاب یک قالب و ثبت نتیجه کار، گزارش اینجا نگهداری می‌شود.'),
                                  ),
                                ),
                              ..._submissions.map(_submissionCard),
                              const SizedBox(height: 12),
                              const Text(
                                'هر گزارش، نسخه قالبی را که با آن ثبت شده حفظ می‌کند؛ ویرایش یا انتشار نسخه جدید، گزارش‌های قبلی را تغییر نمی‌دهد.',
                                textAlign: TextAlign.center,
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

  String _formCategoryLabel(Object? category) {
    switch (category?.toString()) {
      case 'operation':
        return 'بازدید اپراتوری';
      case 'inspection':
        return 'بازرسی';
      case 'maintenance':
        return 'نگهداری و سرویس';
      case 'overhaul':
        return 'تعمیرات اساسی';
      case 'safety':
        return 'ایمنی';
      case 'statutory-inspection':
        return 'بازرسی تخصصی / قانونی';
      case 'quality':
        return 'کنترل کیفیت';
      default:
        return 'فرم اجرایی';
    }
  }

  String _submissionActionLabel(Object? category) {
    switch (category?.toString()) {
      case 'operation':
        return 'ثبت نتیجه بازدید';
      case 'inspection':
        return 'ثبت نتیجه بازرسی';
      case 'maintenance':
        return 'ثبت گزارش سرویس';
      case 'overhaul':
        return 'ثبت گزارش اورهال';
      case 'safety':
        return 'ثبت نتیجه ایمنی';
      case 'statutory-inspection':
        return 'ثبت گزارش بازرس ذی‌صلاح';
      case 'quality':
        return 'ثبت نتیجه کنترل کیفیت';
      default:
        return 'ثبت گزارش اجرایی';
    }
  }

  String _submissionValueText(Object? value) {
    if (value == null) return '—';
    if (value is bool) return value ? 'بله' : 'خیر';
    if (value is List) return value.map((item) => item.toString()).join('، ');
    if (value is Map) return const JsonEncoder.withIndent('  ').convert(value);
    final text = value.toString().trim();
    return text.isEmpty ? '—' : text;
  }

  String _relatedName(List<Map<String, dynamic>> records, Object? id) {
    if (id == null || id.toString().isEmpty) return 'متصل نشده';
    for (final record in records) {
      if (record['id'].toString() == id.toString()) {
        return (record['name'] ?? record['title'] ?? record['code'] ?? id).toString();
      }
    }
    return id.toString();
  }

  String _assetTypeDisplayLabel(Object? value) {
    switch (value?.toString().trim().toUpperCase()) {
      case 'SCREW-COMPRESSOR':
        return 'کمپرسور اسکرو';
      case 'RECIPROCATING-COMPRESSOR':
        return 'کمپرسور پیستونی';
      case 'CENTRIFUGAL-COMPRESSOR':
        return 'کمپرسور سانتریفیوژ';
      case 'CENTRIFUGAL-PUMP':
        return 'پمپ سانتریفیوژ';
      case 'ELECTRIC-MOTOR':
        return 'الکتروموتور';
      case 'GEARBOX':
        return 'گیربکس صنعتی';
      case 'INDUSTRIAL-FAN':
        return 'فن صنعتی';
      case 'AIR-DRYER':
        return 'درایر هوا';
      case 'AIR-RECEIVER':
        return 'مخزن هوای فشرده';
      case 'LINE-FILTER':
        return 'فیلتر خط هوای فشرده';
      case 'STEAM-BOILER':
        return 'دیگ بخار';
      case 'CHILLER':
        return 'چیلر';
      case 'COOLING-TOWER':
        return 'برج خنک‌کننده';
      case 'HEAT-EXCHANGER':
        return 'مبدل حرارتی';
      case 'POWER-TRANSFORMER':
        return 'ترانسفورماتور قدرت';
      case 'DIESEL-GENERATOR':
        return 'دیزل ژنراتور';
      case 'MV-LV-SWITCHGEAR':
        return 'تابلو برق فشار متوسط/ضعیف';
      case 'UPS':
        return 'یوپی‌اس';
      case 'FIRE-PUMP':
        return 'پمپ آتش‌نشانی';
      case 'FIRE-EXTINGUISHER':
        return 'کپسول آتش‌نشانی';
      case 'GAS-DETECTOR':
        return 'دتکتور گاز';
      case 'OVERHEAD-CRANE':
        return 'جرثقیل سقفی';
      case 'INDUSTRIAL-ELEVATOR':
        return 'آسانسور صنعتی';
      case 'PRESSURE-VESSEL':
        return 'مخزن تحت فشار';
      case 'WATER-TREATMENT-UNIT':
        return 'واحد تصفیه آب';
      default:
        return (value ?? 'تجهیز').toString();
    }
  }

  Color _formCategoryColor(Object? category) {
    switch (category?.toString()) {
      case 'maintenance':
        return const Color(0xFF4779B9);
      case 'overhaul':
        return const Color(0xFFB95C52);
      case 'safety':
        return const Color(0xFFD18B32);
      case 'quality':
        return const Color(0xFF528A69);
      default:
        return const Color(0xFF7864A8);
    }
  }

  IconData _formCategoryIcon(Object? category) {
    switch (category?.toString()) {
      case 'maintenance':
        return Icons.handyman_rounded;
      case 'overhaul':
        return Icons.construction_rounded;
      case 'safety':
        return Icons.health_and_safety_rounded;
      case 'quality':
        return Icons.verified_rounded;
      default:
        return Icons.fact_check_rounded;
    }
  }

  Widget _templateMetric(String label, IconData icon, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: .17)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );

  Widget _templateCard(Map<String, dynamic> template) {
    final schema = template['schema'] as Map? ?? const {};
    final fields = schema['fields'] as List? ?? const [];
    final points = fields.where(
      (field) => field is Map && field['responseStyle'] == 'inspection-state',
    ).length;
    final measurements = fields.where(
      (field) => field is Map && field['responseStyle'] == 'measurement',
    ).length;
    final criticalPoints = fields.where(
      (field) => field is Map &&
          field['responseStyle'] == 'inspection-state' &&
          field['severity'] == 'critical',
    ).length;
    final groups = schema['groups'] as List? ?? const [];
    final applicableTypes =
        schema['applicableAssetTypeCodes'] as List? ?? const [];
    final accent = _formCategoryColor(template['category']);
    return Card(
      color: Colors.white,
      elevation: .7,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
        side: const BorderSide(color: Color(0xFFE5ECF0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .11),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(_formCategoryIcon(template['category']), color: accent),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    (template['title'] ?? '').toString(),
                    style: const TextStyle(
                      color: Color(0xFF214653),
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'v' + template['version'].toString(),
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              template['code'].toString() + '  •  ' + _formCategoryLabel(template['category']),
              style: const TextStyle(color: Color(0xFF82949D), fontSize: 10),
            ),
            if ((template['description'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                template['description'].toString(),
                style: const TextStyle(
                  color: Color(0xFF526D78),
                  fontSize: 11,
                  height: 1.65,
                ),
              ),
            ],
            const SizedBox(height: 5),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                if (points > 0) _templateMetric(points.toString() + ' قلم بازرسی', Icons.checklist_rounded, accent),
                if (measurements > 0) _templateMetric(measurements.toString() + ' اندازه‌گیری', Icons.speed_rounded, const Color(0xFF4779B9)),
                if (criticalPoints > 0) _templateMetric(criticalPoints.toString() + ' کنترل بحرانی', Icons.warning_amber_rounded, const Color(0xFFB95C52)),
                if (groups.isNotEmpty) _templateMetric(groups.length.toString() + ' بخش', Icons.view_agenda_outlined, const Color(0xFF607D8B)),
                _templateMetric(
                  applicableTypes.isEmpty
                      ? 'قالب عمومی'
                      : 'ویژه: ' +
                          applicableTypes
                              .map(_assetTypeDisplayLabel)
                              .join('، '),
                  Icons.precision_manufacturing_outlined,
                  const Color(0xFF607D8B),
                ),
                if (points == 0 && measurements == 0)
                  _templateMetric(fields.length.toString() + ' فیلد', Icons.article_outlined, accent),
              ],
            ),
            const SizedBox(height: 11),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _loading ? null : () => _fillTemplate(template),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: Text(_submissionActionLabel(template['category'])),
                ),
                OutlinedButton.icon(
                  onPressed: _loading ? null : () => _printBlankChecklist(template),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('چاپ چک‌لیست خالی A4'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _printBlankChecklist(Map<String, dynamic> template) {
    final blankItem = <String, dynamic>{
      'id': 'BLANK-' + template['code'].toString(),
      'templateTitle': template['title'],
      'templateCode': template['code'],
      'templateVersion': template['version'],
      'submittedAtUtc': null,
      'submittedByUserId': null,
      'siteId': null,
      'assetId': null,
      'workOrderId': null,
      'values': <String, dynamic>{},
      'schemaSnapshot': template['schema'] as Map? ?? const {},
      'isBlankChecklist': true,
    };
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _PrintableFormPage(
          item: blankItem,
          sites: _sites,
          assets: _assets,
          workOrders: _orders,
        ),
      ),
    );
  }

  String _formatSubmissionDate(Object? value) {
    final date = DateTime.tryParse((value ?? '').toString())?.toLocal();
    if (date == null) return (value ?? '—').toString();
    String two(int part) => part.toString().padLeft(2, '0');
    return date.year.toString() + '/' + two(date.month) + '/' +
        two(date.day) + '  ' + two(date.hour) + ':' + two(date.minute);
  }

  Widget _submissionCard(Map<String, dynamic> item) {
    final assetName = _relatedName(_assets, item['assetId']);
    final orderNumber = _relatedName(_orders, item['workOrderId']);
    final contextLabel = [
      if (item['assetId'] != null) 'تجهیز: ' + assetName,
      if (item['workOrderId'] != null) 'دستورکار: ' + orderNumber,
    ].join(' • ');
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.fact_check_outlined)),
        title: Text((item['templateTitle'] ?? '').toString()),
        subtitle: Text(
          item['templateCode'].toString() +
              '  •  نسخه ' +
              item['templateVersion'].toString() +
              '  •  ' +
              _formatSubmissionDate(item['submittedAtUtc']) +
              (contextLabel.isEmpty ? '' : '\n' + contextLabel),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => _showSubmission(item),
      ),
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
        color: const Color(0xFFFFF4DE),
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
        color: Color(0xFFFFF3CD),
        child: ListTile(
          dense: true,
          leading: Icon(Icons.cloud_off_outlined, color: Color(0xFF795B00)),
          title: Text('حالت آفلاین — داده‌های آخرین همگام‌سازی نمایش داده می‌شوند.'),
          subtitle: Text('مشاهده مجاز است؛ ثبت و تغییر اطلاعات تا اتصال مجدد انجام نمی‌شود.'),
        ),
      );

  Widget _connectionPanel() => Card(
        margin: const EdgeInsets.all(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('اتصال به سرور دمو'),
              const SizedBox(height: 8),
              TextField(
                controller: _baseUrlController,
                decoration: const InputDecoration(labelText: 'آدرس سرویس API'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _tokenController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'توکن (برای ورود خودکار خالی بگذارید)',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loading ? null : _connect,
                child: const Text('ورود دمو و دریافت قالب‌ها و سوابق'),
              ),
            ],
          ),
        ),
      );
}

class _PrintableFormPage extends StatefulWidget {
  const _PrintableFormPage({
    required this.item,
    required this.sites,
    required this.assets,
    required this.workOrders,
  });

  final Map<String, dynamic> item;
  final List<Map<String, dynamic>> sites;
  final List<Map<String, dynamic>> assets;
  final List<Map<String, dynamic>> workOrders;

  @override
  State<_PrintableFormPage> createState() => _PrintableFormPageState();
}

class _PrintableFormPageState extends State<_PrintableFormPage> {
  static const _companyPreferenceKey = 'ifcmms.print.companyName';
  static const double _pageWidth = 794;
  static const double _pageHeight = 1123;

  final _companyController = TextEditingController();
  final _pageController = PageController();
  List<List<Map<String, dynamic>>> _pages = [];
  List<GlobalKey> _pageKeys = [];
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _preparePages();
    _loadCompanyName();
    _companyController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _companyController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _preparePages() {
    final values = widget.item['values'] as Map? ?? const {};
    final snapshot = widget.item['schemaSnapshot'] as Map? ?? const {};
    final rawFields = snapshot['fields'] as List? ?? const [];
    final fields = rawFields
        .map((field) => Map<String, dynamic>.from(field as Map))
        .toList();

    if (fields.isEmpty) {
      for (final entry in values.entries) {
        fields.add({'code': entry.key.toString(), 'label': entry.key.toString()});
      }
    }

    _pages = [];
    // Technical instructions and acceptance criteria need room on paper.
    const firstPageCapacity = 8;
    const nextPageCapacity = 8;
    var start = 0;
    while (start < fields.length) {
      final capacity = _pages.isEmpty ? firstPageCapacity : nextPageCapacity;
      final end = (start + capacity).clamp(0, fields.length);
      _pages.add(fields.sublist(start, end));
      start = end;
    }
    if (_pages.isEmpty) _pages.add([]);
    _pageKeys = List.generate(_pages.length, (_) => GlobalKey());
  }

  Future<void> _loadCompanyName() async {
    try {
      final preferences = SharedPreferencesAsync();
      final saved = await preferences.getString(_companyPreferenceKey);
      if (!mounted || saved == null || saved.trim().isEmpty) return;
      _companyController.text = saved;
    } catch (_) {
      // Printing stays available even when platform preferences are unavailable.
    }
  }

  String _lookupName(
    List<Map<String, dynamic>> records,
    Object? id,
  ) {
    if (id == null) return 'ثبت نشده';
    for (final item in records) {
      if (item['id'].toString() == id.toString()) {
        return (item['name'] ?? item['title'] ?? id).toString();
      }
    }
    return id.toString();
  }

  String _valueText(Object? value) {
    if (value == null) return '—';
    if (value is bool) return value ? 'بله' : 'خیر';
    if (value is List) return value.map((item) => item.toString()).join('، ');
    if (value is Map) return const JsonEncoder.withIndent('  ').convert(value);
    final text = value.toString().trim();
    return text.isEmpty ? '—' : text;
  }

  String _submittedAt() {
    final raw = widget.item['submittedAtUtc']?.toString();
    if (raw == null) return '—';
    final date = DateTime.tryParse(raw)?.toLocal();
    if (date == null) return raw;
    String two(int value) => value.toString().padLeft(2, '0');
    return date.year.toString() + '/' + two(date.month) + '/' +
        two(date.day) + '  ' + two(date.hour) + ':' + two(date.minute);
  }

  Future<void> _printPdf() async {
    if (_printing) return;
    setState(() => _printing = true);
    try {
      final companyName = _companyController.text.trim();
      if (companyName.isNotEmpty) {
        await SharedPreferencesAsync().setString(
          _companyPreferenceKey,
          companyName,
        );
      }

      final document = pw.Document();
      for (var index = 0; index < _pages.length; index++) {
        if (_pageController.hasClients) _pageController.jumpToPage(index);
        await WidgetsBinding.instance.endOfFrame;
        final boundaryContext = _pageKeys[index].currentContext;
        final renderObject = boundaryContext?.findRenderObject();
        if (renderObject is! RenderRepaintBoundary) {
          throw StateError('صفحه چاپ برای تبدیل به PDF آماده نیست.');
        }

        final image = await renderObject.toImage(pixelRatio: 3);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data == null) throw StateError('تصویر صفحه چاپ قابل تولید نیست.');
        final memoryImage = pw.MemoryImage(data.buffer.asUint8List());
        document.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Center(
              child: pw.Image(memoryImage, fit: pw.BoxFit.contain),
            ),
          ),
        );
      }

      final documentCode = widget.item['templateCode'].toString();
      final reference = widget.item['id'].toString();
      await Printing.layoutPdf(
        name: 'DABERIA-' + documentCode + '-' + reference + '.pdf',
        format: PdfPageFormat.a4,
        onLayout: (_) async => document.save(),
      );
      if (_pageController.hasClients) _pageController.jumpToPage(0);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ساخت فایل چاپی ناموفق بود: ' + error.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Widget _metaCell(String label, String value) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.black87,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );

  Widget _fieldRow(Map<String, dynamic> field, int rowIndex) {
    final values = widget.item['values'] as Map? ?? const {};
    final code = field['code'].toString();
    final label = (field['label'] ?? code).toString();
    final instruction = field['instruction']?.toString().trim() ?? '';
    final criteria = field['acceptanceCriteria']?.toString().trim() ?? '';
    final unit = field['unit']?.toString().trim() ?? '';
    final isBlank = widget.item['isBlankChecklist'] == true;
    final isInspectionPoint = field['responseStyle'] == 'inspection-state';
    final isMeasurement = field['responseStyle'] == 'measurement';
    final isFinding = field['conditionalOnField'] != null;
    final hasResult = values.containsKey(code) && values[code] != null;
    final result = hasResult
        ? (isInspectionPoint
            ? InspectionFormLogic.inspectionStateLabel(values[code])
            : _valueText(values[code]))
        : '';

    Widget detail(String prefix, String text) => Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(
            prefix + text,
            style: const TextStyle(
              fontSize: 8.5,
              color: Color(0xFF536B74),
              height: 1.35,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        );

    String responseText() {
      if (!isBlank && hasResult) {
        return result + (isMeasurement && unit.isNotEmpty ? ' ' + unit : '');
      }
      if (isInspectionPoint) {
        return '□ قبول    □ مردود    □ نامرتبط';
      }
      if (isMeasurement) {
        return '________________  ' + unit;
      }
      if (isFinding) {
        return 'شرح یافته / اقدام: __________________________';
      }
      return '________________________________________';
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 76),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: rowIndex.isEven ? const Color(0xFFF7F8FA) : Colors.white,
        border: Border.all(color: const Color(0xFFCCD2D8), width: 0.6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Colors.black87,
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (instruction.isNotEmpty) detail('روش انجام: ', instruction),
                if (criteria.isNotEmpty) detail('معیار پذیرش: ', criteria),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              alignment: Alignment.centerRight,
              padding: const EdgeInsetsDirectional.only(start: 9),
              decoration: const BoxDecoration(
                border: BorderDirectional(
                  start: BorderSide(color: Color(0xFFD8E0E4)),
                ),
              ),
              child: Text(
                responseText(),
                style: TextStyle(
                  fontSize: isInspectionPoint ? 9 : 10,
                  color: isBlank ? const Color(0xFF526D78) : Colors.black87,
                  fontWeight: isBlank ? FontWeight.w600 : FontWeight.w800,
                  height: 1.5,
                ),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _signatureBox(String title) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 52),
              const Divider(color: Colors.black54),
              const Text(
                'نام، امضا و تاریخ',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 9, color: Colors.black54),
              ),
            ],
          ),
        ),
      );

  Widget _printPage(int index) {
    final item = widget.item;
    final pageFields = _pages[index];
    final pageCount = _pages.length;
    final isBlank = item['isBlankChecklist'] == true;
    final siteName = isBlank
        ? '________________________'
        : _lookupName(widget.sites, item['siteId']);
    final assetName = isBlank
        ? '________________________'
        : _lookupName(widget.assets, item['assetId']);
    final workOrderName = isBlank
        ? '________________________'
        : _lookupName(widget.workOrders, item['workOrderId']);
    final registrationDate = isBlank ? '____/____/____   __:__' : _submittedAt();

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(42, 40, 42, 34),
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
                    Text(
                      _companyController.text.trim().isEmpty
                          ? 'نام شرکت / کارخانه'
                          : _companyController.text.trim(),
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'سیستم مدیریت نگهداری و تعمیرات تأسیسات',
                      style: TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'نسخه کنترل‌شده فرم ثبت‌شده',
                      style: TextStyle(fontSize: 10, color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Container(
                width: 180,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.black54),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'کد سند: ' + item['templateCode'].toString(),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 5),
                    Text('نسخه: ' + item['templateVersion'].toString(), style: const TextStyle(fontSize: 11)),
                    Text(
                      'صفحه ' + (index + 1).toString() + ' از ' + pageCount.toString(),
                      style: const TextStyle(fontSize: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: Colors.black, thickness: 1.4),
          const SizedBox(height: 9),
          Text(
            item['templateTitle']?.toString() ?? 'فرم نگهداری و بازرسی',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF9AA3AC)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    _metaCell('سایت / کارخانه', siteName),
                    _metaCell('تجهیز', assetName),
                  ],
                ),
                const Divider(height: 1, color: Color(0xFFCCD2D8)),
                Row(
                  children: [
                    _metaCell('دستورکار', workOrderName),
                    _metaCell(isBlank ? 'تاریخ تکمیل' : 'تاریخ ثبت', registrationDate),
                  ],
                ),
                const Divider(height: 1, color: Color(0xFFCCD2D8)),
                Row(
                  children: [
                    _metaCell(
                      'نوع سند',
                      item['isBlankChecklist'] == true
                          ? 'چک‌لیست خالی برای تکمیل دستی'
                          : 'گزارش ثبت‌شده',
                    ),
                    _metaCell(
                      item['isBlankChecklist'] == true
                          ? 'کد / نسخه'
                          : 'شناسه سابقه',
                      item['isBlankChecklist'] == true
                          ? item['templateCode'].toString() +
                              ' / v' +
                              item['templateVersion'].toString()
                          : item['id'].toString(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            widget.item['isBlankChecklist'] == true
                ? (index == 0
                    ? 'قلم‌های بازرسی و محل ثبت پاسخ'
                    : 'ادامه قلم‌های بازرسی و محل ثبت پاسخ')
                : (index == 0
                    ? 'نتایج و مقادیر ثبت‌شده'
                    : 'ادامه نتایج و مقادیر ثبت‌شده'),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 6),
          for (var row = 0; row < pageFields.length; row++)
            _fieldRow(pageFields[row], row),
          const Spacer(),
          const Divider(color: Colors.black54),
          const SizedBox(height: 8),
          const Text(
            'تأیید و مسئولیت‌ها',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _signatureBox('اجرا / تکمیل‌کننده'),
              _signatureBox('بازبین فنی'),
              _signatureBox('تأییدکننده مسئول'),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(color: Colors.black54),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'سوابق و تغییرات مطابق نسخه ثبت‌شده در سامانه نگهداری می‌شود.',
                  style: TextStyle(fontSize: 9, color: Colors.black54),
                ),
              ),
              Text(
                'شماره سند: ' + item['templateCode'].toString() +
                    '  |  نسخه ' + item['templateVersion'].toString(),
                style: const TextStyle(fontSize: 9, color: Colors.black54),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('پیش‌نمایش و چاپ فرم A4'),
          ),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: TextField(
                    controller: _companyController,
                    decoration: const InputDecoration(
                      labelText: 'نام شرکت / کارخانه در سربرگ',
                      prefixIcon: Icon(Icons.factory_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _pages.length,
                    itemBuilder: (context, index) => Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: RepaintBoundary(
                          key: _pageKeys[index],
                          child: SizedBox(
                            width: _pageWidth,
                            height: _pageHeight,
                            child: _printPage(index),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _printing ? null : _printPdf,
                      icon: _printing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.print),
                      label: Text(
                        _printing ? 'در حال آماده‌سازی PDF...' : 'چاپ / ذخیره PDF',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class FormSubmissionDialog extends StatefulWidget {
  const FormSubmissionDialog({
    required this.template,
    required this.sites,
    required this.assets,
    required this.assetTypes,
    required this.workOrders,
    this.initialSiteId,
    this.initialAssetId,
    this.initialWorkOrderId,
    this.lockContext = false,
  });

  final Map<String, dynamic> template;
  final List<Map<String, dynamic>> sites;
  final List<Map<String, dynamic>> assets;
  final List<Map<String, dynamic>> assetTypes;
  final List<Map<String, dynamic>> workOrders;
  final String? initialSiteId;
  final String? initialAssetId;
  final String? initialWorkOrderId;
  final bool lockContext;

  @override
  State<FormSubmissionDialog> createState() => _FormSubmissionDialogState();
}

class _FormSubmissionDialogState extends State<FormSubmissionDialog> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, dynamic> _values = {};
  String _fieldFilter = 'all';
  late String _siteId;
  String? _assetId;
  String? _workOrderId;

  Map<String, dynamic> get _schema =>
      widget.template['schema'] as Map<String, dynamic>? ?? const {};

  Set<String> get _applicableAssetTypeCodes {
    final raw = _schema['applicableAssetTypeCodes'];
    if (raw is! List) return <String>{};
    return raw
        .map((value) => value.toString().trim().toUpperCase())
        .where((value) => value.isNotEmpty)
        .toSet();
  }

  String? _assetTypeCodeForId(Object? assetTypeId) {
    if (assetTypeId == null) return null;
    for (final type in widget.assetTypes) {
      if (type['id'].toString() == assetTypeId.toString()) {
        return type['code']?.toString().toUpperCase();
      }
    }
    return null;
  }

  bool _isCompatibleAsset(Map<String, dynamic> asset) {
    if (_applicableAssetTypeCodes.isEmpty) return true;
    final typeCode = _assetTypeCodeForId(asset['assetTypeId']);
    return typeCode != null && _applicableAssetTypeCodes.contains(typeCode);
  }

  bool _isCompatibleAssetId(Object? assetId) {
    if (assetId == null) return _applicableAssetTypeCodes.isEmpty;
    for (final asset in widget.assets) {
      if (asset['id'].toString() == assetId.toString()) {
        return _isCompatibleAsset(asset);
      }
    }
    return false;
  }

  List<Map<String, dynamic>> get _compatibleAssetsForSite =>
      widget.assets
          .where((asset) =>
              asset['siteId'].toString() == _siteId &&
              _isCompatibleAsset(asset))
          .toList(growable: false);

  String get _applicableAssetTypeLabel {
    final labels = _applicableAssetTypeCodes.map((code) {
      for (final type in widget.assetTypes) {
        if (type['code']?.toString().toUpperCase() == code) {
          return type['name']?.toString() ?? code;
        }
      }
      return code;
    }).toList();
    return labels.join('، ');
  }

  List<Map<String, dynamic>> get _fields {
    final items = _schema['fields'] as List? ?? const [];
    return items.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Map<String, dynamic> get _currentValues {
    final values = Map<String, dynamic>.from(_values);
    for (final entry in _controllers.entries) {
      final value = entry.value.text.trim();
      if (value.isNotEmpty) values[entry.key] = value;
    }
    return values;
  }

  bool _isVisible(Map<String, dynamic> field) =>
      InspectionFormLogic.isVisible(field, _currentValues);

  bool _isRequired(Map<String, dynamic> field) =>
      InspectionFormLogic.isRequired(field, _currentValues);

  int get _requiredCount =>
      InspectionFormLogic.requiredFieldCount(_fields, _currentValues);

  int get _completedRequiredCount =>
      InspectionFormLogic.completedRequiredCount(_fields, _currentValues);

  List<Map<String, dynamic>> get _visibleFields =>
      _fields.where(_isVisible).toList(growable: false);

  int get _failedPoints => _inspectionPoints
      .where((field) => InspectionFormLogic.isInspectionFailure(
            _currentValues[field['code'].toString()],
          ))
      .length;

  int get _pendingPoints => _inspectionPoints
      .where((field) => !InspectionFormLogic.hasAnswer(
            _currentValues[field['code'].toString()],
          ))
      .length;

  int get _pendingRequiredCount =>
      (_requiredCount - _completedRequiredCount).clamp(0, _requiredCount).toInt();

  List<Map<String, dynamic>> get _displayFields {
    if (_fieldFilter == 'all') return _visibleFields;

    final selectedPointCodes = _inspectionPoints
        .where((field) {
          final value = _currentValues[field['code'].toString()];
          if (_fieldFilter == 'failed') {
            return InspectionFormLogic.isInspectionFailure(value);
          }
          return !InspectionFormLogic.hasAnswer(value);
        })
        .map((field) => field['code'].toString())
        .toSet();

    return _visibleFields.where((field) {
      if (field['responseStyle'] == 'inspection-state') {
        return selectedPointCodes.contains(field['code'].toString());
      }
      final code = field['code'].toString();
      if (_fieldFilter == 'pending') {
        return _isRequired(field) &&
            !InspectionFormLogic.hasAnswer(_currentValues[code]);
      }
      final parentCode = field['conditionalOnField']?.toString();
      return parentCode != null && selectedPointCodes.contains(parentCode);
    }).toList(growable: false);
  }

  Map<String, List<Map<String, dynamic>>> get _groupedFields {
    final groupTitles = <String, String>{};
    for (final rawGroup in (_schema['groups'] as List? ?? const [])) {
      if (rawGroup is! Map) continue;
      final code = rawGroup['code']?.toString().trim();
      final title = rawGroup['title']?.toString().trim();
      if (code != null && code.isNotEmpty && title != null && title.isNotEmpty) {
        groupTitles[code] = title;
      }
    }

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final field in _displayFields) {
      final section = field['section']?.toString().trim();
      final title = section == null || section.isEmpty
          ? 'اطلاعات تکمیلی'
          : groupTitles[section] ?? section;
      grouped.putIfAbsent(title, () => []).add(field);
    }
    return grouped;
  }

  List<Map<String, dynamic>> get _inspectionPoints => _fields
      .where((field) => field['responseStyle'] == 'inspection-state')
      .toList(growable: false);



  @override
  void initState() {
    super.initState();
    _siteId = widget.initialSiteId ??
        (widget.sites.isNotEmpty ? widget.sites.first['id'].toString() : '');
    _assetId = widget.initialAssetId;
    _workOrderId = widget.initialWorkOrderId;
    for (final field in _fields) {
      final code = field['code'].toString();
      final type = field['dataType'].toString();
      if (type == 'boolean' || type == 'enum') {
        // Leave answers unset: a displayed default must never masquerade as an inspection.
      } else {
        _controllers[code] = TextEditingController();
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Color _severityColor(Object? severity) {
    switch (severity?.toString()) {
      case 'critical':
        return const Color(0xFFB94E47);
      case 'major':
        return const Color(0xFFB87935);
      default:
        return const Color(0xFF557E8A);
    }
  }

  String _severityLabel(Object? severity) {
    switch (severity?.toString()) {
      case 'critical':
        return 'بحرانی';
      case 'major':
        return 'مهم';
      default:
        return 'جزئی';
    }
  }

  Color _inspectionStateColor(Object? value) {
    if (InspectionFormLogic.isInspectionPass(value)) {
      return const Color(0xFF21845B);
    }
    if (InspectionFormLogic.isInspectionFailure(value)) {
      return const Color(0xFFB94E47);
    }
    if (value?.toString() == 'قابل اعمال نیست') {
      return const Color(0xFF637985);
    }
    return const Color(0xFF82949D);
  }

  IconData _inspectionStateIcon(Object? value) {
    if (InspectionFormLogic.isInspectionPass(value)) {
      return Icons.check_circle_rounded;
    }
    if (InspectionFormLogic.isInspectionFailure(value)) {
      return Icons.error_rounded;
    }
    if (value?.toString() == 'قابل اعمال نیست') {
      return Icons.remove_circle_outline_rounded;
    }
    return Icons.radio_button_unchecked_rounded;
  }

  Widget _inspectionChoice(String code, String option) {
    final selected = _values[code] == option;
    final color = _inspectionStateColor(option);
    final label = InspectionFormLogic.inspectionStateLabel(option);
    return OutlinedButton.icon(
      onPressed: () => setState(() {
        _values[code] = selected ? null : option;
      }),
      icon: Icon(_inspectionStateIcon(option), size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        backgroundColor: selected ? color.withValues(alpha: .10) : Colors.white,
        side: BorderSide(
          color: selected ? color : const Color(0xFFDCE5E9),
          width: selected ? 1.6 : 1,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _buildField(Map<String, dynamic> field) {
    final code = field['code'].toString();
    final label = field['label'].toString();
    final type = field['dataType'].toString();
    final required = _isRequired(field);
    final isInspectionPoint = field['responseStyle'] == 'inspection-state';
    final isMeasurement = field['responseStyle'] == 'measurement';
    final isFinding = field['conditionalOnField'] != null;
    final unit = field['unit']?.toString().trim() ?? '';
    final instruction = field['instruction']?.toString().trim() ?? '';
    final criteria = field['acceptanceCriteria']?.toString().trim() ?? '';
    final executionGuide = InspectionFormLogic.executionGuideFor(field);
    final selectedValue = _currentValues[code];
    final failed = isFinding ||
        InspectionFormLogic.isInspectionFailure(selectedValue);
    final stateColor = isInspectionPoint
        ? _inspectionStateColor(selectedValue)
        : isFinding
            ? const Color(0xFFB94E47)
            : const Color(0xFF2C6D79);

    Widget answer;
    if (isInspectionPoint) {
      final options = ((field['options'] as List?) ?? const [])
          .map((item) => item.toString())
          .toList();
      answer = Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in options) _inspectionChoice(code, option),
        ],
      );
    } else if (type == 'boolean') {
      final selected = _values[code] as bool?;
      answer = Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in [true, false])
            ChoiceChip(
              selected: selected == option,
              showCheckmark: false,
              avatar: Icon(
                option ? Icons.check_rounded : Icons.close_rounded,
                size: 17,
              ),
              label: Text(option ? 'بله' : 'خیر'),
              onSelected: (active) => setState(
                () => _values[code] = active ? option : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            ),
        ],
      );
    } else if (type == 'enum') {
      final options = ((field['options'] as List?) ?? const [])
          .map((item) => item.toString())
          .toList();
      answer = DropdownButtonFormField<String>(
        initialValue: _values[code] as String?,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label + (required ? ' *' : ''),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
        ),
        items: options
            .map((item) => DropdownMenuItem(value: item, child: Text(item)))
            .toList(),
        onChanged: (value) => setState(() => _values[code] = value),
      );
    } else {
      final controller =
          _controllers.putIfAbsent(code, TextEditingController.new);
      final isNumeric = type == 'decimal' || type == 'integer';
      answer = TextField(
        controller: controller,
        minLines: type == 'text' ? (isFinding ? 3 : 2) : 1,
        maxLines: type == 'text' ? 5 : 1,
        onChanged: (value) => setState(() => _values[code] = value),
        keyboardType: isNumeric
            ? TextInputType.numberWithOptions(decimal: type == 'decimal')
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: isMeasurement
              ? 'مقدار اندازه‌گیری‌شده' + (required ? ' *' : '')
              : isFinding
                  ? 'شرح عیب، محل دقیق و اقدام پیشنهادی *'
                  : label + (required ? ' *' : ''),
          hintText: field['placeholder']?.toString().trim().isNotEmpty == true
              ? field['placeholder'].toString()
              : isMeasurement
                  ? 'عدد واقعی را از نمایشگر یا ابزار ثبت کنید'
                  : type == 'date'
                      ? 'YYYY-MM-DD'
                      : isFinding
                          ? 'محل، شدت، شرایط مشاهده و اقدام پیشنهادی را بنویسید'
                          : null,
          suffixText: unit.isEmpty ? null : unit,
          filled: true,
          fillColor: const Color(0xFFFAFCFD),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: failed
            ? const Color(0xFFFFFBFA)
            : isInspectionPoint && selectedValue != null
                ? stateColor.withValues(alpha: .035)
                : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: failed
              ? const Color(0xFFE9B8B3)
              : isInspectionPoint && selectedValue != null
                  ? stateColor.withValues(alpha: .40)
                  : const Color(0xFFE3EAED),
          width: failed ? 1.35 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x070E3440),
            blurRadius: 13,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: stateColor.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  isMeasurement
                      ? Icons.speed_rounded
                      : isFinding
                          ? Icons.report_problem_outlined
                          : isInspectionPoint
                              ? Icons.fact_check_outlined
                              : Icons.assignment_outlined,
                  color: stateColor,
                  size: 19,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label + (required ? ' *' : ''),
                      style: const TextStyle(
                        color: Color(0xFF173B48),
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isMeasurement
                          ? 'ثبت مقدار واقعی' + (unit.isEmpty ? '' : ' • واحد ' + unit)
                          : isInspectionPoint
                              ? 'نتیجه بازرسی را صریحاً تعیین کنید'
                              : isFinding
                                  ? 'تکمیل این بخش پس از انتخاب نتیجه مردود الزامی است'
                                  : 'اطلاعات تکمیلی',
                      style: const TextStyle(
                        color: Color(0xFF82949D),
                        fontSize: 10,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (isInspectionPoint)
                _fieldBadge(
                  selectedValue == null
                      ? 'در انتظار بررسی'
                      : InspectionFormLogic.inspectionStateLabel(selectedValue),
                  selectedValue == null ? const Color(0xFF8799A2) : stateColor,
                )
              else if (isMeasurement)
                _fieldBadge('اندازه‌گیری', const Color(0xFF4779B9))
              else if (isFinding)
                _fieldBadge('یافته اجباری', const Color(0xFFB94E47))
              else if (required)
                _fieldBadge('الزامی', const Color(0xFF4779B9)),
            ],
          ),
          if (isInspectionPoint) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _fieldBadge(
                'سطح اهمیت: ' + _severityLabel(field['severity']),
                _severityColor(field['severity']),
              ),
            ),
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F8F9),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.rule_folder_outlined, size: 16, color: Color(0xFF5C7B86)),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'روش بازرسی: ' +
                          (instruction.isEmpty ? 'طبق روش مصوب سایت انجام شود.' : instruction),
                      style: const TextStyle(
                        color: Color(0xFF526D78),
                        fontSize: 11,
                        height: 1.65,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (instruction.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFF5C8590)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    instruction,
                    style: const TextStyle(
                      color: Color(0xFF5E737D),
                      fontSize: 11,
                      height: 1.7,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (criteria.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF5F6),
                borderRadius: BorderRadius.circular(12),
                border: const BorderDirectional(
                  start: BorderSide(color: Color(0xFF4D8791), width: 3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'معیار پذیرش / مرجع فنی',
                    style: TextStyle(
                      color: Color(0xFF315C67),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    criteria,
                    style: const TextStyle(
                      color: Color(0xFF486773),
                      fontSize: 11,
                      height: 1.65,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (executionGuide.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildExecutionGuideCard(executionGuide),
          ],
          if (isFinding && instruction.isEmpty) ...[
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0EE),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, color: Color(0xFFB94E47), size: 17),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'در حالت مردود، محل دقیق، وضعیت و گستره عیب، شرایط مشاهده، مقدار واقعی و واحد در صورت وجود، ریسک احتمالی و اقدام فوری/پیشنهادی را ثبت کنید؛ در حالت نامرتبط، علت فنی عدم کاربرد این آیتم را بنویسید. عکس/مدرک را در بخش پیوست دستورکار ارجاع دهید. این گزارش به‌تنهایی دستورکار را ایجاد یا نمی‌بندد.',
                      style: TextStyle(
                        color: Color(0xFF924C47),
                        fontSize: 10,
                        height: 1.65,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 13),
          answer,
        ],
      ),
    );
  }

  Widget _buildExecutionGuideCard(Map<String, dynamic> guide) {
    List<String> items(String key) {
      final raw = guide[key];
      if (raw is List) {
        return raw.map((item) => item.toString()).where((item) => item.trim().isNotEmpty).toList();
      }
      if (raw is String && raw.trim().isNotEmpty) return [raw.trim()];
      return const [];
    }

    Widget section(String title, IconData icon, String key, Color color) {
      final values = items(key);
      if (values.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            for (var index = 0; index < values.length; index++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (index + 1).toString() + '. ',
                      style: TextStyle(
                        color: color,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        values[index],
                        style: const TextStyle(
                          color: Color(0xFF4D6670),
                          fontSize: 10,
                          height: 1.65,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    final purpose = guide['purpose']?.toString().trim() ?? '';
    final reference = guide['reference']?.toString().trim() ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F8F9),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFDCE7EA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.menu_book_rounded, size: 17, color: Color(0xFF16777A)),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  'راهنمای اجرایی تکنسین',
                  style: TextStyle(
                    color: Color(0xFF17434D),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                'دستورالعمل',
                style: TextStyle(color: Color(0xFF6D858D), fontSize: 9),
              ),
            ],
          ),
          if (purpose.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              purpose,
              style: const TextStyle(
                color: Color(0xFF55717B),
                fontSize: 10,
                height: 1.6,
              ),
            ),
          ],
          section('مراحل انجام', Icons.format_list_numbered_rounded, 'steps', const Color(0xFF176D73)),
          section('چه چیزی و کجا ثبت شود؟', Icons.edit_note_rounded, 'record', const Color(0xFF426FA0)),
          section('ابزار لازم', Icons.handyman_outlined, 'tools', const Color(0xFF5C7180)),
          section('ایمنی و PPE', Icons.health_and_safety_outlined, 'safety', const Color(0xFF9A6B25)),
          section('شواهد و عکس', Icons.photo_camera_back_outlined, 'evidence', const Color(0xFF5D6A9B)),
          section('شرایط توقف/ارجاع', Icons.stop_circle_outlined, 'stop', const Color(0xFFB34C43)),
          if (reference.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                'مرجع فنی: ' + reference,
                style: const TextStyle(
                  color: Color(0xFF536D77),
                  fontSize: 9,
                  height: 1.6,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlannerRequirements() {
    final raw = _schema['plannerRequirements'];
    if (_schema['kind'] != 'overhaul-job-plan' || raw is! List || raw.isEmpty) {
      return const SizedBox.shrink();
    }
    final safety = _schema['safetyBoundary'] as List? ?? const [];
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E9),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFEED9AA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'نقاط کنترل مهندسی پیش از شروع اورهال',
            style: TextStyle(
              color: Color(0xFF815A21),
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          for (final item in raw)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.rule_outlined, size: 14, color: Color(0xFF9B773C)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item.toString(),
                      style: const TextStyle(
                        color: Color(0xFF765A2D),
                        fontSize: 10,
                        height: 1.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (safety.isNotEmpty) ...[
            const Divider(height: 17),
            const Text(
              'مرزهای ایمنی غیرقابل‌چشم‌پوشی',
              style: TextStyle(
                color: Color(0xFF9A4D32),
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
            for (final item in safety)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  '• ' + item.toString(),
                  style: const TextStyle(
                    color: Color(0xFF805E31),
                    fontSize: 9,
                    height: 1.55,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _fieldBadge(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: .19)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w900,
          ),
        ),
      );

  void _submit() {
    if (_siteId.isEmpty) {
      _message('برای ثبت گزارش، ابتدا سایت محل انجام را انتخاب کنید.');
      return;
    }
    if (_applicableAssetTypeCodes.isNotEmpty) {
      if (_assetId == null || !_isCompatibleAssetId(_assetId)) {
        _message(
          'این چک‌لیست فقط برای «' +
              _applicableAssetTypeLabel +
              '» است؛ ابتدا تجهیز هم‌نوع را انتخاب کنید.',
        );
        return;
      }
    }

    final currentValues = _currentValues;
    final values = <String, dynamic>{};
    for (final field in _fields) {
      if (!InspectionFormLogic.isVisible(field, currentValues)) continue;
      final code = field['code'].toString();
      final type = field['dataType'].toString();
      final raw = currentValues[code];
      final required = InspectionFormLogic.isRequired(field, currentValues);
      final hasValue = InspectionFormLogic.hasAnswer(raw);

      if (required && !hasValue) {
        _message('فیلد الزامی «' + field['label'].toString() + '» تکمیل نشده است.');
        return;
      }
      if (!hasValue) continue;

      if (type == 'text') {
        values[code] = raw.toString().trim();
      } else if (type == 'date') {
        final dateText = raw.toString().trim();
        final parsed = DateTime.tryParse(dateText);
        if (parsed == null || dateText.length != 10) {
          _message('تاریخ «' + field['label'].toString() + '» باید به‌صورت YYYY-MM-DD باشد.');
          return;
        }
        values[code] = dateText;
      } else if (type == 'decimal') {
        final number = raw is num
            ? raw.toDouble()
            : double.tryParse(raw.toString().replaceAll(',', '.'));
        if (number == null || !number.isFinite) {
          _message('مقدار «' + field['label'].toString() + '» باید عددی باشد.');
          return;
        }
        values[code] = number;
      } else if (type == 'integer') {
        final number = raw is num ? raw.toInt() : int.tryParse(raw.toString());
        if (number == null) {
          _message('مقدار «' + field['label'].toString() + '» باید عدد صحیح باشد.');
          return;
        }
        values[code] = number;
      } else if (type == 'boolean') {
        // false is preserved when explicitly selected; null means untouched.
        values[code] = raw as bool;
      } else if (type == 'enum') {
        values[code] = raw.toString();
      }
    }

    Navigator.pop(context, {
      'templateId': widget.template['id'],
      'siteId': _siteId,
      'assetId': _assetId,
      'workOrderId': _workOrderId,
      'values': values,
    });
  }

  String _contextLabel(
    List<Map<String, dynamic>> records,
    Object? id, {
    String fallback = 'ثبت نشده',
  }) {
    if (id == null) return fallback;
    for (final item in records) {
      if (item['id'].toString() == id.toString()) {
        final code = (item['code'] ?? item['workOrderNumber'] ?? '').toString();
        final name = (item['name'] ?? item['title'] ?? '').toString();
        return code.isEmpty ? name : name.isEmpty ? code : '$code — $name';
      }
    }
    return fallback;
  }

  Widget _linkedContextCard() {
    final site = _contextLabel(widget.sites, _siteId);
    final asset = _contextLabel(
      widget.assets,
      _assetId,
      fallback: 'تجهیز مرتبط ثبت نشده',
    );
    final order = _contextLabel(
      widget.workOrders,
      _workOrderId,
      fallback: 'دستورکار مرتبط',
    );
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F6F6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE9E9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'گزارش اجرا برای همین دستورکار ثبت می‌شود؛ بستن کار مرحله جداگانه‌ای است.',
            style: TextStyle(
              color: Color(0xFF17434D),
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 9),
          _contextLine(Icons.factory_outlined, 'سایت', site),
          _contextLine(Icons.precision_manufacturing_outlined, 'تجهیز', asset),
          _contextLine(Icons.assignment_outlined, 'دستورکار', order),
        ],
      ),
    );
  }

  Widget _contextLine(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 16, color: const Color(0xFF397783)),
            const SizedBox(width: 8),
            SizedBox(
              width: 65,
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF758A92),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  color: Color(0xFF254D58),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      );

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildContextPanel() {
    if (widget.lockContext) return _linkedContextCard();
    if (widget.sites.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF4E7),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Text(
          'برای ثبت گزارش ابتدا باید یک سایت در سامانه تعریف شود.',
          style: TextStyle(color: Color(0xFF895A22), fontSize: 11, height: 1.6),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE2EAED)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'مشخصات محل اجرای بازرسی',
            style: TextStyle(
              color: Color(0xFF1D4653),
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 11),
          DropdownButtonFormField<String>(
            initialValue: _siteId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'سایت / کارخانه *',
              prefixIcon: const Icon(Icons.factory_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            items: widget.sites
                .map((item) => DropdownMenuItem<String>(
                      value: item['id'].toString(),
                      child: Text(item['name'].toString(), overflow: TextOverflow.ellipsis),
                    ))
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _siteId = value;
                  _assetId = null;
                  _workOrderId = null;
                });
              }
            },
          ),
          const SizedBox(height: 9),
          DropdownButtonFormField<String?>(
            initialValue: _assetId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: _applicableAssetTypeCodes.isEmpty
                  ? 'تجهیز مرتبط با گزارش'
                  : 'تجهیز هدف این چک‌لیست *',
              helperText: _applicableAssetTypeCodes.isEmpty
                  ? 'در صورت نیاز گزارش را به تجهیز مشخصی متصل کنید.'
                  : _compatibleAssetsForSite.isEmpty
                      ? 'تجهیز فعالی از نوع «' + _applicableAssetTypeLabel +
                          '» در این سایت پیدا نشد.'
                      : 'فقط تجهیزات سازگار با این چک‌لیست نمایش داده می‌شوند.',
              prefixIcon: const Icon(Icons.precision_manufacturing_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            items: [
              if (_applicableAssetTypeCodes.isEmpty)
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('بدون انتخاب تجهیز'),
                ),
              ..._compatibleAssetsForSite.map(
                (item) => DropdownMenuItem<String?>(
                  value: item['id'].toString(),
                  child: Text(
                    item['code'].toString() + ' — ' + item['name'].toString(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: (value) => setState(() {
              _assetId = value;
              _workOrderId = null;
            }),
          ),
          const SizedBox(height: 9),
          DropdownButtonFormField<String?>(
            initialValue: _workOrderId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'دستورکار مرتبط',
              prefixIcon: const Icon(Icons.assignment_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('بدون اتصال به دستورکار'),
              ),
              ...widget.workOrders.where((item) {
                final sameSite = item['siteId'].toString() == _siteId;
                final sameAsset = _assetId == null ||
                    item['assetId']?.toString() == _assetId;
                final compatibleAsset = _applicableAssetTypeCodes.isEmpty ||
                    _isCompatibleAssetId(item['assetId']);
                return sameSite && sameAsset && compatibleAsset;
              }).map(
                (item) => DropdownMenuItem<String?>(
                  value: item['id'].toString(),
                  child: Text(
                    (item['workOrderNumber'] ?? item['id']).toString() +
                        ' — ' + (item['title'] ?? '').toString(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: (value) {
              setState(() {
                _workOrderId = value;
                if (value != null) {
                  final order = widget.workOrders.firstWhere(
                    (item) => item['id'].toString() == value,
                  );
                  _assetId = order['assetId']?.toString();
                }
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildProgressPanel() {
    final progress = _requiredCount == 0
        ? 1.0
        : (_completedRequiredCount / _requiredCount).clamp(0.0, 1.0).toDouble();

    Widget metric(String value, String label, IconData icon, Color color) {
      return Container(
        constraints: const BoxConstraints(minWidth: 105),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .11),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: Colors.white.withValues(alpha: .15)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 7),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(color: Color(0xFFD7E8E8), fontSize: 9),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(17, 13, 17, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF17434F), Color(0xFF0F7778)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'پیشرفت اجرای فرم',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ),
              Text(
                (progress * 100).round().toString() + '٪',
                style: const TextStyle(
                  color: Color(0xFFB6F0DF),
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: .17),
              color: const Color(0xFFB6F0DF),
            ),
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              metric(
                _completedRequiredCount.toString() + ' / ' + _requiredCount.toString(),
                'الزامات تکمیل‌شده',
                Icons.task_alt_rounded,
                const Color(0xFFB6F0DF),
              ),
              metric(
                _pendingPoints.toString(),
                'قلم بازرسی بی‌پاسخ',
                Icons.hourglass_bottom_rounded,
                const Color(0xFFFFD88E),
              ),
              metric(
                _failedPoints.toString(),
                'مورد مردود',
                Icons.warning_amber_rounded,
                const Color(0xFFFFB5AA),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSafetyNote() => Container(
        margin: const EdgeInsets.only(top: 11),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7E9),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: const Color(0xFFF1DEB9)),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.health_and_safety_outlined, color: Color(0xFF9A6B25), size: 18),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'پیش از کار، خطرات، وسایل حفاظت فردی (PPE)، مجوز کار و ایزولاسیون/قفل‌وبرچسب‌گذاری (LOTO) را طبق دستورالعمل سایت بررسی کنید. این فرم جایگزین مجوز کار یا تأیید ایمنی نیست.',
                style: TextStyle(
                  color: Color(0xFF805E31),
                  fontSize: 10,
                  height: 1.7,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildFilterBar() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'اقلام بازرسی و اندازه‌گیری',
              style: TextStyle(
                color: Color(0xFF173F4B),
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 3),
            const Text(
              'هر مورد را پس از مشاهده یا اندازه‌گیری ثبت کنید؛ پاسخ پیش‌فرضی انتخاب نشده است.',
              style: TextStyle(color: Color(0xFF82949D), fontSize: 10, height: 1.6),
            ),
            const SizedBox(height: 9),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                FilterChip(
                  selected: _fieldFilter == 'all',
                  label: Text('همه (' + _visibleFields.length.toString() + ')'),
                  onSelected: (_) => setState(() => _fieldFilter = 'all'),
                ),
                FilterChip(
                  selected: _fieldFilter == 'pending',
                  avatar: const Icon(Icons.pending_actions_rounded, size: 16),
                  label: Text('نیازمند تکمیل (' + _pendingRequiredCount.toString() + ')'),
                  onSelected: (_) => setState(() => _fieldFilter = 'pending'),
                ),
                FilterChip(
                  selected: _fieldFilter == 'failed',
                  avatar: const Icon(Icons.warning_amber_rounded, size: 16),
                  label: Text('مردود (' + _failedPoints.toString() + ')'),
                  onSelected: (_) => setState(() => _fieldFilter = 'failed'),
                ),
              ],
            ),
          ],
        ),
      );

  Widget _buildSectionHeader(
    String title,
    List<Map<String, dynamic>> fields,
  ) {
    final points = fields
        .where((field) => field['responseStyle'] == 'inspection-state')
        .toList();
    final decided = points.where((field) {
      return InspectionFormLogic.hasAnswer(
        _currentValues[field['code'].toString()],
      );
    }).length;
    final failed = points.where((field) {
      return InspectionFormLogic.isInspectionFailure(
        _currentValues[field['code'].toString()],
      );
    }).length;

    return Container(
      margin: const EdgeInsets.only(top: 7, bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2F3),
        borderRadius: BorderRadius.circular(13),
        border: const BorderDirectional(
          start: BorderSide(color: Color(0xFF0F7778), width: 4),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.view_agenda_outlined, color: Color(0xFF397783), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF1D4653),
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  points.isEmpty
                      ? fields.length.toString() + ' فیلد'
                      : 'تعیین‌تکلیف ' + decided.toString() + ' از ' +
                          points.length.toString() + ' مورد',
                  style: const TextStyle(color: Color(0xFF728992), fontSize: 9),
                ),
              ],
            ),
          ),
          if (failed > 0)
            _fieldBadge(failed.toString() + ' مردود', const Color(0xFFB94E47))
          else
            _fieldBadge(fields.length.toString() + ' قلم', const Color(0xFF4779B9)),
        ],
      ),
    );
  }

  Widget _buildFieldSections() {
    if (_groupedFields.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2EAED)),
        ),
        child: Column(
          children: [
            const Icon(Icons.filter_alt_off_rounded, color: Color(0xFF8A9CA4), size: 30),
            const SizedBox(height: 8),
            Text(
              _fieldFilter == 'failed'
                  ? 'در حال حاضر مورد مردودی ثبت نشده است.'
                  : _fieldFilter == 'pending'
                      ? 'همه اقلام بازرسی پاسخ داده شده‌اند.'
                      : 'برای این قالب، فیلدی جهت نمایش تعریف نشده است.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF718790), fontSize: 11, height: 1.6),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in _groupedFields.entries) ...[
          _buildSectionHeader(section.key, section.value),
          for (final field in section.value) _buildField(field),
        ],
      ],
    );
  }

  Widget _buildDialogHeader() => Container(
        padding: const EdgeInsets.fromLTRB(18, 17, 18, 15),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF123844), Color(0xFF0F7778)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .13),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.white.withValues(alpha: .18)),
              ),
              child: const Icon(Icons.fact_check_rounded, color: Color(0xFFB7F0E2), size: 25),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.lockContext ? 'اجرای دستورکار و ثبت نتیجه' : 'ثبت نتیجه بازرسی',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.template['title'].toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE0EEEE),
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.template['code'].toString() +
                        '  •  نسخه ' + widget.template['version'].toString(),
                    style: const TextStyle(color: Color(0xFFB8D7D8), fontSize: 9),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'بستن',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ],
        ),
      );

  Widget _buildDialogFooter(bool compact) => Container(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 13),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
          border: Border(top: BorderSide(color: Color(0xFFE6ECEF))),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 9,
          spacing: 12,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: compact ? 400 : 360),
              child: const Text(
                'ثبت گزارش، دستورکار را خودکار نمی‌بندد؛ بازبینی و خاتمه از گردش دستورکار انجام می‌شود.',
                style: TextStyle(color: Color(0xFF7C8F98), fontSize: 9, height: 1.6),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('انصراف'),
                ),
                FilledButton.icon(
                  onPressed: _submit,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(widget.lockContext ? 'ثبت گزارش اجرا' : 'ثبت گزارش بازرسی'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0F7778),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final compact = screen.width < 760;
    final maxHeight = (screen.height - 24).clamp(300.0, 960.0).toDouble();
    final dialogWidth = (screen.width - (screen.width < 600 ? 12 : 44))
        .clamp(280.0, 1180.0)
        .toDouble();
    final minHeight = maxHeight < 520 ? maxHeight : 520.0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        insetPadding: EdgeInsets.all(screen.width < 600 ? 6 : 22),
        constraints: const BoxConstraints(maxWidth: 1180),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: SizedBox(
          width: dialogWidth,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: minHeight,
              maxHeight: maxHeight,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Material(
              color: const Color(0xFFF4F7F8),
              child: Column(
                children: [
                  _buildDialogHeader(),
                  _buildProgressPanel(),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth >= 820) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  width: 294,
                                  child: SingleChildScrollView(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        _buildContextPanel(),
                                        _buildPlannerRequirements(),
                                        _buildSafetyNote(),
                                        const SizedBox(height: 10),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: const Color(0xFFE2EAED)),
                                          ),
                                          child: const Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'راهنمای نتیجه',
                                                style: TextStyle(
                                                  color: Color(0xFF1D4653),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                              SizedBox(height: 8),
                                              _LegendLine(
                                                color: Color(0xFF21845B),
                                                label: 'قبول — مطابق معیار پذیرش',
                                              ),
                                              _LegendLine(
                                                color: Color(0xFFB94E47),
                                                label: 'مردود — ثبت شرح یافته الزامی',
                                              ),
                                              _LegendLine(
                                                color: Color(0xFF637985),
                                                label: 'نامرتبط — درج دلیل فنی الزامی است',
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const VerticalDivider(width: 1, color: Color(0xFFE0E8EB)),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: SingleChildScrollView(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        _buildFilterBar(),
                                        _buildFieldSections(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }

                          return SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildContextPanel(),
                                _buildPlannerRequirements(),
                                _buildSafetyNote(),
                                const SizedBox(height: 12),
                                _buildFilterBar(),
                                _buildFieldSections(),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  _buildDialogFooter(compact),
                ],
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendLine extends StatelessWidget {
  const _LegendLine({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF617780),
                  fontSize: 9,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      );
}

class _FormFieldDraft {
  _FormFieldDraft({
    String codeValue = '',
    String labelValue = '',
    String dataTypeValue = 'text',
    String optionsValue = '',
    bool requiredValue = true,
    this.inspectionPoint = false,
    this.measurement = false,
    this.severity = 'major',
    this.noteField,
    this.noteRequiredFor = const ['نامطلوب'],
    this.conditionalOnField,
    this.conditionalOnValue,
    this.conditionalOnValues,
    this.conditionalRequired = false,
  }) : dataType = dataTypeValue,
       required = requiredValue {
    code.text = codeValue;
    label.text = labelValue;
    options.text = optionsValue;
  }

  factory _FormFieldDraft.fromDefinition(Map<String, dynamic> definition) {
    final draft = _FormFieldDraft(
      codeValue: definition['code']?.toString() ?? '',
      labelValue: definition['label']?.toString() ?? '',
      dataTypeValue: definition['dataType']?.toString() ?? 'text',
      optionsValue: ((definition['options'] as List?) ?? const [])
          .map((value) => value.toString())
          .join('، '),
      requiredValue: definition['required'] == true,
      inspectionPoint: definition['responseStyle'] == 'inspection-state',
      measurement: definition['responseStyle'] == 'measurement',
      severity: definition['severity']?.toString() ?? 'major',
      noteField: definition['noteField']?.toString(),
      noteRequiredFor: ((definition['noteRequiredFor'] as List?) ?? const [])
          .map((value) => value.toString())
          .toList(),
      conditionalOnField: definition['conditionalOnField']?.toString(),
      conditionalOnValue: definition['conditionalOnValue']?.toString(),
      conditionalOnValues:
          (definition['conditionalOnValues'] as List?)
              ?.map((value) => value.toString())
              .toList(),
      conditionalRequired: definition['conditionalRequired'] == true,
    );
    draft.section.text = definition['section']?.toString() ?? '';
    draft.instruction.text = definition['instruction']?.toString() ?? '';
    draft.unit.text = definition['unit']?.toString() ?? '';
    draft.acceptanceCriteria.text =
        definition['acceptanceCriteria']?.toString() ?? '';
    draft.placeholder.text = definition['placeholder']?.toString() ?? '';
    final guide = InspectionFormLogic.executionGuideFor(definition);
    draft.guidePurpose.text = guide['purpose']?.toString() ?? '';
    draft.executionSteps.text = _joinGuideLines(guide['steps']);
    draft.recordingInstructions.text = _joinGuideLines(guide['record']);
    draft.toolsRequired.text = _joinGuideLines(guide['tools']);
    draft.safetyPrecautions.text = _joinGuideLines(guide['safety']);
    draft.requiredEvidence.text = _joinGuideLines(guide['evidence']);
    draft.stopConditions.text = _joinGuideLines(guide['stop']);
    draft.technicalReference.text = guide['reference']?.toString() ?? '';
    return draft;
  }

  static String _joinGuideLines(Object? value) => value is List
      ? value.map((item) => item.toString()).join('\n')
      : value?.toString() ?? '';

  static List<String> _splitGuideLines(String value) => value
      .split('\n')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toList(growable: false);

  final code = TextEditingController();
  final label = TextEditingController();
  final options = TextEditingController();
  final section = TextEditingController();
  final instruction = TextEditingController();
  final unit = TextEditingController();
  final acceptanceCriteria = TextEditingController();
  final placeholder = TextEditingController();
  final guidePurpose = TextEditingController();
  final executionSteps = TextEditingController();
  final recordingInstructions = TextEditingController();
  final toolsRequired = TextEditingController();
  final safetyPrecautions = TextEditingController();
  final requiredEvidence = TextEditingController();
  final stopConditions = TextEditingController();
  final technicalReference = TextEditingController();
  String dataType;
  bool required;
  bool inspectionPoint;
  bool measurement;
  String severity;
  String? noteField;
  List<String> noteRequiredFor;
  String? conditionalOnField;
  String? conditionalOnValue;
  List<String>? conditionalOnValues;
  bool conditionalRequired;

  void dispose() {
    code.dispose();
    label.dispose();
    options.dispose();
    section.dispose();
    instruction.dispose();
    unit.dispose();
    acceptanceCriteria.dispose();
    placeholder.dispose();
    guidePurpose.dispose();
    executionSteps.dispose();
    recordingInstructions.dispose();
    toolsRequired.dispose();
    safetyPrecautions.dispose();
    requiredEvidence.dispose();
    stopConditions.dispose();
    technicalReference.dispose();
  }
}
