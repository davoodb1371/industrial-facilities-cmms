import 'package:material_ui/material_ui.dart';

import 'api_client.dart';

class PreventiveMaintenancePage extends StatefulWidget {
  const PreventiveMaintenancePage({super.key});

  @override
  State<PreventiveMaintenancePage> createState() =>
      _PreventiveMaintenancePageState();
}

class _PreventiveMaintenancePageState extends State<PreventiveMaintenancePage> {
  final _baseUrlController = TextEditingController(
    text: 'http://127.0.0.1:5080',
  );
  final _tokenController = TextEditingController();
  final _usernameController = TextEditingController(text: 'demo-admin');
  final _passwordController = TextEditingController(text: 'Demo-Only-2026!');

  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _duePlans = [];
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _templates = [];
  String? _assetFilterId;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    DemoApiSession.sessionInvalidations.addListener(_onSessionInvalidated);
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreSession());
  }

  Future<void> _restoreSession() async {
    await DemoApiSession.restoreSession();
    if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
    _baseUrlController.text = DemoApiSession.baseUrl;
    _tokenController.text = DemoApiSession.bearerToken;
    try {
      await _initializeConnection(DemoApiSession.bearerToken);
    } catch (error) {
      if (!mounted) return;
      if (error is ApiException && error.statusCode == 401) {
        _tokenController.clear();
      }
      _showMessage(_friendlyError(error));
    }
  }

  void _onSessionInvalidated() {
    if (!mounted) return;
    setState(() {
      _api = null;
      _plans = [];
      _duePlans = [];
      _assets = [];
      _templates = [];
      _tokenController.clear();
    });
  }

  @override
  void dispose() {
    DemoApiSession.sessionInvalidations.removeListener(_onSessionInvalidated);
    _baseUrlController.dispose();
    _tokenController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _connectWithDemoLogin() async {
    final baseUrl = _baseUrlController.text.trim();
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (baseUrl.isEmpty || username.isEmpty || password.isEmpty) {
      _showMessage('آدرس API، نام کاربری و رمز عبور را وارد کنید.');
      return;
    }

    setState(() => _loading = true);
    try {
      final token = await requestDevelopmentToken(
        baseUrl: baseUrl,
        username: username,
        password: password,
      );
      await _initializeConnection(token);
      _tokenController.text = token;
      _showMessage('ورود موفق بود؛ اطلاعات نمونه دریافت شد.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _connect() async {
    final baseUrl = _baseUrlController.text.trim();
    final token = _tokenController.text.trim();
    if (baseUrl.isEmpty || token.isEmpty) {
      _showMessage('آدرس API و توکن دسترسی را وارد کنید.');
      return;
    }

    setState(() => _loading = true);
    try {
      await _initializeConnection(token);
      _showMessage('اتصال برقرار شد؛ اطلاعات دریافت شد.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _initializeConnection(String token) async {
    await DemoApiSession.configure(
      url: _baseUrlController.text.trim(),
      token: token,
    );
    final client = PreventiveMaintenanceApiClient(
      baseUrl: _baseUrlController.text.trim(),
      bearerToken: token,
    );
    final plans = await client.listPlans();
    final duePlans = await client.listDuePlans();
    final assets = await client.listAssets();
    final templates = await client.listFormTemplates(includeInactive: true);
    if (!mounted) return;
    setState(() {
      _api = client;
      _plans = plans;
      _duePlans = duePlans;
      _assets = assets;
      _templates = templates;
    });
  }

  Future<void> _reload() async {
    final client = _api;
    if (client == null) return;
    setState(() => _loading = true);
    try {
      await _loadData(client);
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadData(PreventiveMaintenanceApiClient client) async {
    DemoApiSession.beginReadCycle();
    final plans = await client.listPlans();
    final duePlans = await client.listDuePlans();
    final assets = await client.listAssets();
    final templates = await client.listFormTemplates(includeInactive: true);
    if (!mounted) return;
    setState(() {
      _plans = plans;
      _duePlans = duePlans;
      _assets = assets;
      _templates = templates;
    });
  }

  Future<void> _installStandardLibraryForSelectedAsset() async {
    final client = _api;
    final assetId = _assetFilterId;
    if (client == null || assetId == null || DemoApiSession.offlineReadOnlyMode) {
      _showMessage('ابتدا یک تجهیز واقعی را انتخاب کنید و اتصال عملیاتی را برقرار نگه دارید.');
      return;
    }
    Map<String, dynamic>? selectedAsset;
    for (final asset in _assets) {
      if (asset['id'].toString() == assetId) {
        selectedAsset = asset;
        break;
      }
    }
    if (selectedAsset == null) {
      _showMessage('تجهیز انتخاب‌شده دیگر در فهرست نیست؛ فهرست را تازه‌سازی کنید.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('افزودن کتابخانه استاندارد برای همین تجهیز'),
        content: Text(
          'تجهیز «${selectedAsset!['code']} — ${selectedAsset['name']}» انتخاب شده است.\n\n'
          'سیستم خانواده و نوع فنی تجهیز را تشخیص می‌دهد و برنامه‌های دوره‌ای، فرم‌ها و چک‌لیست‌های همان نوع را به همین شناسنامه متصل می‌کند.\n\n'
          'تجهیز نمونه جدید ساخته نمی‌شود؛ برنامه‌های موجود نیز تکرار نخواهند شد. تناوب‌ها پیشنهادی‌اند و باید با OEM و مقررات سایت بازبینی شوند. ادامه می‌دهید؟',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بازگشت')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.library_add_check_outlined),
            label: const Text('افزودن برنامه‌های استاندارد'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loading = true);
    try {
      final result = await client.installStandardMaintenanceForAsset(assetId);
      await _loadData(client);
      if (!mounted) return;
      final plansCreated = (result['plansCreated'] as num?)?.toInt() ?? 0;
      final formsCreated = (result['formsCreated'] as num?)?.toInt() ?? 0;
      final skipped = (result['skippedExisting'] as num?)?.toInt() ?? 0;
      _showMessage(
        '$plansCreated برنامه و $formsCreated فرم استاندارد به این تجهیز اضافه شد؛ $skipped مورد تکراری از نو ساخته نشد.',
      );
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor({Map<String, dynamic>? plan}) async {
    final client = _api;
    if (client == null) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _PlanEditorDialog(
        assets: _assets,
        templates: _templates,
        plan: plan,
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _loading = true);
    try {
      if (plan == null) {
        await client.createPlan(result);
        _showMessage('برنامه نگهداری ایجاد شد.');
      } else {
        await client.updatePlan(plan['id'].toString(), result);
        _showMessage('برنامه نگهداری به‌روزرسانی شد.');
      }
      await _loadData(client);
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _generateDue() async {
    final client = _api;
    if (client == null || DemoApiSession.offlineReadOnlyMode) return;
    setState(() => _loading = true);
    try {
      final result = await client.generateDue();
      await _loadData(client);
      final count = (result['generatedCount'] as num?)?.toInt() ?? 0;
      _showMessage(count == 0
          ? 'برنامه‌ای برای تولید خودکار در موعد امروز وجود نداشت؛ برنامه‌های دستی همچنان با دکمه «صدور دستورکار» صادر می‌شوند.'
          : '$count دستورکار بر اساس تاریخ سررسید و تنظیم تولید خودکار ایجاد شد.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _issuePlan(Map<String, dynamic> plan) async {
    final client = _api;
    if (client == null || DemoApiSession.offlineReadOnlyMode) return;
    if (plan['formTemplateId'] == null || _checklistCount(plan) == 0) {
      _showMessage('قبل از صدور، یک چک‌لیست فعال و دارای فعالیت به برنامه متصل کنید.');
      return;
    }
    final dueOn = plan['nextDueOn'].toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('صدور دستورکار از برنامه'),
        content: Text(
          'برنامه «${plan['title']}» برای تجهیز ${_assetLabel(plan['assetId'].toString())} انتخاب شده است.\n\n'
          'سررسید: $dueOn\n'
          'فرم اجرایی: ${_formTemplateLabel(plan['formTemplateId']?.toString())}\n\n'
          'فقط برای همین برنامه یک دستورکار ایجاد می‌شود؛ برنامه‌های دیگر دست‌نخورده می‌مانند. ادامه می‌دهید؟',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بازگشت')),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.assignment_turned_in_outlined),
            label: const Text('صدور همین دستورکار'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      final result = await client.issuePreventivePlanWorkOrder(
        plan['id'].toString(),
        expectedVersion: (plan['version'] as num).toInt(),
      );
      await _loadData(client);
      final order = result['workOrder'] as Map? ?? const {};
      _showMessage('دستورکار ${order['workOrderNumber'] ?? ''} صادر شد. اکنون از بخش «دستورکارها» آن را چاپ یا به تکنسین ارجاع کنید.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _dueStatus(Map<String, dynamic> plan) {
    final value = DateTime.tryParse(plan['nextDueOn'].toString());
    if (value == null) return 'تاریخ نامشخص';
    final due = DateTime(value.year, value.month, value.day);
    final todayValue = DateTime.now();
    final today = DateTime(todayValue.year, todayValue.month, todayValue.day);
    if (due.isBefore(today)) return 'عقب‌افتاده';
    if (due == today) return 'موعد امروز';
    final difference = due.difference(today).inDays;
    return 'در ' + difference.toString() + ' روز آینده';
  }

  int _checklistCount(Map<String, dynamic> plan) {
    final id = plan['formTemplateId']?.toString();
    if (id == null) return 0;
    for (final template in _templates) {
      if (template['id'].toString() != id) continue;
      final schema = template['schema'] as Map? ?? const {};
      return (schema['fields'] as List? ?? const []).length;
    }
    return 0;
  }

  Future<void> _editChecklist(Map<String, dynamic> plan) async {
    final client = _api;
    if (client == null || DemoApiSession.offlineReadOnlyMode) return;
    final id = plan['formTemplateId']?.toString();
    if (id == null) {
      _showMessage('برای این برنامه هنوز چک‌لیست متصل نشده است. ابتدا یک قالب اجرایی در بخش فرم‌ها تعریف کنید.');
      return;
    }
    Map<String, dynamic>? template;
    for (final item in _templates) {
      if (item['id'].toString() == id) {
        template = item;
        break;
      }
    }
    if (template == null || template['isActive'] != true) {
      _showMessage('نسخه فعال چک‌لیست پیدا نشد. یک قالب فعال برای این برنامه انتخاب کنید.');
      return;
    }
    final fields = await showDialog<List<Map<String, dynamic>>>(
      context: context,
      builder: (_) => _ChecklistEditorDialog(template: template!),
    );
    if (fields == null || !mounted) return;
    setState(() => _loading = true);
    try {
      final result = await client.revisePreventivePlanChecklist(
        plan['id'].toString(),
        expectedVersion: (plan['version'] as num).toInt(),
        fields: fields,
      );
      await _loadData(client);
      final revisedTemplate = result['template'] as Map? ?? const {};
      _showMessage('چک‌لیست با نسخه جدید ${revisedTemplate['version'] ?? ''} ذخیره شد؛ نسخه دستورکارهای قبلی حفظ می‌شود.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _togglePlanActive(Map<String, dynamic> plan) async {
    final client = _api;
    if (client == null || DemoApiSession.offlineReadOnlyMode) return;
    final nextActive = plan['isActive'] != true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(nextActive ? 'فعال‌سازی برنامه نگهداری' : 'غیرفعال‌سازی برنامه نگهداری'),
        content: Text(nextActive
            ? 'برنامه «${plan['title']}» دوباره وارد چرخه زمان‌بندی می‌شود.'
            : 'برنامه «${plan['title']}» از چرخه برنامه‌ریزی و تولید خودکار خارج می‌شود. سوابق و دستورکارهای قبلی حذف نخواهند شد.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بازگشت')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(nextActive ? 'فعال‌سازی' : 'غیرفعال‌سازی')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      await client.updatePlan(plan['id'].toString(), {
        'code': plan['code'],
        'title': plan['title'],
        'description': plan['description'],
        'frequency': plan['frequency'],
        'intervalValue': plan['intervalValue'],
        'nextDueOn': plan['nextDueOn'],
        'leadTimeDays': plan['leadTimeDays'],
        'autoGenerateWorkOrder': plan['autoGenerateWorkOrder'] == true,
        'isActive': nextActive,
        'expectedVersion': plan['version'],
        'formTemplateId': plan['formTemplateId'],
      });
      await _loadData(client);
      _showMessage(nextActive ? 'برنامه فعال شد.' : 'برنامه غیرفعال شد؛ سوابق حفظ شدند.');
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showHistory(Map<String, dynamic> plan) async {
    final client = _api;
    if (client == null) return;
    try {
      final history = await client.getHistory(plan['id'].toString());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('سوابق ' + plan['code'].toString()),
          content: SizedBox(
            width: 520,
            height: 320,
            child: history.isEmpty
                ? const Center(
                    child: Text('هنوز دستورکاری از این برنامه تولید نشده است.'),
                  )
                : ListView.separated(
                    itemCount: history.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, index) {
                      final item = history[index];
                      return ListTile(
                        leading: const Icon(Icons.assignment_outlined),
                        title: Text('سررسید: ' + item['dueOn'].toString()),
                        subtitle: Text(
                          'شناسه دستورکار: ' + item['workOrderId'].toString(),
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('بستن'),
            ),
          ],
        ),
      );
    } catch (error) {
      _showMessage(_friendlyError(error));
    }
  }

  String _formTemplateLabel(String? templateId) {
    if (templateId == null || templateId.isEmpty) return 'بدون فرم پیوندشده';
    for (final template in _templates) {
      if (template['id'].toString() == templateId) {
        final inactive = template['isActive'] == true ? '' : ' (نسخه غیرفعال)';
        return template['title'].toString() + inactive;
      }
    }
    return 'قالب فرم موجود نیست';
  }

  String _assetLabel(String assetId) {
    for (final asset in _assets) {
      if (asset['id'].toString() == assetId) {
        return asset['code'].toString() + ' - ' + asset['name'].toString();
      }
    }
    return assetId;
  }

  String _frequencyLabel(String value) {
    switch (value.toLowerCase()) {
      case 'days':
        return 'روز';
      case 'weeks':
        return 'هفته';
      case 'months':
        return 'ماه';
      case 'years':
        return 'سال';
      default:
        return value;
    }
  }

  String _friendlyError(Object error) {
    if (error is ApiException && error.statusCode == 401) {
      if (error.message.contains('نشست')) return error.message;
      return error.message.contains('نام کاربری')
          ? error.message
          : 'توکن معتبر نیست یا منقضی شده است (401). دوباره وارد شوید.';
    }
    if (error is ApiException && error.statusCode == 403) {
      return 'کاربر برای این عملیات در مستأجر جاری مجوز ندارد (403).';
    }
    return error.toString();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('نگهداری پیشگیرانه'),
        actions: [
          if (_api != null) ...[
            IconButton(
              tooltip: 'اجرای بررسی موعد و تولید خودکار دستورکارهای فعال‌شده',
              onPressed: _loading || DemoApiSession.offlineReadOnlyMode ? null : _generateDue,
              icon: const Icon(Icons.event_available_outlined),
            ),
            IconButton(
              tooltip: 'بازخوانی برنامه‌ها و سررسیدها',
              onPressed: _loading ? null : _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: _api == null ? _buildConnectionForm() : _buildWorkspace(),
      ),
      floatingActionButton: _api == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _loading ? null : () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('برنامه جدید'),
            ),
    );
  }

  Widget _buildConnectionForm() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.settings_ethernet, size: 42),
                  const SizedBox(height: 12),
                  Text(
                    'اتصال به سرویس CMMS',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _baseUrlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'آدرس سرویس API',
                      hintText: 'http://127.0.0.1:5080',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _usernameController,
                    decoration: const InputDecoration(
                      labelText: 'نام کاربری مدیر نمونه',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    maxLines: 1,
                    decoration: const InputDecoration(
                      labelText: 'رمز عبور مدیر نمونه',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _loading ? null : _connectWithDemoLogin,
                    icon: const Icon(Icons.login),
                    label: const Text('ورود دمو و دریافت اطلاعات'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'ورود دمو فقط در بسته محلی ویندوز فعال است و برای استفاده عملیاتی یا شبکه کارخانه نیست.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    title: const Text('اتصال با توکن دستی (سرور عملیاتی)'),
                    children: [
                      TextField(
                        controller: _tokenController,
                        obscureText: true,
                        maxLines: 1,
                        decoration: const InputDecoration(
                          labelText: 'توکن دسترسی (Bearer)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _loading ? null : _connect,
                        icon: const Icon(Icons.link),
                        label: const Text('اتصال با توکن'),
                      ),
                    ],
                  ),
                  if (_loading) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspace() {
    final dueIds = _duePlans.map((plan) => plan['id'].toString()).toSet();
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          if (_loading) const LinearProgressIndicator(),
          if (DemoApiSession.offlineReadOnlyMode)
            const Card(
              color: Color(0xFFFFF3CD),
              child: ListTile(
                dense: true,
                leading: Icon(Icons.cloud_off_outlined),
                title: Text('حالت آفلاین — برنامه‌ها از آخرین داده‌های ذخیره‌شده‌اند.'),
                subtitle: Text('ایجاد برنامه و تولید دستورکار نیاز به اتصال دارد.'),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                alignment: WrapAlignment.spaceAround,
                spacing: 24,
                runSpacing: 12,
                children: [
                  _SummaryValue(label: 'کل برنامه‌ها', value: _plans.length),
                  _SummaryValue(
                    label: 'نزدیک به سررسید',
                    value: _duePlans.length,
                  ),
                  _SummaryValue(
                    label: 'تجهیزات قابل انتخاب',
                    value: _assets.length,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: DropdownButtonFormField<String?>(
                initialValue: _assetFilterId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'انتخاب تجهیز برای مشاهده برنامه‌ها و بازرسی‌ها',
                  border: InputBorder.none,
                ),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('همه تجهیزات')),
                  ..._assets.map((asset) => DropdownMenuItem<String?>(
                    value: asset['id'].toString(),
                    child: Text(asset['code'].toString() + ' — ' + asset['name'].toString(), overflow: TextOverflow.ellipsis),
                  )),
                ],
                onChanged: (value) => setState(() => _assetFilterId = value),
              ),
            ),
          ),
          if (_assetFilterId != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: OutlinedButton.icon(
                onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                    ? null
                    : _installStandardLibraryForSelectedAsset,
                icon: const Icon(Icons.library_add_check_outlined),
                label: const Text('افزودن برنامه‌ها و چک‌لیست‌های استاندارد برای همین تجهیز'),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'برای نصب برنامه‌های آماده، یک تجهیز مشخص را از فهرست بالا انتخاب کنید.',
                style: TextStyle(fontSize: 10, color: Color(0xFF738A94)),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'برنامه‌ها و بازرسی‌های تعریف‌شده',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const Text('صدور فقط برای برنامه انتخاب‌شده', style: TextStyle(fontSize: 10, color: Color(0xFF738A94))),
            ],
          ),
          if (_plans.where((plan) => _assetFilterId == null || plan['assetId'].toString() == _assetFilterId).isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _plans.isEmpty
                      ? 'برنامه‌ای ثبت نشده است. برای شروع، «برنامه جدید» را انتخاب کنید.'
                      : 'برای این تجهیز هنوز برنامه PM یا بازرسی تعریف نشده است. از دکمه «افزودن برنامه‌ها و چک‌لیست‌های استاندارد» برای نصب بسته نوع تجهیز استفاده کنید یا یک برنامه اختصاصی بسازید.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ..._plans.where((plan) => _assetFilterId == null || plan['assetId'].toString() == _assetFilterId).map((plan) {
            final assetId = plan['assetId'].toString();
            final frequency = plan['frequency'].toString();
            final isDue = dueIds.contains(plan['id'].toString());
            final title =
                plan['title'].toString() + ' (' + plan['code'].toString() + ')';
            final subtitle =
                _assetLabel(assetId) +
                '\nسررسید بعدی: ' +
                plan['nextDueOn'].toString() +
                ' | هر ' +
                plan['intervalValue'].toString() +
                ' ' +
                _frequencyLabel(frequency) +
                '\nموعد: ' + _dueStatus(plan) +
                ' | چک‌لیست: ' + _checklistCount(plan).toString() + ' فعالیت' +
                '\nفرم اجرایی: ' +
                _formTemplateLabel(plan['formTemplateId']?.toString()) +
                '\nتولید خودکار دستورکار: ' + (plan['autoGenerateWorkOrder'] == true ? 'فعال' : 'خاموش') +
                (plan['isActive'] == true ? '' : ' | غیرفعال');
            final accent = isDue
                ? const Color(0xFFD18B32)
                : const Color(0xFF4779B9);
            return Card(
              color: Colors.white,
              elevation: .7,
              shadowColor: const Color(0x120D3142),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(17)),
                side: BorderSide(color: accent.withValues(alpha: .20)),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                isThreeLine: true,
                leading: Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    isDue ? Icons.warning_amber_rounded : Icons.calendar_month_rounded,
                    color: accent,
                  ),
                ),
                title: Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF214653),
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFF738A94),
                      fontSize: 11,
                      height: 1.65,
                    ),
                  ),
                ),
                trailing: SizedBox(
                  width: 158,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (plan['isActive'] == true)
                        FilledButton.tonalIcon(
                          onPressed: _loading ? null : () => _issuePlan(plan),
                          icon: const Icon(Icons.assignment_turned_in_outlined, size: 15),
                          label: const Text('صدور دستورکار', style: TextStyle(fontSize: 10)),
                        ),
                      if (plan['isActive'] == true && plan['formTemplateId'] != null)
                        OutlinedButton.icon(
                          onPressed: _loading ? null : () => _editChecklist(plan),
                          icon: const Icon(Icons.checklist_outlined, size: 15),
                          label: const Text('ویرایش چک‌لیست', style: TextStyle(fontSize: 9)),
                        ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'سوابق اجرای این برنامه',
                            onPressed: () => _showHistory(plan),
                            icon: const Icon(Icons.history_rounded),
                          ),
                          IconButton(
                            tooltip: 'ویرایش تاریخ، تناوب و تولید خودکار',
                            onPressed: _loading ? null : () => _openEditor(plan: plan),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            tooltip: plan['isActive'] == true ? 'غیرفعال‌سازی برنامه' : 'فعال‌سازی برنامه',
                            onPressed: _loading || DemoApiSession.offlineReadOnlyMode
                                ? null
                                : () => _togglePlanActive(plan),
                            icon: Icon(
                              plan['isActive'] == true ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
                              color: plan['isActive'] == true ? const Color(0xFFB36B36) : const Color(0xFF16836D),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                onTap: () => _showHistory(plan),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _ChecklistEditorDialog extends StatefulWidget {
  const _ChecklistEditorDialog({required this.template});
  final Map<String, dynamic> template;

  @override
  State<_ChecklistEditorDialog> createState() => _ChecklistEditorDialogState();
}

class _ChecklistEditorDialogState extends State<_ChecklistEditorDialog> {
  late final List<Map<String, dynamic>> _allFields;
  late final Set<String> _included;
  final _newTaskController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final schema = widget.template['schema'] as Map? ?? const {};
    _allFields = (schema['fields'] as List? ?? const [])
        .map((field) => Map<String, dynamic>.from(field as Map))
        .toList();
    _included = _allFields.map((field) => field['code'].toString()).toSet();
  }

  @override
  void dispose() {
    _newTaskController.dispose();
    super.dispose();
  }

  void _addTask() {
    final label = _newTaskController.text.trim();
    if (label.isEmpty) return;
    final code = 'userTask${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _allFields.add({
        'code': code,
        'label': label,
        'dataType': 'text',
        'required': true,
      });
      _included.add(code);
      _newTaskController.clear();
    });
  }

  void _save() {
    final fields = _allFields
        .where((field) => _included.contains(field['code'].toString()))
        .map((field) => Map<String, dynamic>.from(field))
        .toList(growable: false);
    if (fields.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حداقل یک فعالیت باید در چک‌لیست باقی بماند.')),
      );
      return;
    }
    Navigator.of(context).pop(fields);
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('بازبینی چک‌لیست — ${widget.template['title']}'),
          content: SizedBox(
            width: 620,
            height: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'کد ${widget.template['code']} • نسخه فعلی ${widget.template['version']}',
                  style: const TextStyle(fontSize: 10, color: Color(0xFF71858E)),
                ),
                const SizedBox(height: 7),
                const Text(
                  'فعالیت‌های موردنیاز را علامت بزن یا از فهرست خارج کن. فعالیت جدید هم می‌توانی اضافه کنی. با ذخیره، نسخه جدید چک‌لیست برای دستورکارهای بعدی منتشر می‌شود و برگه‌ها/سوابق قبلی تغییر نمی‌کنند.',
                  style: TextStyle(fontSize: 10, height: 1.6),
                ),
                const Divider(height: 20),
                Expanded(
                  child: ListView(
                    children: [
                      for (final field in _allFields)
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: _included.contains(field['code'].toString()),
                          title: Text(field['label'].toString(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            (field['required'] == true ? 'الزامی • ' : 'اختیاری • ') + field['dataType'].toString(),
                            style: const TextStyle(fontSize: 9),
                          ),
                          onChanged: (value) => setState(() {
                            final code = field['code'].toString();
                            if (value == true) {
                              _included.add(code);
                            } else {
                              _included.remove(code);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newTaskController,
                        decoration: const InputDecoration(
                          labelText: 'عنوان فعالیت جدید',
                          hintText: 'مثلاً کنترل افت فشار فیلتر',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _addTask(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: 'افزودن فعالیت',
                      onPressed: _addTask,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.publish_outlined),
              label: const Text('انتشار نسخه جدید'),
            ),
          ],
        ),
      );
}

class _PlanEditorDialog extends StatefulWidget {
  const _PlanEditorDialog({
    required this.assets,
    required this.templates,
    this.plan,
  });

  final List<Map<String, dynamic>> assets;
  final List<Map<String, dynamic>> templates;
  final Map<String, dynamic>? plan;

  @override
  State<_PlanEditorDialog> createState() => _PlanEditorDialogState();
}

class _PlanEditorDialogState extends State<_PlanEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _intervalController;
  late final TextEditingController _dueDateController;
  late final TextEditingController _leadTimeController;

  String _frequency = 'months';
  String? _assetId;
  String? _formTemplateId;
  bool _isActive = true;
  bool _autoGenerateWorkOrder = false;

  bool get _isEditing => widget.plan != null;

  @override
  void initState() {
    super.initState();
    final plan = widget.plan;
    _codeController = TextEditingController(
      text: plan?['code']?.toString() ?? '',
    );
    _titleController = TextEditingController(
      text: plan?['title']?.toString() ?? '',
    );
    _descriptionController = TextEditingController(
      text: plan?['description']?.toString() ?? '',
    );
    _intervalController = TextEditingController(
      text: plan?['intervalValue']?.toString() ?? '1',
    );
    _dueDateController = TextEditingController(
      text:
          plan?['nextDueOn']?.toString() ??
          DateTime.now().toIso8601String().substring(0, 10),
    );
    _leadTimeController = TextEditingController(
      text: plan?['leadTimeDays']?.toString() ?? '7',
    );
    _frequency = plan?['frequency']?.toString() ?? 'months';
    _assetId = plan?['assetId']?.toString();
    _formTemplateId = plan?['formTemplateId']?.toString();
    if (_assetId == null && widget.assets.isNotEmpty) {
      _assetId = widget.assets.first['id'].toString();
    }
    _isActive = plan?['isActive'] as bool? ?? true;
    _autoGenerateWorkOrder = plan?['autoGenerateWorkOrder'] as bool? ?? false;
  }

  @override
  void dispose() {
    _codeController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _intervalController.dispose();
    _dueDateController.dispose();
    _leadTimeController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_autoGenerateWorkOrder) {
      final selected = widget.templates.where((item) => item['id'].toString() == _formTemplateId && item['isActive'] == true);
      if (selected.isEmpty ||
          (((selected.first['schema'] as Map?)?['fields'] as List?) ?? const []).isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('برای تولید خودکار، یک چک‌لیست فعال و دارای حداقل یک آیتم انتخاب کنید.')),
        );
        return;
      }
    }
    final date = DateTime.tryParse(_dueDateController.text.trim());
    if (date == null) return;
    final dueDate = date.toIso8601String().substring(0, 10);
    final data = <String, dynamic>{
      'code': _codeController.text.trim(),
      'title': _titleController.text.trim(),
      'description': _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      'frequency': _frequency,
      'intervalValue': int.parse(_intervalController.text),
      'leadTimeDays': int.parse(_leadTimeController.text),
      'autoGenerateWorkOrder': _autoGenerateWorkOrder,
      'formTemplateId': _formTemplateId,
      if (_isEditing) 'isActive': _isActive,
      if (_isEditing) 'expectedVersion': widget.plan!['version'],
      if (_isEditing) 'nextDueOn': dueDate,
      if (!_isEditing) 'firstDueOn': dueDate,
      if (!_isEditing) 'assetId': _assetId,
    };
    Navigator.of(context).pop(data);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'ویرایش برنامه نگهداری' : 'برنامه نگهداری جدید'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _codeController,
                  decoration: const InputDecoration(
                    labelText: 'کد برنامه',
                    hintText: 'PM-PUMP-01',
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty || text.length > 40) {
                      return 'کد الزامی و حداکثر ۴۰ نویسه است.';
                    }
                    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(text)) {
                      return 'فقط حروف لاتین، عدد و . _ - مجاز است.';
                    }
                    return null;
                  },
                ),
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'عنوان برنامه'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'عنوان الزامی است.'
                      : null,
                ),
                if (!_isEditing)
                  DropdownButtonFormField<String>(
                    initialValue: _assetId,
                    decoration: const InputDecoration(labelText: 'تجهیز'),
                    items: widget.assets
                        .map(
                          (asset) => DropdownMenuItem<String>(
                            value: asset['id'].toString(),
                            child: Text(
                              asset['code'].toString() +
                                  ' - ' +
                                  asset['name'].toString(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => _assetId = value),
                    validator: (value) => value == null
                        ? 'ابتدا یک تجهیز فعال انتخاب کنید.'
                        : null,
                  ),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(labelText: 'شرح'),
                  maxLines: 2,
                ),
                DropdownButtonFormField<String?>(
                  initialValue: _formTemplateId,
                  decoration: const InputDecoration(
                    labelText: 'فرم و چک‌لیست اجرایی مرتبط',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون فرم پیوندشده'),
                    ),
                    ...widget.templates
                        .where((template) =>
                            template['isActive'] == true ||
                            template['id'].toString() == _formTemplateId)
                        .map((template) {
                      final active = template['isActive'] == true;
                      return DropdownMenuItem<String?>(
                        value: template['id'].toString(),
                        enabled: active,
                        child: Text(
                          template['title'].toString() +
                              (active ? '' : ' (نسخه غیرفعال؛ فقط سابقه)'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                  ],
                  onChanged: (value) => setState(() => _formTemplateId = value),
                ),
                DropdownButtonFormField<String>(
                  initialValue: _frequency,
                  decoration: const InputDecoration(labelText: 'تناوب'),
                  items: const [
                    DropdownMenuItem(value: 'days', child: Text('روز')),
                    DropdownMenuItem(value: 'weeks', child: Text('هفته')),
                    DropdownMenuItem(value: 'months', child: Text('ماه')),
                    DropdownMenuItem(value: 'years', child: Text('سال')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _frequency = value);
                  },
                ),
                TextFormField(
                  controller: _intervalController,
                  decoration: const InputDecoration(labelText: 'فاصله تناوب'),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    final number = int.tryParse(value ?? '');
                    return number == null || number < 1 || number > 365
                        ? 'عدد باید بین ۱ تا ۳۶۵ باشد.'
                        : null;
                  },
                ),
                TextFormField(
                  controller: _dueDateController,
                  decoration: const InputDecoration(
                    labelText: 'تاریخ اولین / سررسید بعدی',
                    hintText: '2027-03-31',
                  ),
                  validator: (value) {
                    return DateTime.tryParse(value?.trim() ?? '') == null
                        ? 'تاریخ را با قالب YYYY-MM-DD وارد کنید.'
                        : null;
                  },
                ),
                TextFormField(
                  controller: _leadTimeController,
                  decoration: const InputDecoration(
                    labelText: 'هشدار چند روز قبل از سررسید',
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    final number = int.tryParse(value ?? '');
                    return number == null || number < 0 || number > 365
                        ? 'عدد باید بین ۰ تا ۳۶۵ باشد.'
                        : null;
                  },
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _autoGenerateWorkOrder,
                  onChanged: (value) => setState(() => _autoGenerateWorkOrder = value ?? false),
                  title: const Text('تولید خودکار دستورکار در تاریخ سررسید'),
                  subtitle: const Text(
                    'پس از روشن‌کردن این گزینه، سامانه در تاریخ محلی سایت یک دستورکار با همین چک‌لیست می‌سازد. برنامه‌های موجود به‌صورت پیش‌فرض خاموش می‌مانند.',
                    style: TextStyle(fontSize: 10, height: 1.5),
                  ),
                ),
                if (_isEditing)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('برنامه فعال باشد'),
                    value: _isActive,
                    onChanged: (value) =>
                        setState(() => _isActive = value ?? false),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(onPressed: _save, child: const Text('ذخیره')),
      ],
    );
  }
}
