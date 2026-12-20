import 'package:material_ui/material_ui.dart';
import 'asset_workbench_page.dart';
import 'api_client.dart';
import 'equipment_starter_catalog.dart';

class AssetRegistryPage extends StatefulWidget {
  const AssetRegistryPage({super.key, this.initialAction});

  /// Optional onboarding action to open after the asset registry is loaded.
  final String? initialAction;

  @override
  State<AssetRegistryPage> createState() => _AssetRegistryPageState();
}

class _AssetRegistryPageState extends State<AssetRegistryPage> {
  final _baseUrlController = TextEditingController(text: DemoApiSession.baseUrl);
  final _tokenController = TextEditingController(text: DemoApiSession.bearerToken);
  final _searchController = TextEditingController();

  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _sites = [];
  List<Map<String, dynamic>> _families = [];
  List<Map<String, dynamic>> _locations = [];
  List<Map<String, dynamic>>? _referenceEquipmentCandidates;
  bool _loading = false;
  String _search = '';
  bool _initialActionHandled = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() => _search = _searchController.text.trim().toLowerCase());
    });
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
    await _runInitialAction();
  }

  Future<void> _runInitialAction() async {
    if (_initialActionHandled || !mounted) return;
    _initialActionHandled = true;
    switch (widget.initialAction) {
      case 'site':
        if (_sites.isEmpty) {
          await _createSite();
        } else {
          _message('سایت فعال سازمان موجود است. برای ثبت سایت دیگر از بخش بانک تجهیزات اقدام کنید.');
        }
        break;
      case 'site':
        if (_sites.isEmpty) {
          await _createSite();
        } else {
          _message('سایت فعال سازمان موجود است.');
        }
        break;
      case 'assistant':
        await _createAssetWithAssistant();
        break;
      case 'functionalLocation':
        if (_sites.isEmpty) {
          _message('برای تعریف مکان عملکردی، ابتدا باید سایت سازمان در سرور ثبت شده باشد.');
        } else {
          await _createFunctionalLocation();
        }
        break;
    }
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _tokenController.dispose();
    _searchController.dispose();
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
      _message('اتصال به بانک تجهیزات برقرار شد.');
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
      final results = await Future.wait([
        api.listAssetRegistry(),
        api.listSites(),
        api.listAssetFamilies(),
      ]);
      final sites = results[1];
      final locationLists = await Future.wait(
        sites.map((site) => api.listFunctionalLocations(site['id'].toString())),
      );
      final locations = <Map<String, dynamic>>[];
      for (var index = 0; index < locationLists.length; index++) {
        for (final location in locationLists[index]) {
          locations.add({...location, 'siteId': sites[index]['id']});
        }
      }
      if (!mounted) return;
      setState(() {
        _assets = results[0];
        _sites = sites;
        _families = results[2];
        _locations = locations;
      });
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createFamily() async {
    final api = _api;
    if (api == null) return;
    final code = TextEditingController();
    final name = TextEditingController();
    final description = TextEditingController();

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تعریف خانوادهٔ جدید تجهیزات'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'کد خانواده *',
                    hintText: 'مثلاً PUMP یا HVAC',
                  ),
                ),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'عنوان خانواده *'),
                ),
                TextField(
                  controller: description,
                  decoration: const InputDecoration(labelText: 'شرح و محدوده کاربرد'),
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
                if (code.text.trim().isEmpty || name.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(dialogContext, {
                  'code': code.text.trim().toUpperCase(),
                  'name': name.text.trim(),
                  'description': description.text.trim().isEmpty
                      ? null
                      : description.text.trim(),
                });
              },
              child: const Text('ثبت خانواده'),
            ),
          ],
        ),
      ),
    );

    code.dispose();
    name.dispose();
    description.dispose();
    if (body == null || !mounted) return;

    setState(() => _loading = true);
    try {
      await api.createAssetFamily(body);
      await _load();
      _message('خانوادهٔ تجهیز ثبت شد. اکنون می‌توانید انواع آن را تعریف کنید.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createType() async {
    final api = _api;
    if (api == null) return;
    if (_families.isEmpty) {
      _message('ابتدا یک خانوادهٔ تجهیز تعریف کنید.');
      return;
    }

    final code = TextEditingController();
    final name = TextEditingController();
    final description = TextEditingController();
    final drafts = <_SchemaFieldDraft>[];
    var familyId = _families.first['id'].toString();

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تعریف نوع تجهیز و مشخصات فنی'),
            content: SizedBox(
              width: 620,
              height: 560,
              child: ListView(
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: familyId,
                    decoration: const InputDecoration(labelText: 'خانواده تجهیز *'),
                    items: _families
                        .map((item) => DropdownMenuItem<String>(
                              value: item['id'].toString(),
                              child: Text(item['name'].toString()),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => familyId = value);
                    },
                  ),
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'کد نوع تجهیز *',
                      hintText: 'مثلاً CENTRIFUGAL',
                    ),
                  ),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'نام نوع تجهیز *'),
                  ),
                  TextField(
                    controller: description,
                    decoration: const InputDecoration(labelText: 'شرح'),
                  ),
                  const Divider(height: 28),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'مشخصات اختصاصی این نوع تجهیز',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => setDialogState(
                          () => drafts.add(_SchemaFieldDraft()),
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('افزودن مشخصه'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (drafts.isEmpty)
                    const Text(
                      'برای مثال، برای پمپ می‌توانید دبی، هد و توان موتور و برای دیگ می‌توانید ظرفیت، فشار طراحی و دمای کاری تعریف کنید.',
                    ),
                  for (var index = 0; index < drafts.length; index++)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text('مشخصه ' + (index + 1).toString())),
                                IconButton(
                                  tooltip: 'حذف مشخصه',
                                  onPressed: () {
                                    setDialogState(() {
                                      drafts.removeAt(index).dispose();
                                    });
                                  },
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                            TextField(
                              controller: drafts[index].code,
                              decoration: const InputDecoration(
                                labelText: 'شناسه انگلیسی *',
                                hintText: 'مثلاً flowM3H',
                              ),
                            ),
                            TextField(
                              controller: drafts[index].label,
                              decoration: const InputDecoration(
                                labelText: 'عنوان فارسی *',
                                hintText: 'مثلاً دبی (مترمکعب بر ساعت)',
                              ),
                            ),
                            DropdownButtonFormField<String>(
                              initialValue: drafts[index].dataType,
                              decoration: const InputDecoration(labelText: 'نوع داده'),
                              items: const [
                                DropdownMenuItem(value: 'text', child: Text('متن')),
                                DropdownMenuItem(value: 'decimal', child: Text('عدد اعشاری')),
                                DropdownMenuItem(value: 'integer', child: Text('عدد صحیح')),
                                DropdownMenuItem(value: 'boolean', child: Text('بله / خیر')),
                                DropdownMenuItem(value: 'date', child: Text('تاریخ')),
                                DropdownMenuItem(value: 'enum', child: Text('فهرست انتخابی')),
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
                                  hintText: 'افقی، عمودی، قابل تنظیم',
                                ),
                              ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: drafts[index].required,
                              onChanged: (value) => setDialogState(
                                () => drafts[index].required = value ?? false,
                              ),
                              title: const Text('الزامی در شناسنامه تجهیز'),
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
                  if (code.text.trim().isEmpty || name.text.trim().isEmpty) {
                    return;
                  }
                  final schemaFields = <Map<String, dynamic>>[];
                  for (final field in drafts) {
                    final fieldCode = field.code.text.trim();
                    final fieldLabel = field.label.text.trim();
                    if (fieldCode.isEmpty || fieldLabel.isEmpty) return;
                    final definition = <String, dynamic>{
                      'code': fieldCode,
                      'label': fieldLabel,
                      'dataType': field.dataType,
                      'required': field.required,
                    };
                    if (field.dataType == 'enum') {
                      final options = field.options.text
                          .split(',')
                          .map((value) => value.trim())
                          .where((value) => value.isNotEmpty)
                          .toList();
                      if (options.isEmpty) return;
                      definition['options'] = options;
                    }
                    schemaFields.add(definition);
                  }
                  Navigator.pop(dialogContext, {
                    'familyId': familyId,
                    'body': {
                      'code': code.text.trim().toUpperCase(),
                      'name': name.text.trim(),
                      'description': description.text.trim().isEmpty
                          ? null
                          : description.text.trim(),
                      'specificationSchema': {'fields': schemaFields},
                    },
                  });
                },
                child: const Text('ثبت نوع تجهیز'),
              ),
            ],
          ),
        ),
      ),
    );

    code.dispose();
    name.dispose();
    description.dispose();
    for (final draft in drafts) {
      draft.dispose();
    }
    if (body == null || !mounted) return;

    setState(() => _loading = true);
    try {
      await api.createAssetType(
        body['familyId'].toString(),
        Map<String, dynamic>.from(body['body'] as Map),
      );
      await _load();
      _message('نوع تجهیز و الگوی مشخصات فنی آن ثبت شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _installStarterCatalog() async {
    final api = _api;
    if (api == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('افزودن کتابخانه پایه تجهیزات'),
          content: const Text(
            'خانواده‌ها و انواع رایج تجهیزات صنعتی همراه با فیلدهای اختصاصی به بانک این سازمان افزوده می‌شوند. داده‌های موجود تغییر نمی‌کنند و موارد تکراری رد می‌شوند.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('افزودن کتابخانه'),
            ),
          ],
        ),
      ),
    );
    if (confirm != true || !mounted) return;

    var addedFamilies = 0;
    var addedTypes = 0;
    var skippedTypes = 0;
    setState(() => _loading = true);
    try {
      final families = await api.listAssetFamilies();
      for (final group in industrialEquipmentStarterCatalog) {
        final familyCode = group['code'].toString();
        Map<String, dynamic>? family;
        for (final item in families) {
          if (item['code'].toString().toUpperCase() == familyCode.toUpperCase()) {
            family = item;
            break;
          }
        }
        if (family == null) {
          family = await api.createAssetFamily({
            'code': familyCode,
            'name': group['name'],
            'description': group['description'],
          });
          families.add(family);
          addedFamilies++;
        }

        final familyId = family['id'].toString();
        final existingTypes = await api.listAssetTypes(familyId);
        for (final rawType in group['types'] as List) {
          final type = Map<String, dynamic>.from(rawType as Map);
          final typeCode = type['code'].toString();
          if (existingTypes.any(
            (item) => item['code'].toString().toUpperCase() == typeCode.toUpperCase(),
          )) {
            skippedTypes++;
            continue;
          }
          await api.createAssetType(familyId, {
            'code': typeCode,
            'name': type['name'],
            'description': type['description'],
            'specificationSchema': {'fields': type['fields']},
          });
          addedTypes++;
        }
      }
      await _load();
      _message(
        'کتابخانه آماده شد: $addedFamilies خانواده و $addedTypes نوع جدید؛ $skippedTypes نوع تکراری رد شد.',
      );
    } catch (error) {
      _message(
        'موارد ثبت‌شده حفظ شده‌اند. برای افزودن موارد باقی‌مانده دوباره اجرا کنید. ' +
            _errorText(error),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createSite() async {
    final api = _api;
    if (api == null) return;
    final code = TextEditingController();
    final name = TextEditingController();
    final description = TextEditingController();
    final timeZone = TextEditingController(text: 'Asia/Tehran');

    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تعریف سایت کارخانه'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'کد سایت *',
                      hintText: 'PLANT-01',
                    ),
                  ),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'نام سایت *'),
                  ),
                  TextField(
                    controller: description,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'شرح / محل سایت'),
                  ),
                  TextField(
                    controller: timeZone,
                    decoration: const InputDecoration(
                      labelText: 'منطقه زمانی (IANA)',
                      hintText: 'Asia/Tehran یا Europe/Berlin',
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
                if (code.text.trim().isEmpty ||
                    name.text.trim().isEmpty ||
                    timeZone.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(dialogContext, {
                  'code': code.text.trim().toUpperCase(),
                  'name': name.text.trim(),
                  'description': description.text.trim().isEmpty
                      ? null
                      : description.text.trim(),
                  'timeZoneId': timeZone.text.trim(),
                });
              },
              child: const Text('ثبت سایت'),
            ),
          ],
        ),
      ),
    );

    code.dispose();
    name.dispose();
    description.dispose();
    timeZone.dispose();
    if (data == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.createSite(data);
      await _load();
      _message('سایت کارخانه ثبت شد. اکنون می‌توانید مکان عملکردی و تجهیزات را تعریف کنید.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createSite() async {
    final api = _api;
    if (api == null) return;
    final code = TextEditingController();
    final name = TextEditingController();
    final description = TextEditingController();
    final timeZone = TextEditingController(text: 'Asia/Tehran');

    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تعریف سایت کارخانه'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'کد سایت *'),
                  ),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'نام سایت *'),
                  ),
                  TextField(
                    controller: description,
                    decoration: const InputDecoration(labelText: 'شرح / محل سایت'),
                    minLines: 2,
                    maxLines: 3,
                  ),
                  TextField(
                    controller: timeZone,
                    decoration: const InputDecoration(
                      labelText: 'منطقه زمانی (IANA)',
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
                if (code.text.trim().isEmpty ||
                    name.text.trim().isEmpty ||
                    timeZone.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(dialogContext, {
                  'code': code.text.trim().toUpperCase(),
                  'name': name.text.trim(),
                  'description': description.text.trim().isEmpty
                      ? null
                      : description.text.trim(),
                  'timeZoneId': timeZone.text.trim(),
                });
              },
              child: const Text('ثبت سایت'),
            ),
          ],
        ),
      ),
    );

    code.dispose();
    name.dispose();
    description.dispose();
    timeZone.dispose();
    if (data == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.createSite(data);
      await _load();
      _message('سایت کارخانه ثبت شد. اکنون مکان عملکردی و تجهیزات را تعریف کنید.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createFunctionalLocation() async {
    final api = _api;
    if (api == null || _sites.isEmpty) return;
    final code = TextEditingController();
    final name = TextEditingController();
    final description = TextEditingController();
    var siteId = _sites.first['id'].toString();
    String? parentLocationId;

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final parentLocations = _locations
              .where((location) =>
                  location['siteId'].toString() == siteId &&
                  location['id'].toString() != parentLocationId)
              .toList();
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('تعریف مکان عملکردی'),
              content: SizedBox(
                width: 520,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: siteId,
                      decoration: const InputDecoration(labelText: 'سایت *'),
                      items: _sites
                          .map((item) => DropdownMenuItem<String>(
                                value: item['id'].toString(),
                                child: Text(item['name'].toString()),
                              ))
                          .toList(),
                      onChanged: (value) => setDialogState(() {
                        if (value != null) {
                          siteId = value;
                          parentLocationId = null;
                        }
                      }),
                    ),
                    TextField(
                      controller: code,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'کد مکان *',
                        hintText: 'مثلاً UTL-BOILER-01',
                      ),
                    ),
                    TextField(
                      controller: name,
                      decoration: const InputDecoration(labelText: 'عنوان مکان *'),
                    ),
                    DropdownButtonFormField<String?>(
                      initialValue: parentLocationId,
                      decoration: const InputDecoration(labelText: 'مکان والد (اختیاری)'),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('بدون والد / سطح اصلی'),
                        ),
                        ...parentLocations.map((item) => DropdownMenuItem<String?>(
                              value: item['id'].toString(),
                              child: Text(
                                item['code'].toString() + ' - ' + item['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                      ],
                      onChanged: (value) =>
                          setDialogState(() => parentLocationId = value),
                    ),
                    TextField(
                      controller: description,
                      minLines: 2,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'شرح'),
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
                    if (code.text.trim().isEmpty || name.text.trim().isEmpty) return;
                    Navigator.pop(dialogContext, {
                      'siteId': siteId,
                      'body': {
                        'code': code.text.trim().toUpperCase(),
                        'name': name.text.trim(),
                        'description': description.text.trim().isEmpty
                            ? null
                            : description.text.trim(),
                        'parentLocationId': parentLocationId,
                      },
                    });
                  },
                  child: const Text('ثبت مکان'),
                ),
              ],
            ),
          );
        },
      ),
    );

    code.dispose();
    name.dispose();
    description.dispose();
    if (body == null || !mounted) return;
    setState(() => _loading = true);
    try {
      await api.createFunctionalLocation(
        body['siteId'].toString(),
        Map<String, dynamic>.from(body['body'] as Map),
      );
      await _load();
      _message('مکان عملکردی در درخت سایت ثبت شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _assetDepth(Map<String, dynamic> asset) {
    var depth = 0;
    var parentId = asset['parentAssetId']?.toString();
    final visited = <String>{asset['id'].toString()};
    while (parentId != null && parentId.isNotEmpty && depth < 20) {
      if (!visited.add(parentId)) break;
      Map<String, dynamic>? parent;
      for (final candidate in _assets) {
        if (candidate['id'].toString() == parentId) {
          parent = candidate;
          break;
        }
      }
      if (parent == null) break;
      depth++;
      parentId = parent['parentAssetId']?.toString();
    }
    return depth;
  }

   String _normalizeEquipmentSearch(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('‌', ' ')
      .replaceAll(RegExp(r'\s+'), ' ');

  Future<Map<String, String>> _ensureReferenceEquipmentType(
    PreventiveMaintenanceApiClient api,
    Map<String, dynamic> familyDefinition,
    Map<String, dynamic> typeDefinition,
  ) async {
    final familyCode = familyDefinition['code'].toString();
    var families = await api.listAssetFamilies();
    Map<String, dynamic>? family;
    for (final item in families) {
      if (item['code'].toString().toUpperCase() == familyCode.toUpperCase()) {
        family = item;
        break;
      }
    }
    if (family == null) {
      try {
        family = await api.createAssetFamily({
          'code': familyCode,
          'name': familyDefinition['name'],
          'description': familyDefinition['description'],
        });
      } on ApiException {
        families = await api.listAssetFamilies();
        for (final item in families) {
          if (item['code'].toString().toUpperCase() == familyCode.toUpperCase()) {
            family = item;
            break;
          }
        }
        if (family == null) rethrow;
      }
    }

    final familyId = family['id'].toString();
    var types = await api.listAssetTypes(familyId);
    Map<String, dynamic>? assetType;
    final typeCode = typeDefinition['code'].toString();
    for (final item in types) {
      if (item['code'].toString().toUpperCase() == typeCode.toUpperCase()) {
        assetType = item;
        break;
      }
    }
    if (assetType == null) {
      try {
        assetType = await api.createAssetType(familyId, {
          'code': typeCode,
          'name': typeDefinition['name'],
          'description': typeDefinition['description'],
          'specificationSchema': {
            'fields': typeDefinition['fields'] as List? ?? const [],
          },
        });
      } on ApiException {
        types = await api.listAssetTypes(familyId);
        for (final item in types) {
          if (item['code'].toString().toUpperCase() == typeCode.toUpperCase()) {
            assetType = item;
            break;
          }
        }
        if (assetType == null) rethrow;
      }
    }

    return {
      'familyId': familyId,
      'typeId': assetType['id'].toString(),
    };
  }

  String _referenceEquipmentIdentity(Map<String, dynamic> item) =>
      item['familyCode'].toString().toUpperCase() +
      '|' +
      item['code'].toString().toUpperCase();

  List<String> _referenceEquipmentKeywords(Map<String, dynamic> item) {
    final key = _referenceEquipmentIdentity(item);
    const aliases = <String, List<String>>{
      'AIR|SCREW-COMPRESSOR': [
        'کمپرسور باد',
        'کمپرسور هوا',
        'کمپرسور اسکرو',
        'کمپرسور هوای فشرده',
        'ایستگاه کمپرسور',
        'air compressor',
        'rotary screw compressor',
        'screw compressor',
      ],
      'AIR|RECIPROCATING-COMPRESSOR': [
        'کمپرسور باد',
        'کمپرسور هوا',
        'کمپرسور پیستونی',
        'کمپرسور رفت و برگشتی',
        'کمپرسور پیستون',
        'piston compressor',
        'reciprocating compressor',
      ],
      'AIR|CENTRIFUGAL-COMPRESSOR': [
        'کمپرسور باد',
        'کمپرسور هوا',
        'کمپرسور سانتریفیوژ',
        'کمپرسور گریز از مرکز',
        'centrifugal compressor',
      ],
      'AIR|AIR-DRYER': [
        'درایر هوا',
        'خشک کن هوا',
        'خشک کن هوای فشرده',
        'air dryer',
      ],
      'AIR|AIR-RECEIVER': [
        'مخزن باد',
        'مخزن هوای فشرده',
        'رسیور هوا',
        'air receiver',
      ],
      'AIR|LINE-FILTER': [
        'فیلتر کمپرسور',
        'فیلتر هوای فشرده',
        'فیلتر خط هوا',
        'air line filter',
      ],
      'ROT|CENTRIFUGAL-PUMP': [
        'پمپ آب',
        'پمپ سانتریفیوژ',
        'پمپ گریز از مرکز',
        'centrifugal pump',
      ],
      'ROT|ELECTRIC-MOTOR': [
        'الکتروموتور',
        'موتور الکتریکی',
        'electric motor',
      ],
      'GEN|DIESEL-GENERATOR': [
        'دیزل ژنراتور',
        'ژنراتور',
        'مولد برق',
        'diesel generator',
      ],
      'BOI|STEAM-BOILER': [
        'دیگ بخار',
        'بویلر',
        'steam boiler',
      ],
      'HVAC|CHILLER': [
        'چیلر',
        'chiller',
      ],
      'FLU|PRESSURE-VESSEL': [
        'مخزن تحت فشار',
        'pressure vessel',
      ],
      'FIR|FIRE-PUMP': [
        'پمپ آتش نشانی',
        'پمپ آتش‌نشانی',
        'fire pump',
      ],
      'LFT|OVERHEAD-CRANE': [
        'جرثقیل سقفی',
        'overhead crane',
      ],
    };
    return aliases[key] ?? const [];
  }

  Future<void> _createAssetWithAssistant() async {
    final api = _api;
    if (api == null) {
      _message('ابتدا به سرویس متصل شوید.');
      return;
    }
    if (_sites.isEmpty) {
      _message('ابتدا سایت کارخانه را تعریف کنید.');
      return;
    }

    var candidates = _referenceEquipmentCandidates;
    if (candidates == null) {
      setState(() => _loading = true);
      try {
        final response = await api.getReferenceEquipmentCatalog();
        final families = (response['families'] as List? ?? const [])
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        candidates = <Map<String, dynamic>>[];
        for (final family in families) {
          final types = (family['types'] as List? ?? const [])
              .map((item) => Map<String, dynamic>.from(item as Map));
          for (final type in types) {
            candidates.add({
              ...type,
              'familyCode': family['code'].toString(),
              'familyName': family['name'].toString(),
              'familyDescription': family['description'].toString(),
            });
          }
        }
        _referenceEquipmentCandidates = candidates;
      } catch (error) {
        _message('دریافت کتابخانه مرجع تجهیزات انجام نشد: ' + _errorText(error));
        return;
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    }
    if (!mounted || candidates.isEmpty) {
      _message('کتابخانه مرجع نوع تجهیز خالی است؛ می‌توانید تجهیز را دستی ثبت کنید.');
      return;
    }

    final query = TextEditingController();
    String? selectedIdentity;
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final normalizedQuery = _normalizeEquipmentSearch(query.text);
          final filtered = candidates!.where((type) {
            if (normalizedQuery.isEmpty) return true;
            final terms = <String>[
              type['name'].toString(),
              type['description'].toString(),
              type['code'].toString(),
              type['familyName'].toString(),
              ..._referenceEquipmentKeywords(type),
            ];
            final queryTokens = normalizedQuery
                .split(' ')
                .where((token) => token.length > 1)
                .toList();
            return terms.any((term) {
              final normalizedTerm = _normalizeEquipmentSearch(term);
              if (normalizedTerm.contains(normalizedQuery) ||
                  normalizedQuery.contains(normalizedTerm)) {
                return true;
              }
              return queryTokens.isNotEmpty &&
                  queryTokens.every((token) => normalizedTerm.contains(token));
            });
          }).toList();

          const featuredTypes = [
            'AIR|SCREW-COMPRESSOR',
            'AIR|RECIPROCATING-COMPRESSOR',
            'AIR|CENTRIFUGAL-COMPRESSOR',
            'ROT|CENTRIFUGAL-PUMP',
            'AIR|AIR-DRYER',
            'AIR|AIR-RECEIVER',
            'GEN|DIESEL-GENERATOR',
            'BOI|STEAM-BOILER',
            'HVAC|CHILLER',
            'FLU|PRESSURE-VESSEL',
          ];
          filtered.sort((left, right) {
            final leftRank = featuredTypes.indexOf(_referenceEquipmentIdentity(left));
            final rightRank = featuredTypes.indexOf(_referenceEquipmentIdentity(right));
            final normalizedLeftRank = leftRank < 0 ? featuredTypes.length : leftRank;
            final normalizedRightRank = rightRank < 0 ? featuredTypes.length : rightRank;
            return normalizedLeftRank.compareTo(normalizedRightRank);
          });
          final matches = normalizedQuery.isEmpty
              ? filtered.take(10).toList()
              : filtered.take(24).toList();
          final identities = matches.map(_referenceEquipmentIdentity).toSet();
          if (selectedIdentity != null &&
              !identities.contains(selectedIdentity)) {
            selectedIdentity = null;
          }

          String cadenceSummary(Map<String, dynamic> type) {
            final planCount =
                (type['suggestedMaintenanceCount'] as num?)?.toInt() ?? 0;
            final formCount =
                (type['suggestedFormCount'] as num?)?.toInt() ?? 0;
            return 'برای این نوع، پیشنهاد مرجع شامل $planCount فعالیت و $formCount قالب مرتبط است. جزئیات فقط پس از ثبت تجهیز و با انتخاب شما نمایش داده می‌شود.';
          }

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('راهنمای هوشمند ایجاد تجهیز'),
              content: SizedBox(
                width: 620,
                height: 610,
                child: ListView(
                  children: [
                    const Text(
                      'نام تجهیز، نوع آن یا عبارتی از پلاک را جست‌وجو کن. پیشنهادها از کتابخانه مرجع خود DABERIA می‌آیند؛ خانواده، مشخصات فنی و وجود برنامه نگهداری مرتبط نیز نمایش داده می‌شود.',
                      style: TextStyle(height: 1.7),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: query,
                      autofocus: true,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'چه تجهیزی می‌خواهی ایجاد کنی؟',
                        hintText: 'مثلاً کمپرسور باد، پمپ آب، دیگ بخار، چیلر',
                        prefixIcon: Icon(Icons.search_rounded),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (normalizedQuery.isEmpty)
                      const Text(
                        'چند پیشنهاد مرجع؛ برای جست‌وجوی نوع‌های دیگر نام تجهیز را وارد کن.',
                        style: TextStyle(fontSize: 11, color: Color(0xFF667C85)),
                      ),
                    if (matches.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(14),
                          child: Text(
                            'نوعی با این عبارت پیدا نشد. می‌توانی از «ثبت دستی / نوع سفارشی» استفاده کنی؛ در این حالت بسته PM مرجع فقط در صورت وجود نوع منطبق نصب خواهد شد.',
                            style: TextStyle(height: 1.7),
                          ),
                        ),
                      ),
                    for (final type in matches)
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          selected: selectedIdentity == _referenceEquipmentIdentity(type),
                          onTap: () => setDialogState(
                            () => selectedIdentity = _referenceEquipmentIdentity(type),
                          ),
                          leading: Icon(
                            selectedIdentity == _referenceEquipmentIdentity(type)
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: const Color(0xFF287B69),
                          ),
                          title: Text(
                            type['name'].toString(),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(type['familyName'].toString() + ' • ' + type['description'].toString()),
                                const SizedBox(height: 6),
                                Text(
                                  'فیلدهای شناسنامه: ' +
                                      ((type['fields'] as List?)?.length ?? 0).toString(),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  type['hasStandardMaintenance'] == true
                                      ? cadenceSummary(type)
                                      : 'برای این نوع هنوز بسته مرجع نگهداری و بازرسی ثبت نشده است؛ می‌توانید بعد از ایجاد تجهیز برنامه اختصاصی بسازید.',
                                  style: TextStyle(
                                    color: type['hasStandardMaintenance'] == true
                                        ? const Color(0xFF287B69)
                                        : const Color(0xFF8A6B36),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if ((type['recommendedSystemComponents'] as List? ?? const []).isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  const Text(
                                    'اجزای همراه پیشنهادی برای بررسی در سطح سامانه:',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF415D68),
                                    ),
                                  ),
                                  for (final rawComponent in (type['recommendedSystemComponents'] as List))
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        '• ' +
                                            rawComponent['role'].toString() +
                                            ' (' +
                                            rawComponent['familyCode'].toString() +
                                            '/' +
                                            rawComponent['typeCode'].toString() +
                                            '): ' +
                                            rawComponent['reason'].toString(),
                                        style: const TextStyle(fontSize: 10, height: 1.5),
                                      ),
                                    ),
                                  const Padding(
                                    padding: EdgeInsets.only(top: 5),
                                    child: Text(
                                      'این اجزا فقط پیشنهاد هستند؛ هرکدام را که واقعاً در کارخانه وجود دارد جداگانه ثبت کن.',
                                      style: TextStyle(
                                        fontSize: 10,
                                        height: 1.5,
                                        color: Color(0xFF8A6B36),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (selectedIdentity != null)
                      const Card(
                        color: Color(0xFFFFF7E8),
                        child: Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            'توجه: تناوب‌ها و فرم‌های مرجع فقط نقطه شروع هستند. پیش از اجرا باید با سازنده، مدل/سریال، شرایط کاری، ساعات کارکرد، الزامات سایت و مقررات محل تطبیق داده شوند. نصب بسته مرجع هیچ دستورکاری صادر نمی‌کند.',
                            style: TextStyle(height: 1.7, fontSize: 11),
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
                OutlinedButton(
                  onPressed: () => Navigator.pop(dialogContext, {'manual': true}),
                  child: const Text('ثبت دستی / نوع سفارشی'),
                ),
                FilledButton(
                  onPressed: selectedIdentity == null
                      ? null
                      : () {
                          for (final type in matches) {
                            if (_referenceEquipmentIdentity(type) == selectedIdentity) {
                              Navigator.pop(dialogContext, type);
                              break;
                            }
                          }
                        },
                  child: const Text('ادامه با پیشنهاد انتخاب‌شده'),
                ),
              ],
            ),
          );
        },
      ),
    );
    query.dispose();
    if (selected == null || !mounted) return;
    if (selected['manual'] == true) {
      await _createAsset();
      return;
    }

    final familyDefinition = {
      'code': selected['familyCode'],
      'name': selected['familyName'],
      'description': selected['familyDescription'],
    };
    setState(() => _loading = true);
    Map<String, String>? selection;
    try {
      selection = await _ensureReferenceEquipmentType(api, familyDefinition, selected);
      await _load();
    } catch (error) {
      _message('آماده‌سازی نوع تجهیز کامل نشد: ' + _errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (!mounted || selection == null) return;

    await _createAsset(
      initialFamilyId: selection['familyId'],
      initialTypeId: selection['typeId'],
      suggestedName: selected['name'].toString(),
      installStandardMaintenanceAfterCreate: selected['hasStandardMaintenance'] == true,
    );
  }

  Future<void> _offerReferenceMaintenance(
    PreventiveMaintenanceApiClient api,
    String assetId, {
    required String assetName,
    required String assetTypeName,
  }) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('پیشنهاد مرجع برای همین تجهیز'),
          content: Text(
            'برای «$assetName» ($assetTypeName) بسته مرجع وجود دارد. می‌توانید همه پیشنهادها را به برنامه‌های خود اضافه کنید، فقط موارد موردنیاز را انتخاب و ویرایش کنید، یا فعلاً هیچ‌کدام را وارد نکنید. هیچ دستورکاری خودکار صادر نمی‌شود.',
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
              child: const Text('بارگذاری کامل بسته'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || choice == 'later' || !mounted) return;

    setState(() => _loading = true);
    try {
      Map<String, dynamic> result;
      if (choice == 'full') {
        result = await api.installStandardMaintenanceForAsset(assetId);
      } else {
        final options = await api.getReferenceMaintenanceOptions(assetId);
        final activities = (options['activities'] as List? ?? const [])
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        if (activities.isEmpty) {
          _message('برای این نوع تجهیز پیشنهاد مرجعی برای بارگذاری وجود ندارد.');
          return;
        }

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
        final selectedCodes = activities
            .map((item) => item['cadenceCode'].toString())
            .toSet();

        final selected = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (dialogContext, setDialogState) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('انتخاب و ویرایش پیشنهادهای این تجهیز'),
                content: SizedBox(
                  width: 650,
                  height: 610,
                  child: ListView(
                    children: [
                      const Text(
                        'فقط مواردی را انتخاب کنید که با مدل، شماره سریال و شرایط واقعی کارکرد تجهیز سازگارند. عنوان و تناوب انتخابی قبل از ایجاد برنامه قابل ویرایش است.',
                        style: TextStyle(fontSize: 11, height: 1.7),
                      ),
                      const SizedBox(height: 10),
                      for (final item in activities)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(11),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: selectedCodes.contains(
                                    item['cadenceCode'].toString(),
                                  ),
                                  onChanged: (value) => setDialogState(() {
                                    final code = item['cadenceCode'].toString();
                                    if (value == true) {
                                      selectedCodes.add(code);
                                    } else {
                                      selectedCodes.remove(code);
                                    }
                                  }),
                                  title: Text(
                                    item['title'].toString(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'قالب مرتبط: ${item['formTitle']}',
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                ),
                                if (item['isOverhaulReview'] == true)
                                  const Text(
                                    'بازنگری مهندسی دامنه اورهال است؛ به معنی سررسید قطعی اورهال نیست.',
                                    style: TextStyle(
                                      color: Color(0xFF94652A),
                                      fontSize: 10,
                                      height: 1.5,
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: titleControllers[
                                      item['cadenceCode'].toString()],
                                  decoration: const InputDecoration(
                                    labelText: 'عنوان در برنامه سازمان',
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: intervalControllers[
                                            item['cadenceCode'].toString()],
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                          labelText: 'فاصله تکرار',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 3,
                                      child: DropdownButtonFormField<String>(
                                        initialValue: frequencyValues[
                                            item['cadenceCode'].toString()],
                                        decoration: const InputDecoration(
                                          labelText: 'واحد تناوب',
                                        ),
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'days',
                                            child: Text('روز'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'weeks',
                                            child: Text('هفته'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'months',
                                            child: Text('ماه'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'years',
                                            child: Text('سال'),
                                          ),
                                        ],
                                        onChanged: (value) {
                                          if (value != null) {
                                            setDialogState(() {
                                              frequencyValues[
                                                  item['cadenceCode']
                                                      .toString()] = value;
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
                    onPressed: selectedCodes.isEmpty
                        ? null
                        : () {
                            final overrides = <Map<String, dynamic>>[];
                            for (final item in activities) {
                              final code = item['cadenceCode'].toString();
                              if (!selectedCodes.contains(code)) continue;
                              final title =
                                  titleControllers[code]!.text.trim();
                              final interval =
                                  int.tryParse(intervalControllers[code]!.text.trim());
                              if (title.isEmpty ||
                                  interval == null ||
                                  interval < 1 ||
                                  interval > 365) {
                                ScaffoldMessenger.of(dialogContext)
                                    .showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'عنوان و فاصله تکرار باید معتبر باشند؛ فاصله از ۱ تا ۳۶۵ است.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              overrides.add({
                                'cadenceCode': code,
                                'title': title,
                                'frequency': frequencyValues[code],
                                'intervalValue': interval,
                              });
                            }
                            Navigator.pop(dialogContext, {
                              'selectedCadenceCodes': selectedCodes.toList(),
                              'overrides': overrides,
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
        result = await api.installStandardMaintenanceForAsset(
          assetId,
          selectedCadenceCodes:
              (selected['selectedCadenceCodes'] as List).cast<String>(),
          overrides: (selected['overrides'] as List)
              .map((item) => Map<String, dynamic>.from(item as Map))
              .toList(),
        );
      }

      final plansCreated = (result['plansCreated'] as num?)?.toInt() ?? 0;
      final formsCreated = (result['formsCreated'] as num?)?.toInt() ?? 0;
      final skipped = (result['skippedExisting'] as num?)?.toInt() ?? 0;
      _message(
        'پیشنهادهای انتخابی وارد برنامه تجهیز شدند: $plansCreated فعالیت و $formsCreated قالب؛ $skipped مورد تکراری رد شد. هیچ دستورکاری صادر نشده است.',
      );
      await _load();
    } catch (error) {
      _message(
        'شناسنامه تجهیز ثبت شده، اما افزودن پیشنهادهای مرجع انجام نشد. ' +
            _errorText(error),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createAsset({
    String? initialFamilyId,
    String? initialTypeId,
    String? suggestedName,
    bool installStandardMaintenanceAfterCreate = false,
  }) async {
    final api = _api;
    if (api == null) {
      _message('ابتدا به سرویس متصل شوید.');
      return;
    }
    if (_sites.isEmpty || _families.isEmpty) {
      _message('برای ثبت تجهیز، ابتدا سایت و خانواده تجهیز تعریف کنید.');
      return;
    }

    var familyId = _families.any(
      (item) => item['id'].toString() == initialFamilyId,
    )
        ? initialFamilyId!
        : _families.first['id'].toString();
    var types = await api.listAssetTypes(familyId);
    if (!mounted) return;
    var typeId = types.any((item) => item['id'].toString() == initialTypeId)
        ? initialTypeId
        : types.isEmpty
            ? null
            : types.first['id'].toString();

    final code = TextEditingController();
    final tag = TextEditingController();
    final name = TextEditingController(text: suggestedName ?? '');
    final manufacturer = TextEditingController();
    final model = TextEditingController();
    final serial = TextEditingController();
    final description = TextEditingController();
    final specificationControllers = <String, TextEditingController>{};
    final booleanValues = <String, bool>{};
    final enumValues = <String, String?>{};
    var siteId = _sites.first['id'].toString();
    var locations = _locations
        .where((location) => location['siteId'].toString() == siteId)
        .toList();
    String? functionalLocationId;
    String? parentAssetId;
    var criticality = 'medium';
    var status = 'inService';
    var loadingTypes = false;

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Map<String, dynamic>? selectedType;
          for (final item in types) {
            if (item['id'].toString() == typeId) selectedType = item;
          }
          final schema = selectedType?['specificationSchema'] as Map? ?? const {};
          final fields = (schema['fields'] as List? ?? const [])
              .map((field) => Map<String, dynamic>.from(field as Map))
              .toList();

          Widget specificationField(Map<String, dynamic> field) {
            final fieldCode = field['code'].toString();
            final label = field['label'].toString() +
                (field['required'] == true ? ' *' : '');
            final dataType = field['dataType'].toString();
            if (dataType == 'boolean') {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label),
                value: booleanValues[fieldCode] ?? false,
                onChanged: (value) =>
                    setDialogState(() => booleanValues[fieldCode] = value),
              );
            }
            if (dataType == 'enum') {
              final options = (field['options'] as List? ?? const [])
                  .map((value) => value.toString())
                  .toList();
              final selected = enumValues[fieldCode] ??
                  (options.isEmpty ? null : options.first);
              return DropdownButtonFormField<String>(
                initialValue: selected,
                decoration: InputDecoration(labelText: label),
                items: options
                    .map((value) => DropdownMenuItem<String>(
                          value: value,
                          child: Text(value),
                        ))
                    .toList(),
                onChanged: (value) =>
                    setDialogState(() => enumValues[fieldCode] = value),
              );
            }
            final controller = specificationControllers.putIfAbsent(
              fieldCode,
              TextEditingController.new,
            );
            final keyboardType = dataType == 'decimal' || dataType == 'integer'
                ? const TextInputType.numberWithOptions(decimal: true)
                : TextInputType.text;
            return TextField(
              controller: controller,
              keyboardType: keyboardType,
              decoration: InputDecoration(
                labelText: label,
                hintText: dataType == 'date' ? 'YYYY-MM-DD' : null,
              ),
            );
          }

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: Text(suggestedName == null ? 'ثبت شناسنامه تجهیز' : 'شناسنامه ' + suggestedName),
              content: SizedBox(
                width: 620,
                height: 600,
                child: ListView(
                  children: [
                    TextField(
                      controller: code,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'کد تجهیز *'),
                    ),
                    TextField(
                      controller: name,
                      decoration: const InputDecoration(labelText: 'نام تجهیز *'),
                    ),
                    TextField(
                      controller: tag,
                      decoration: const InputDecoration(labelText: 'تگ تجهیز'),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: siteId,
                      decoration: const InputDecoration(labelText: 'سایت *'),
                      items: _sites
                          .map((item) => DropdownMenuItem<String>(
                                value: item['id'].toString(),
                                child: Text(item['name'].toString()),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            siteId = value;
                            locations = _locations
                                .where((location) =>
                                    location['siteId'].toString() == siteId)
                                .toList();
                            functionalLocationId = null;
                            parentAssetId = null;
                          });
                        }
                      },
                    ),
                    DropdownButtonFormField<String?>(
                      initialValue: functionalLocationId,
                      decoration: const InputDecoration(
                        labelText: 'مکان عملکردی درخت سایت (اختیاری)',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('بدون مکان مشخص'),
                        ),
                        ...locations.map((item) => DropdownMenuItem<String?>(
                              value: item['id'].toString(),
                              child: Text(
                                item['code'].toString() + ' - ' + item['name'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            )),
                      ],
                      onChanged: (value) =>
                          setDialogState(() => functionalLocationId = value),
                    ),
                    DropdownButtonFormField<String?>(
                      initialValue: parentAssetId,
                      decoration: const InputDecoration(
                        labelText: 'تجهیز والد (برای ساخت درخت تجهیز)',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('بدون والد / تجهیز اصلی'),
                        ),
                        ..._assets
                            .where((item) =>
                                item['siteId'].toString() == siteId &&
                                item['status'] != 'retired')
                            .map((item) => DropdownMenuItem<String?>(
                                  value: item['id'].toString(),
                                  child: Text(
                                    item['code'].toString() + ' - ' + item['name'].toString(),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                )),
                      ],
                      onChanged: (value) =>
                          setDialogState(() => parentAssetId = value),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: familyId,
                      decoration: const InputDecoration(labelText: 'خانواده تجهیز *'),
                      items: _families
                          .map((item) => DropdownMenuItem<String>(
                                value: item['id'].toString(),
                                child: Text(item['name'].toString()),
                              ))
                          .toList(),
                      onChanged: (value) async {
                        if (value == null) return;
                        setDialogState(() {
                          familyId = value;
                          typeId = null;
                          types = [];
                          loadingTypes = true;
                          specificationControllers.clear();
                          booleanValues.clear();
                          enumValues.clear();
                        });
                        try {
                          final nextTypes = await api.listAssetTypes(value);
                          if (!dialogContext.mounted) return;
                          setDialogState(() {
                            types = nextTypes;
                            typeId = nextTypes.isEmpty
                                ? null
                                : nextTypes.first['id'].toString();
                            loadingTypes = false;
                          });
                        } catch (error) {
                          if (dialogContext.mounted) {
                            setDialogState(() => loadingTypes = false);
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              SnackBar(content: Text(_errorText(error))),
                            );
                          }
                        }
                      },
                    ),
                    if (loadingTypes) const LinearProgressIndicator(),
                    DropdownButtonFormField<String?>(
                      initialValue: typeId,
                      decoration: const InputDecoration(labelText: 'نوع تجهیز *'),
                      items: types
                          .map((item) => DropdownMenuItem<String?>(
                                value: item['id'].toString(),
                                child: Text(item['name'].toString()),
                              ))
                          .toList(),
                      onChanged: (value) => setDialogState(() {
                        typeId = value;
                        specificationControllers.clear();
                        booleanValues.clear();
                        enumValues.clear();
                      }),
                    ),
                    if (selectedType == null && !loadingTypes)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('برای این خانواده هنوز نوعی تعریف نشده است. ابتدا از منوی بالای صفحه نوع تجهیز بسازید.'),
                      ),
                    if (fields.isNotEmpty) ...[
                      const Divider(height: 26),
                      Text(
                        'مشخصات فنی ' + selectedType!['name'].toString(),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      for (final field in fields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: specificationField(field),
                        ),
                    ],
                    const Divider(height: 20),
                    TextField(
                      controller: manufacturer,
                      decoration: const InputDecoration(labelText: 'سازنده'),
                    ),
                    TextField(
                      controller: model,
                      decoration: const InputDecoration(labelText: 'مدل'),
                    ),
                    TextField(
                      controller: serial,
                      decoration: const InputDecoration(labelText: 'شماره سریال'),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: criticality,
                      decoration: const InputDecoration(labelText: 'درجه بحرانی‌بودن'),
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('کم')),
                        DropdownMenuItem(value: 'medium', child: Text('متوسط')),
                        DropdownMenuItem(value: 'high', child: Text('زیاد')),
                        DropdownMenuItem(value: 'critical', child: Text('بحرانی')),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => criticality = value);
                      },
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: status,
                      decoration: const InputDecoration(labelText: 'وضعیت تجهیز'),
                      items: const [
                        DropdownMenuItem(value: 'inService', child: Text('در سرویس')),
                        DropdownMenuItem(value: 'standby', child: Text('آماده‌به‌کار')),
                        DropdownMenuItem(value: 'underMaintenance', child: Text('در تعمیر')),
                        DropdownMenuItem(value: 'outOfService', child: Text('خارج از سرویس')),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => status = value);
                      },
                    ),
                    TextField(
                      controller: description,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'شرح و ملاحظات'),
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
                  onPressed: loadingTypes || types.isEmpty || typeId == null
                      ? null
                      : () {
                          if (code.text.trim().isEmpty || name.text.trim().isEmpty) {
                            _message('کد و نام تجهیز برای ایجاد شناسنامه الزامی است.');
                            return;
                          }
                          final specifications = <String, dynamic>{};
                          for (final field in fields) {
                            final fieldCode = field['code'].toString();
                            final dataType = field['dataType'].toString();
                            dynamic value;
                            if (dataType == 'boolean') {
                              value = booleanValues[fieldCode] ?? false;
                            } else if (dataType == 'enum') {
                              value = enumValues[fieldCode] ??
                                  ((field['options'] as List?)?.isNotEmpty == true
                                      ? field['options'][0].toString()
                                      : null);
                            } else {
                              final raw = specificationControllers[fieldCode]?.text.trim() ?? '';
                              if (raw.isEmpty) {
                                if (field['required'] == true) {
                                  _message(
                                    'فیلد الزامی «' +
                                        field['label'].toString() +
                                        '» را از روی پلاک یا مدرک فنی وارد کنید.',
                                  );
                                  return;
                                }
                                continue;
                              }
                              if (dataType == 'decimal') {
                                value = double.tryParse(raw.replaceAll(',', '.'));
                                if (value == null || !(value as double).isFinite) {
                                  _message('فیلد «' + field['label'].toString() + '» باید عدد معتبر باشد.');
                                  return;
                                }
                              } else if (dataType == 'integer') {
                                value = int.tryParse(raw);
                                if (value == null) {
                                  _message('فیلد «' + field['label'].toString() + '» باید عدد صحیح باشد.');
                                  return;
                                }
                              } else if (dataType == 'date') {
                                if (DateTime.tryParse(raw) == null || raw.length != 10) {
                                  _message('تاریخ «' + field['label'].toString() + '» باید به‌صورت YYYY-MM-DD باشد.');
                                  return;
                                }
                                value = raw;
                              } else {
                                value = raw;
                              }
                            }
                            if (value != null) specifications[fieldCode] = value;
                          }

                          Navigator.pop(dialogContext, {
                            'code': code.text.trim().toUpperCase(),
                            'name': name.text.trim(),
                            'siteId': siteId,
                            'assetTypeId': typeId,
                            'functionalLocationId': functionalLocationId,
                            'parentAssetId': parentAssetId,
                            'tagNumber': tag.text.trim().isEmpty ? null : tag.text.trim(),
                            'manufacturer': manufacturer.text.trim().isEmpty ? null : manufacturer.text.trim(),
                            'model': model.text.trim().isEmpty ? null : model.text.trim(),
                            'serialNumber': serial.text.trim().isEmpty ? null : serial.text.trim(),
                            'description': description.text.trim().isEmpty ? null : description.text.trim(),
                            'status': status,
                            'criticality': criticality,
                            'specifications': specifications,
                          });
                        },
                  child: const Text('ثبت تجهیز'),
                ),
              ],
            ),
          );
        },
      ),
    );

    code.dispose();
    tag.dispose();
    name.dispose();
    manufacturer.dispose();
    model.dispose();
    serial.dispose();
    description.dispose();
    for (final controller in specificationControllers.values) {
      controller.dispose();
    }
    if (body == null || !mounted) return;

    setState(() => _loading = true);
    try {
      final createdAsset = await api.createAsset(body);
      await _load();
      _message('شناسنامه تجهیز با مشخصات فنی ثبت شد.');
      if (suggestedName != null && !installStandardMaintenanceAfterCreate) {
        _message(
          'نوع فنی ثبت شد، اما بسته PM مرجع برای این نوع موجود نیست. برنامه اختصاصی را با دفترچه OEM و تأیید مسئول فنی تعریف کنید.',
        );
      }

      if (installStandardMaintenanceAfterCreate && mounted) {
        var assetId = (createdAsset['id'] ?? '').toString();
        if (assetId.isEmpty) {
          final refreshedAssets = await api.listAssetRegistry();
          for (final item in refreshedAssets) {
            if (item['code'].toString() == body['code'].toString()) {
              assetId = item['id'].toString();
              break;
            }
          }
        }

        if (assetId.isEmpty) {
          _message('تجهیز ثبت شد، اما شناسه آن برای نصب بسته مرجع دریافت نشد.');
          return;
        }

        await _offerReferenceMaintenance(
          api,
          assetId,
          assetName: body['name'].toString(),
          assetTypeName: suggestedName ?? 'تجهیز',
        );
      }
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showAssetDetails(Map<String, dynamic> asset) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AssetWorkbenchPage(asset: asset),
      ),
    );
    if (mounted) await _load();
  }


  Widget _assetBadge(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

  Color _assetStatusColor(Object? value) {
    switch (value?.toString()) {
      case 'inService':
        return const Color(0xFF528A69);
      case 'standby':
        return const Color(0xFF4779B9);
      case 'underMaintenance':
        return const Color(0xFFD18B32);
      case 'outOfService':
      case 'retired':
        return const Color(0xFFB95C52);
      default:
        return const Color(0xFF607D8B);
    }
  }

  String _statusLabel(Object? value) {
    switch (value?.toString()) {
      case 'inService':
        return 'در سرویس';
      case 'standby':
        return 'آماده‌به‌کار';
      case 'underMaintenance':
        return 'در تعمیر';
      case 'outOfService':
        return 'خارج از سرویس';
      case 'retired':
        return 'اسقاط‌شده';
      default:
        return value?.toString() ?? 'نامشخص';
    }
  }

  String _criticalityLabel(Object? value) {
    switch (value?.toString()) {
      case 'low':
        return 'کم';
      case 'medium':
        return 'متوسط';
      case 'high':
        return 'زیاد';
      case 'critical':
        return 'بحرانی';
      default:
        return value?.toString() ?? 'نامشخص';
    }
  }

  String _errorText(Object error) =>
      error is ApiException ? error.message : error.toString();

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final apiConnected = _api != null;
    final visibleAssets = _assets.where((asset) {
      if (_search.isEmpty) return true;
      final fields = [
        asset['name'],
        asset['code'],
        asset['tagNumber'],
        asset['serialNumber'],
        asset['manufacturer'],
        asset['model'],
      ];
      return fields.any((value) => value?.toString().toLowerCase().contains(_search) == true);
    }).toList()
      ..sort((left, right) {
        final depthOrder = _assetDepth(left).compareTo(_assetDepth(right));
        return depthOrder != 0
            ? depthOrder
            : left['code'].toString().compareTo(right['code'].toString());
      });

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('بانک تجهیزات و شناسنامه دارایی'),
          actions: [
            if (apiConnected)
              PopupMenuButton<String>(
                tooltip: 'تعریف ساختار تجهیزات',
                onSelected: (value) {
                  if (value == 'assistant') _createAssetWithAssistant();
                  if (value == 'manualAsset') _createAsset();
                  if (value == 'family') _createFamily();
                  if (value == 'type') _createType();
                  if (value == 'catalog') _installStarterCatalog();
                  if (value == 'location') _createFunctionalLocation();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'assistant',
                    child: ListTile(
                      leading: Icon(Icons.auto_awesome_rounded),
                      title: Text('راهنمای هوشمند افزودن تجهیز'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'manualAsset',
                    child: ListTile(
                      leading: Icon(Icons.add_box_outlined),
                      title: Text('ثبت دستی تجهیز'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'family',
                    child: ListTile(
                      leading: Icon(Icons.category_outlined),
                      title: Text('تعریف خانواده تجهیز'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'type',
                    child: ListTile(
                      leading: Icon(Icons.tune),
                      title: Text('تعریف نوع و مشخصات فنی'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'catalog',
                    child: ListTile(
                      leading: Icon(Icons.post_add),
                      title: Text('افزودن کتابخانه پایه تجهیزات'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'location',
                    child: ListTile(
                      leading: Icon(Icons.account_tree_outlined),
                      title: Text('تعریف مکان عملکردی'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            IconButton(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
              tooltip: 'بازخوانی',
            ),
          ],
        ),
        floatingActionButton: apiConnected
            ? FloatingActionButton.extended(
                onPressed: _loading ? null : _createAssetWithAssistant,
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('افزودن هوشمند تجهیز'),
              )
            : null,
        body: SafeArea(
          child: Column(
            children: [
              if (!apiConnected) _connectionPanel(),
              if (_loading) const LinearProgressIndicator(),
              if (DemoApiSession.offlineReadOnlyMode) _offlineCacheBanner(),
              if (apiConnected)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'تجهیزات: ' + _assets.length.toString(),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Text('سایت‌ها: ' + _sites.length.toString()),
                          const SizedBox(width: 12),
                          Text('خانواده‌ها: ' + _families.length.toString()),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: 'جست‌وجوی کد، نام، تگ، مدل یا سریال',
                          suffixIcon: _search.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: _searchController.clear,
                                  icon: const Icon(Icons.clear),
                                ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: apiConnected
                    ? visibleAssets.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                _assets.isEmpty
                                    ? 'هنوز تجهیزی ثبت نشده است. از منوی بالای صفحه خانواده و نوع تجهیز را تعریف کنید و سپس شناسنامه بسازید.'
                                    : 'تجهیزی با عبارت جست‌وجوشده پیدا نشد.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                              itemCount: visibleAssets.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final asset = visibleAssets[index];
                                final depth = _assetDepth(asset);
                                final critical = asset['criticality'] == 'critical' ||
                                    asset['criticality'] == 'high';
                                final accent = critical
                                    ? const Color(0xFFB95C52)
                                    : const Color(0xFF197C83);
                                return Padding(
                                  padding: EdgeInsetsDirectional.only(start: depth * 18.0),
                                  child: Card(
                                    color: Colors.white,
                                    elevation: .7,
                                    shadowColor: const Color(0x120D3142),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(17),
                                      side: const BorderSide(color: Color(0xFFE5ECF0)),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => _showAssetDetails(asset),
                                      child: Padding(
                                        padding: const EdgeInsets.all(13),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 48,
                                              height: 48,
                                              decoration: BoxDecoration(
                                                color: accent.withValues(alpha: .10),
                                                borderRadius: BorderRadius.circular(15),
                                              ),
                                              child: Icon(
                                                critical
                                                    ? Icons.priority_high_rounded
                                                    : Icons.precision_manufacturing_rounded,
                                                color: accent,
                                                size: 25,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    (asset['name'] ?? '').toString(),
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Color(0xFF214653),
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Text(
                                                    'کد: ' + (asset['code'] ?? '-').toString() +
                                                        '  •  تگ: ' + (asset['tagNumber'] ?? '-').toString(),
                                                    style: const TextStyle(
                                                      color: Color(0xFF80949D),
                                                      fontSize: 10,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 7),
                                                  Wrap(
                                                    spacing: 6,
                                                    runSpacing: 5,
                                                    children: [
                                                      _assetBadge(
                                                        _statusLabel(asset['status']),
                                                        _assetStatusColor(asset['status']),
                                                      ),
                                                      _assetBadge(
                                                        _criticalityLabel(asset['criticality']),
                                                        accent,
                                                      ),
                                                      if ((asset['model'] ?? '').toString().isNotEmpty)
                                                        _assetBadge(
                                                          'مدل ' + asset['model'].toString(),
                                                          const Color(0xFF607D8B),
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            const Icon(Icons.chevron_left_rounded, color: Color(0xFF9AAEB6)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          )
                    : const Center(
                        child: Text('برای مشاهده و ثبت تجهیزات، به API متصل شوید.'),
                      ),
              ),
            ],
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
              const Text('اتصال به سرویس مدیریت نگهداری'),
              const SizedBox(height: 8),
              TextField(
                controller: _baseUrlController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'آدرس سرویس API'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _tokenController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'توکن (برای ورود دمو خالی بگذارید)',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loading ? null : _connect,
                child: const Text('ورود دمو و دریافت تجهیزات'),
              ),
            ],
          ),
        ),
      );
}

class _SchemaFieldDraft {
  final code = TextEditingController();
  final label = TextEditingController();
  final options = TextEditingController();
  String dataType = 'text';
  bool required = true;

  void dispose() {
    code.dispose();
    label.dispose();
    options.dispose();
  }
}
