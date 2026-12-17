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
                      if (value != null) {
                        setDialogState(() {
                          category.text = value;
                          if (value != 'inspection' &&
                              selectedPresetId != 'custom') {
                            for (final draft in drafts) {
                              draft.dispose();
                            }
                            drafts.clear();
                            selectedPresetId = 'custom';
                            code.clear();
                            title.clear();
                            description.clear();
                          }
                        });
                      }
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
                      definition['noteRequiredFor'] = const ['نامطلوب'];
                    }
                    if (draft.conditionalOnField != null) {
                      definition['conditionalOnField'] =
                          draft.conditionalOnField;
                      definition['conditionalOnValue'] =
                          draft.conditionalOnValue;
                      definition['conditionalRequired'] =
                          draft.conditionalRequired;
                    }
                    schemaFields.add(definition);
                  }

                  for (final draft in drafts.where((item) => item.inspectionPoint)) {
                    final fieldCode = draft.code.text.trim();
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
                        'label': 'شرح عدم‌انطباق / اقدام پیشنهادی برای ' +
                            draft.label.text.trim(),
                        'dataType': 'text',
                        'required': false,
                        if (draft.section.text.trim().isNotEmpty)
                          'section': draft.section.text.trim(),
                        'conditionalOnField': fieldCode,
                        'conditionalOnValue': 'نامطلوب',
                        'conditionalRequired': true,
                      });
                    }
                  }

                  final schema = <String, dynamic>{'fields': schemaFields};
                  if (selectedPresetId != 'custom') {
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
    final result = hasResult ? _valueText(values[code]) : '';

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
        return '□ مطلوب    □ نامطلوب    □ قابل اعمال نیست';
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
    for (final field in _visibleFields) {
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

  int get _completedPoints => _inspectionPoints
      .where((field) => InspectionFormLogic.hasAnswer(_currentValues[field['code'].toString()]))
      .length;

  @override
  void initState() {
    super.initState();
    _siteId = widget.initialSiteId ?? widget.sites.first['id'].toString();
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

  Widget _buildField(Map<String, dynamic> field) {
    final code = field['code'].toString();
    final label = field['label'].toString();
    final type = field['dataType'].toString();
    final required = field['required'] == true ||
        (field['conditionalRequired'] == true && _isVisible(field));
    final isInspectionPoint = field['responseStyle'] == 'inspection-state';
    final unit = field['unit']?.toString();
    final instruction = field['instruction']?.toString() ?? '';
    final criteria = field['acceptanceCriteria']?.toString() ?? '';
    Widget answer;

    if (isInspectionPoint) {
      final options = ((field['options'] as List?) ?? const [])
          .map((item) => item.toString())
          .toList();
      answer = Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          for (final option in options)
            ChoiceChip(
              selected: _values[code] == option,
              label: Text(option),
              avatar: Icon(
                option == 'مطلوب'
                    ? Icons.check_circle_outline_rounded
                    : option == 'نامطلوب'
                        ? Icons.cancel_outlined
                        : Icons.remove_circle_outline_rounded,
                size: 16,
              ),
              selectedColor: option == 'نامطلوب'
                  ? const Color(0xFFFFE8E5)
                  : option == 'مطلوب'
                      ? const Color(0xFFE2F3EC)
                      : const Color(0xFFEAF0F2),
              onSelected: (selected) => setState(
                () => _values[code] = selected ? option : null,
              ),
            ),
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
                size: 16,
              ),
              label: Text(option ? 'بله' : 'خیر'),
              onSelected: (active) => setState(
                () => _values[code] = active ? option : null,
              ),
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
        ),
        items: options
            .map((item) => DropdownMenuItem(value: item, child: Text(item)))
            .toList(),
        onChanged: (value) => setState(() => _values[code] = value),
      );
    } else {
      final controller =
          _controllers.putIfAbsent(code, TextEditingController.new);
      answer = TextField(
        controller: controller,
        minLines: type == 'text' ? 2 : 1,
        maxLines: type == 'text' ? 4 : 1,
        onChanged: (value) => setState(() => _values[code] = value),
        keyboardType: type == 'decimal' || type == 'integer'
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: label + (required ? ' *' : ''),
          hintText: type == 'date' ? 'YYYY-MM-DD' : null,
          suffixText: unit == null || unit.isEmpty ? null : unit,
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isInspectionPoint
              ? const Color(0xFFDCE8E9)
              : const Color(0xFFE8EEF1),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x070E3440),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label + (required ? ' *' : ''),
                  style: const TextStyle(
                    color: Color(0xFF173B48),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              if (isInspectionPoint)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _severityColor(field['severity']).withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _severityLabel(field['severity']),
                    style: TextStyle(
                      color: _severityColor(field['severity']),
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              if (unit != null && unit.isNotEmpty && isInspectionPoint == false)
                Text(
                  unit,
                  style: const TextStyle(
                    color: Color(0xFF4779B9),
                    fontWeight: FontWeight.w900,
                    fontSize: 10,
                  ),
                ),
            ],
          ),
          if (instruction.trim().isNotEmpty) ...[
            const SizedBox(height: 7),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: Color(0xFF5C8590),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    instruction,
                    style: const TextStyle(
                      color: Color(0xFF5E737D),
                      fontSize: 10,
                      height: 1.65,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (criteria.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F6F7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'معیار پذیرش: ' + criteria,
                style: const TextStyle(
                  color: Color(0xFF486773),
                  fontSize: 10,
                  height: 1.6,
                ),
              ),
            ),
          ],
          if (field['conditionalRequired'] == true) ...[
            const SizedBox(height: 7),
            const Text(
              'برای ثبت عدم‌انطباق، شرح یافته و اقدام پیشنهادی الزامی است.',
              style: TextStyle(
                color: Color(0xFFB94E47),
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          const SizedBox(height: 10),
          answer,
        ],
      ),
    );
  }

  void _submit() {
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
            'این گزارش به همان دستورکار متصل خواهد شد',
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

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(
            (widget.lockContext ? 'اجرای چک‌لیست — ' : 'ثبت بازرسی — ') +
                widget.template['title'].toString(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: SizedBox(
            width: (MediaQuery.sizeOf(context).width - 80)
                .clamp(240.0, 700.0)
                .toDouble(),
            height: (MediaQuery.sizeOf(context).height * .62)
                .clamp(260.0, 620.0)
                .toDouble(),
            child: ListView(
              children: [
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFE7F3F1), Color(0xFFF4F8FA)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.fact_check_rounded,
                            color: Color(0xFF0F7778),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'پیشرفت الزامات: ' +
                                  _completedRequiredCount.toString() +
                                  ' از ' +
                                  _requiredCount.toString(),
                              style: const TextStyle(
                                color: Color(0xFF174653),
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          if (_requiredCount > 0)
                            Text(
                              ((_completedRequiredCount * 100) /
                                      _requiredCount)
                                  .round()
                                  .toString() +
                                  '٪',
                              style: const TextStyle(
                                color: Color(0xFF0F7778),
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: _requiredCount == 0
                              ? 1
                              : _completedRequiredCount / _requiredCount,
                          minHeight: 7,
                          backgroundColor: Colors.white,
                          color: const Color(0xFF0F7778),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _inspectionPoints.isEmpty
                            ? 'فیلدهای الزامی را تکمیل کنید و قبل از ثبت، مقادیر را بازبینی کنید.'
                            : 'هر قلم را جداگانه ارزیابی کنید. در صورت انتخاب «نامطلوب»، ثبت شرح یافته و اقدام پیشنهادی اجباری است. تکمیل الزامات پنهان‌شده تا زمان فعال شدن شرط لازم نیست.',
                        style: const TextStyle(
                          color: Color(0xFF5E737D),
                          fontSize: 10,
                          height: 1.65,
                        ),
                      ),
                      if (_inspectionPoints.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          'اقلام بازرسی تعیین‌تکلیف‌شده: $_completedPoints از ${_inspectionPoints.length}',
                          style: const TextStyle(
                            color: Color(0xFF5E737D),
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (widget.lockContext)
                  _linkedContextCard()
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _siteId,
                    decoration: const InputDecoration(labelText: 'سایت محل انجام *'),
                    items: widget.sites
                        .map((item) => DropdownMenuItem<String>(
                              value: item['id'].toString(),
                              child: Text(item['name'].toString()),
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
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: _assetId,
                    decoration: InputDecoration(
                      labelText: _applicableAssetTypeCodes.isEmpty
                          ? 'تجهیز مربوط به این گزارش'
                          : 'تجهیز مربوط به این بازرسی *',
                      helperText: _applicableAssetTypeCodes.isEmpty
                          ? 'در صورت نیاز، گزارش را به تجهیز مشخصی متصل کنید.'
                          : _compatibleAssetsForSite.isEmpty
                              ? 'در این سایت تجهیز فعالی از نوع «' +
                                  _applicableAssetTypeLabel +
                                  '» پیدا نشد؛ ابتدا آن را در بانک تجهیزات تعریف کنید.'
                              : 'این چک‌لیست فقط برای: ' +
                                  _applicableAssetTypeLabel,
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
                            item['code'].toString() +
                                ' - ' +
                                item['name'].toString(),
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
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: _workOrderId,
                    decoration: const InputDecoration(
                      labelText: 'دستورکار مرتبط',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('بدون اتصال به دستورکار'),
                      ),
                      ...widget.workOrders
                          .where((item) {
                            final sameSite = item['siteId'].toString() == _siteId;
                            final sameAsset = _assetId == null ||
                                item['assetId']?.toString() == _assetId;
                            final compatibleAsset = _applicableAssetTypeCodes.isEmpty ||
                                _isCompatibleAssetId(item['assetId']);
                            return sameSite && sameAsset && compatibleAsset;
                          })
                          .map((item) => DropdownMenuItem<String?>(
                                value: item['id'].toString(),
                                child: Text(
                                  (item['workOrderNumber'] ?? item['id']).toString() +
                                      ' - ' +
                                      (item['title'] ?? '').toString(),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )),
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
                const SizedBox(height: 17),
                for (final section in _groupedFields.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, top: 5),
                    child: Row(
                      children: [
                        Container(
                          width: 5,
                          height: 22,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F7778),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            section.key,
                            style: const TextStyle(
                              color: Color(0xFF1D4653),
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        Text(
                          section.value.length.toString() + ' مورد',
                          style: const TextStyle(
                            color: Color(0xFF8A9AA2),
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final field in section.value) _buildField(field),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('انصراف'),
            ),
            FilledButton.icon(
              onPressed: _submit,
              icon: const Icon(Icons.save_rounded),
              label: const Text('ثبت گزارش بازرسی'),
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
    this.severity = 'major',
    this.noteField,
    this.noteRequiredFor = const ['نامطلوب'],
    this.conditionalOnField,
    this.conditionalOnValue,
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
      severity: definition['severity']?.toString() ?? 'major',
      noteField: definition['noteField']?.toString(),
      noteRequiredFor: ((definition['noteRequiredFor'] as List?) ?? const [])
          .map((value) => value.toString())
          .toList(),
      conditionalOnField: definition['conditionalOnField']?.toString(),
      conditionalOnValue: definition['conditionalOnValue']?.toString(),
      conditionalRequired: definition['conditionalRequired'] == true,
    );
    draft.section.text = definition['section']?.toString() ?? '';
    draft.instruction.text = definition['instruction']?.toString() ?? '';
    draft.unit.text = definition['unit']?.toString() ?? '';
    draft.acceptanceCriteria.text =
        definition['acceptanceCriteria']?.toString() ?? '';
    return draft;
  }

  final code = TextEditingController();
  final label = TextEditingController();
  final options = TextEditingController();
  final section = TextEditingController();
  final instruction = TextEditingController();
  final unit = TextEditingController();
  final acceptanceCriteria = TextEditingController();
  String dataType;
  bool required;
  bool inspectionPoint;
  String severity;
  String? noteField;
  List<String> noteRequiredFor;
  String? conditionalOnField;
  String? conditionalOnValue;
  bool conditionalRequired;

  void dispose() {
    code.dispose();
    label.dispose();
    options.dispose();
    section.dispose();
    instruction.dispose();
    unit.dispose();
    acceptanceCriteria.dispose();
  }
}
