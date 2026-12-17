import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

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
      if (!mounted) return;
      setState(() {
        _templates = results[0];
        _submissions = results[1];
        _sites = results[2];
        _assets = results[3];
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
    final code = TextEditingController();
    final title = TextEditingController();
    final category = TextEditingController(text: 'inspection');
    final description = TextEditingController();
    final drafts = <_FormFieldDraft>[
      _FormFieldDraft(
        codeValue: 'inspectionResult',
        labelValue: 'نتیجه بازرسی',
        dataTypeValue: 'enum',
        optionsValue: 'مطلوب، نیازمند اقدام، نامنطبق',
        requiredValue: true,
      ),
      _FormFieldDraft(
        codeValue: 'findings',
        labelValue: 'شرح یافته‌ها و مشاهدات',
        dataTypeValue: 'text',
        requiredValue: false,
      ),
    ];

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('طراحی قالب اجرایی نسخه‌دار'),
            content: SizedBox(
              width: 640,
              height: 600,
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
                        setDialogState(() => category.text = value);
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
                                  setDialogState(() => drafts[index].dataType = value);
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
                              value: drafts[index].required,
                              onChanged: (value) => setDialogState(
                                () => drafts[index].required = value ?? false,
                              ),
                              title: const Text('تکمیل این فیلد الزامی است'),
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
                    schemaFields.add(definition);
                  }

                  Navigator.pop(dialogContext, {
                    'code': documentCode.toUpperCase(),
                    'title': title.text.trim(),
                    'category': category.text,
                    'description': description.text.trim().isEmpty
                        ? null
                        : description.text.trim(),
                    'schema': {'fields': schemaFields},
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
      builder: (_) => _FormSubmissionDialog(
        template: template,
        sites: _sites,
        assets: _assets,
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
                              const Card(
                                color: Color(0xFFF2F7F7),
                                child: Padding(
                                  padding: EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'تفاوت قالب و گزارش چیست؟',
                                        style: TextStyle(fontWeight: FontWeight.w800),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        'قالب اجرایی، چک‌لیست و فیلدهایی را تعریف می‌کند که باید ثبت شوند. گزارش ثبت‌شده، نتیجه واقعی یک بازدید یا کار انجام‌شده است که به سایت، تجهیز و در صورت انتخاب، دستورکار متصل می‌شود.',
                                        style: TextStyle(height: 1.65, fontSize: 12),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        'این بخش فعلاً مخزن دفترچه‌های OEM، نقشه‌ها و فایل‌های فنی نیست؛ اینجا قالب‌ها و گزارش‌های اجرای آن‌ها مدیریت می‌شوند.',
                                        style: TextStyle(height: 1.6, fontSize: 11, color: Color(0xFF637780)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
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

  Widget _templateCard(Map<String, dynamic> template) {
    final schema = template['schema'] as Map? ?? const {};
    final fields = schema['fields'] as List? ?? const [];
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
            Text(
              'فیلدهای قابل ثبت: ' + fields.length.toString(),
              style: const TextStyle(
                color: Color(0xFF536F7B),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 11),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: _loading ? null : () => _fillTemplate(template),
                icon: const Icon(Icons.edit_note_rounded),
                label: Text(_submissionActionLabel(template['category'])),
              ),
            ),
          ],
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
    const firstPageCapacity = 12;
    const nextPageCapacity = 17;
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
    return Container(
      constraints: const BoxConstraints(minHeight: 43),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: rowIndex.isEven ? const Color(0xFFF7F8FA) : Colors.white,
        border: Border.all(color: const Color(0xFFCCD2D8), width: 0.6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 235,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black87,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _valueText(values[code]),
              style: const TextStyle(fontSize: 12, color: Colors.black87),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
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
    final siteName = _lookupName(widget.sites, item['siteId']);
    final assetName = _lookupName(widget.assets, item['assetId']);
    final workOrderName = _lookupName(widget.workOrders, item['workOrderId']);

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
                    _metaCell('تاریخ ثبت', _submittedAt()),
                  ],
                ),
                const Divider(height: 1, color: Color(0xFFCCD2D8)),
                Row(
                  children: [
                    _metaCell('شناسه سابقه', item['id'].toString()),
                    _metaCell('ثبت‌کننده', item['submittedByUserId'].toString()),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            index == 0 ? 'نتایج و مقادیر ثبت‌شده' : 'ادامه نتایج و مقادیر ثبت‌شده',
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

class _FormSubmissionDialog extends StatefulWidget {
  const _FormSubmissionDialog({
    required this.template,
    required this.sites,
    required this.assets,
    required this.workOrders,
  });

  final Map<String, dynamic> template;
  final List<Map<String, dynamic>> sites;
  final List<Map<String, dynamic>> assets;
  final List<Map<String, dynamic>> workOrders;

  @override
  State<_FormSubmissionDialog> createState() => _FormSubmissionDialogState();
}

class _FormSubmissionDialogState extends State<_FormSubmissionDialog> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, dynamic> _values = {};
  late String _siteId;
  String? _assetId;
  String? _workOrderId;

  List<Map<String, dynamic>> get _fields {
    final schema = widget.template['schema'] as Map? ?? const {};
    final items = schema['fields'] as List? ?? const [];
    return items.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  @override
  void initState() {
    super.initState();
    _siteId = widget.sites.first['id'].toString();
    for (final field in _fields) {
      final code = field['code'].toString();
      final type = field['dataType'].toString();
      if (type == 'boolean') {
        _values[code] = false;
      } else if (type == 'enum') {
        final options = (field['options'] as List?) ?? const [];
        _values[code] = options.isEmpty ? null : options.first.toString();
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

  Widget _buildField(Map<String, dynamic> field) {
    final code = field['code'].toString();
    final label = field['label'].toString();
    final type = field['dataType'].toString();
    final required = field['required'] == true;
    if (type == 'boolean') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label + (required ? ' *' : '')),
        value: _values[code] as bool? ?? false,
        onChanged: (value) => setState(() => _values[code] = value),
      );
    }
    if (type == 'enum') {
      final options = ((field['options'] as List?) ?? const [])
          .map((item) => item.toString())
          .toList();
      return DropdownButtonFormField<String>(
        initialValue: _values[code] as String?,
        decoration: InputDecoration(labelText: label + (required ? ' *' : '')),
        items: options
            .map((item) => DropdownMenuItem(value: item, child: Text(item)))
            .toList(),
        onChanged: (value) => setState(() => _values[code] = value),
      );
    }
    return TextField(
      controller: _controllers[code],
      keyboardType: type == 'decimal' || type == 'integer'
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label + (required ? ' *' : ''),
        hintText: type == 'date' ? 'YYYY-MM-DD' : null,
      ),
    );
  }

  void _submit() {
    final values = <String, dynamic>{};
    for (final field in _fields) {
      final code = field['code'].toString();
      final type = field['dataType'].toString();
      final required = field['required'] == true;
      final raw = _controllers[code]?.text.trim();
      if (type == 'text' || type == 'date') {
        if ((raw == null || raw.isEmpty) && required) {
          _message('فیلد الزامی «' + field['label'].toString() + '» تکمیل نشده است.');
          return;
        }
        if (raw != null && raw.isNotEmpty) {
          if (type == 'date') {
            final parsed = DateTime.tryParse(raw);
            if (parsed == null || raw.length != 10) {
              _message('تاریخ «' + field['label'].toString() + '» باید به‌صورت YYYY-MM-DD باشد.');
              return;
            }
          }
          values[code] = raw;
        }
      } else if (type == 'decimal') {
        if (raw == null || raw.isEmpty) {
          if (required) {
            _message('فیلد الزامی «' + field['label'].toString() + '» تکمیل نشده است.');
            return;
          }
        } else {
          final number = double.tryParse(raw.replaceAll(',', '.'));
          if (number == null || !number.isFinite) {
            _message('مقدار «' + field['label'].toString() + '» باید عددی باشد.');
            return;
          }
          values[code] = number;
        }
      } else if (type == 'integer') {
        if (raw == null || raw.isEmpty) {
          if (required) {
            _message('فیلد الزامی «' + field['label'].toString() + '» تکمیل نشده است.');
            return;
          }
        } else {
          final number = int.tryParse(raw);
          if (number == null) {
            _message('مقدار «' + field['label'].toString() + '» باید عدد صحیح باشد.');
            return;
          }
          values[code] = number;
        }
      } else if (type == 'boolean') {
        values[code] = _values[code] == true;
      } else if (type == 'enum') {
        final value = _values[code];
        if ((value == null || value.toString().isEmpty) && required) {
          _message('برای «' + field['label'].toString() + '» یک گزینه انتخاب کنید.');
          return;
        }
        if (value != null) values[code] = value;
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

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(
            'ثبت گزارش - ' + widget.template['title'].toString(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: SizedBox(
            width: 560,
            height: 520,
            child: ListView(
              children: [
                const Card(
                  color: Color(0xFFF2F7F7),
                  child: Padding(
                    padding: EdgeInsets.all(11),
                    child: Text(
                      'اینجا نتیجه واقعی بازدید یا کاری را که انجام شده ثبت می‌کنید. این فرم به‌تنهایی دستورکار صادر نمی‌کند یا کار را خاتمه نمی‌دهد؛ برای اتصال سوابق، تجهیز و در صورت وجود دستورکار مربوط را انتخاب کنید.',
                      style: TextStyle(fontSize: 11, height: 1.65),
                    ),
                  ),
                ),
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
                  decoration: const InputDecoration(labelText: 'تجهیز مربوط به این گزارش (اختیاری)'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون انتخاب تجهیز'),
                    ),
                    ...widget.assets
                        .where((item) => item['siteId'].toString() == _siteId &&
                            (_assetId == null || item['id']?.toString() == _assetId))
                        .map((item) => DropdownMenuItem<String?>(
                              value: item['id'].toString(),
                              child: Text(
                                item['code'].toString() + ' - ' + item['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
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
                    labelText: 'دستورکار مربوط به این گزارش (اختیاری)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون اتصال به دستورکار'),
                    ),
                    ...widget.workOrders
                        .where((item) =>
                            item['siteId'].toString() == _siteId &&
                            (_assetId == null ||
                                item['assetId']?.toString() == _assetId))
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
                const Divider(height: 24),
                for (final field in _fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildField(field),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: _submit,
              child: const Text('ثبت گزارش در سوابق'),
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
  }) : dataType = dataTypeValue,
       required = requiredValue {
    code.text = codeValue;
    label.text = labelValue;
    options.text = optionsValue;
  }

  final code = TextEditingController();
  final label = TextEditingController();
  final options = TextEditingController();
  String dataType;
  bool required;

  void dispose() {
    code.dispose();
    label.dispose();
    options.dispose();
  }
}
