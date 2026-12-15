import 'dart:convert';

import 'package:material_ui/material_ui.dart';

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

  @override
  void initState() {
    super.initState();
    if (DemoApiSession.bearerToken.isNotEmpty) {
      _api = DemoApiSession.client;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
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
      DemoApiSession.configure(url: _baseUrlController.text, token: token);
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
    final api = _api;
    if (api == null) return;
    if (mounted) setState(() => _loading = true);
    try {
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
            title: const Text('طراحی فرم کنترل‌شده و نسخه‌دار'),
            content: SizedBox(
              width: 640,
              height: 600,
              child: ListView(
                children: [
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'کد سند *',
                      hintText: 'مثلاً FM-MNT-001',
                    ),
                  ),
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'عنوان فرم *'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: category.text,
                    decoration: const InputDecoration(labelText: 'نوع سند'),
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
                      labelText: 'هدف فرم / دستورالعمل تکمیل',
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
                    'هر فیلد هنگام تکمیل فرم اعتبارسنجی می‌شود. انتشار مجدد یک کد سند، نسخهٔ جدید می‌سازد و سوابق نسخه‌های قبلی را حفظ می‌کند.',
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
      _message('قالب منتشر شد؛ نسخهٔ قبلی غیرفعال شد و سابقه آن حفظ شد.');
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
      _message('برای ثبت فرم ابتدا باید سایت تعریف شود.');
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
      await api.createFormSubmission(result);
      await _load();
      _message('فرم ثبت شد و در سوابق قابل بازیابی است.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSubmission(Map<String, dynamic> item) {
    final values = item['values'] as Map? ?? const {};
    final pretty = const JsonEncoder.withIndent('  ').convert(values);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          (item['templateTitle'] ?? 'فرم ثبت‌شده').toString(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        content: SizedBox(
          width: 540,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'کد: ' +
                      item['templateCode'].toString() +
                      '  |  نسخه: ' +
                      item['templateVersion'].toString(),
                ),
                const SizedBox(height: 8),
                const Text('پاسخ‌های ثبت‌شده'),
                const SizedBox(height: 6),
                SelectableText(pretty),
              ],
            ),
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
            title: const Text('فرم‌ها و مستندات کنترل‌شده'),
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
                              Text(
                                'قالب‌های فعال (' + _templates.length.toString() + ')',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              if (_templates.isEmpty)
                                const Card(
                                  child: Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text('هنوز قالبی منتشر نشده است. با «قالب جدید» اولین فرم را بسازید.'),
                                  ),
                                ),
                              ..._templates.map(_templateCard),
                              const SizedBox(height: 20),
                              Text(
                                'سوابق تکمیل فرم (' + _submissions.length.toString() + ')',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              if (_submissions.isEmpty)
                                const Card(
                                  child: Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text('هنوز فرمی ثبت نشده است.'),
                                  ),
                                ),
                              ..._submissions.map(_submissionCard),
                              const SizedBox(height: 12),
                              const Text(
                                'نسخهٔ قالب هنگام ثبت فرم ذخیره می‌شود؛ تغییرات بعدی قالب، سوابق قبلی را تغییر نمی‌دهد.',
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

  Widget _templateCard(Map<String, dynamic> template) {
    final schema = template['schema'] as Map? ?? const {};
    final fields = schema['fields'] as List? ?? const [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              (template['title'] ?? '').toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              template['code'].toString() +
                  '  |  نسخه ' +
                  template['version'].toString() +
                  '  |  ' +
                  template['category'].toString(),
            ),
            Text('تعداد فیلدها: ' + fields.length.toString()),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: _loading ? null : () => _fillTemplate(template),
                icon: const Icon(Icons.edit_note),
                label: const Text('تکمیل فرم'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _submissionCard(Map<String, dynamic> item) => Card(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.fact_check_outlined)),
          title: Text((item['templateTitle'] ?? '').toString()),
          subtitle: Text(
            item['templateCode'].toString() +
                ' v' +
                item['templateVersion'].toString() +
                '  |  ' +
                item['submittedAtUtc'].toString(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _showSubmission(item),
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
                child: const Text('ورود دمو و دریافت فرم‌ها'),
              ),
            ],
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
            'تکمیل ' + widget.template['title'].toString(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: SizedBox(
            width: 560,
            height: 520,
            child: ListView(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _siteId,
                  decoration: const InputDecoration(labelText: 'سایت *'),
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
                  decoration: const InputDecoration(labelText: 'تجهیز مرتبط (اختیاری)'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون انتخاب تجهیز'),
                    ),
                    ...widget.assets
                        .where((item) => item['siteId'].toString() == _siteId)
                        .map((item) => DropdownMenuItem<String?>(
                              value: item['id'].toString(),
                              child: Text(
                                item['code'].toString() + ' - ' + item['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                  ],
                  onChanged: (value) => setState(() => _assetId = value),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: _workOrderId,
                  decoration: const InputDecoration(
                    labelText: 'دستورکار مرتبط (اختیاری)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون اتصال به دستورکار'),
                    ),
                    ...widget.workOrders
                        .where((item) => item['siteId'].toString() == _siteId)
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
              child: const Text('ثبت فرم'),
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
