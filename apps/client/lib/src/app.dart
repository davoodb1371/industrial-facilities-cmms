import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'access_management_page.dart';
import 'api_client.dart';
import 'oidc_auth_service.dart';
import 'asset_registry_page.dart';
import 'equipment_setup_page.dart';
import 'dashboard_visuals.dart';
import 'guided_setup_page.dart';
import 'onboarding_settings_page.dart';
import 'workflow_guide_page.dart';
import 'reports_page.dart';
import 'work_orders_page.dart';

class AppHomePage extends StatefulWidget {
  const AppHomePage({super.key});

  @override
  State<AppHomePage> createState() => _AppHomePageState();
}

class _AppHomePageState extends State<AppHomePage> {
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _orders = [];
  Map<String, dynamic> _onboarding = {};
  bool _canManageOnboarding = false;
  bool _onboardingLoaded = false;
  String? _onboardingError;
  bool _loading = false;
  bool _connected = false;
  DateTime? _lastUpdated;
  bool _sessionAvailable = false;
  bool _authBusy = false;
  String? _authError;
  final TextEditingController _issuerController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) _issuerController.text = DemoApiSession.baseUrl;
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreDashboard());
  }

  Future<void> _restoreDashboard() async {
    final restored = await DemoApiSession.restoreSession();
    if (!mounted) return;
    setState(() => _sessionAvailable = restored);
    if (restored) {
      if (_issuerController.text.trim().isEmpty) _issuerController.text = DemoApiSession.baseUrl;
      await _loadDashboard();
    }
  }

  Future<void> _signIn() async {
    final issuer = _issuerController.text.trim();
    if (issuer.isEmpty) {
      setState(() => _authError = 'نشانی سرور سازمان را وارد کنید.');
      return;
    }
    setState(() { _authBusy = true; _authError = null; });
    try {
      final tokens = await DaberiaOidcAuthService.authorize(issuer);
      await DemoApiSession.configureOidc(issuer: issuer, tokens: tokens);
      if (!mounted) return;
      setState(() => _sessionAvailable = true);
      await _loadDashboard();
    } catch (error) {
      if (mounted) setState(() => _authError = error.toString());
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _signInLocalDemo() async {
    final url = _issuerController.text.trim();
    if (!DemoApiSession.canUseLocalDemoAt(url)) {
      setState(() => _authError = 'ورود دمو فقط به API محلی ویندوز در 127.0.0.1:5080 مجاز است.');
      return;
    }
    setState(() { _authBusy = true; _authError = null; });
    try {
      final token = await requestDevelopmentToken(
        baseUrl: url,
        username: 'demo-admin',
        password: 'Demo-Only-2026!',
      );
      await DemoApiSession.configure(url: url, token: token, localDemo: true);
      if (!mounted) return;
      setState(() => _sessionAvailable = true);
      await _loadDashboard();
    } catch (error) {
      if (mounted) setState(() => _authError = error.toString());
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _signOut() async {
    final serverRevoked = await DemoApiSession.signOut();
    if (!mounted) return;
    setState(() {
      _sessionAvailable = false;
      _connected = false;
      _assets = [];
      _orders = [];
      _onboarding = {};
      _onboardingLoaded = false;
      _lastUpdated = null;
    });
    if (!serverRevoked && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نشست از این دستگاه پاک شد، اما سرور در دسترس نبود و ابطال آنلاین تأیید نشد.'),
        ),
      );
    }
  }

  @override
  void dispose() {
    _issuerController.dispose();
    super.dispose();
  }

  Widget _authenticationGate(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFDCE6EA)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.factory_rounded, size: 44, color: Color(0xFF16877F)),
                  const SizedBox(height: 12),
                  const Text(
                    'ورود به DABERIA',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'برای دسترسی به اطلاعات کارخانه، به سرور سازمان خود متصل شوید.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: _issuerController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'نشانی سرور سازمان',
                      hintText: 'https://cmms.example.com',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() => _authError = null),
                  ),
                  if (_authError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _authError!,
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 18),
                  ElevatedButton.icon(
                    onPressed: _authBusy ? null : _signIn,
                    icon: _authBusy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.lock_open_rounded),
                    label: const Text('ورود سازمانی امن'),
                  ),
                  if (Platform.isWindows && DemoApiSession.canUseLocalDemoAt(_issuerController.text)) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _authBusy ? null : _signInLocalDemo,
                      icon: const Icon(Icons.developer_mode_rounded),
                      label: const Text('ورود دمو محلی (توسعه)'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );

  Future<void> _loadDashboard() async {
    if (DemoApiSession.bearerToken.isEmpty) {
      await DemoApiSession.restoreSession();
    }
    if (DemoApiSession.bearerToken.isEmpty || !mounted) return;
    DemoApiSession.beginReadCycle();
    setState(() => _loading = true);
    try {
      final api = DemoApiSession.client;
      setState(() {
        _onboardingLoaded = false;
        _onboardingError = null;
      });
      final results = await Future.wait([
        api.listAssetRegistry(),
        api.listWorkOrders(includeClosed: true),
        api.getOnboardingSetup(),
      ]);
      if (!mounted) return;
      setState(() {
        _assets = results[0] as List<Map<String, dynamic>>;
        _orders = results[1] as List<Map<String, dynamic>>;
        _onboarding = results[2] as Map<String, dynamic>;
        _canManageOnboarding = _onboarding['canManageSettings'] == true;
        _onboardingLoaded = true;
        _connected = !DemoApiSession.offlineReadOnlyMode;
        _lastUpdated = DateTime.now();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _connected = false;
        _onboardingLoaded = false;
        _onboardingError = 'دریافت وضعیت راه‌اندازی سازمان ممکن نشد. اتصال را بررسی و دوباره تلاش کنید.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _countWhere(bool Function(Map<String, dynamic>) predicate) =>
      _orders.where(predicate).length;

  List<String> get _requiredSetupSteps =>
      (_onboarding['requiredSteps'] as List? ?? const [])
          .map((step) => step.toString())
          .toList();

  Map<String, bool> get _setupCompletion {
    final raw = _onboarding['completion'] as Map? ?? const {};
    return {
      for (final entry in raw.entries) entry.key.toString(): entry.value == true,
    };
  }

  bool get _guidedSetupComplete => _onboardingLoaded &&
      _requiredSetupSteps.every((step) => _setupCompletion[step] == true);

  Widget _pageForSetupStep(String step) {
    switch (step) {
      case 'workflowGuide':
        return WorkflowGuidePage(
          onComplete: () async {
            await DemoApiSession.client.acknowledgeWorkflowGuide();
            if (mounted) await _loadDashboard();
          },
        );
      case 'site':
        return const AssetRegistryPage(initialAction: 'site');
      case 'functionalLocation':
        return const AssetRegistryPage(initialAction: 'functionalLocation');
      case 'asset':
        return const AssetRegistryPage(initialAction: 'assistant');
      case 'assetTree':
        return EquipmentSetupPage(
          assets: _assets,
          title: 'درخت تجهیزات',
          description: 'تجهیز اصلی را انتخاب کنید تا ساختار والد/زیرتجهیزات آن را ببینید و تکمیل کنید.',
          initialTabIndex: 1,
        );
      case 'bom':
        return EquipmentSetupPage(
          assets: _assets,
          title: 'BOM تجهیز',
          description: 'یک تجهیز را انتخاب کنید. BOM فقط برای همان تجهیز و درخت قطعات آن نمایش داده می‌شود.',
          initialTabIndex: 2,
        );
      case 'maintenancePlan':
        return EquipmentSetupPage(
          assets: _assets,
          title: 'برنامه نگهداری تجهیز',
          description: 'تجهیز را انتخاب کنید تا فقط پیشنهادهای مرجع همان نوع تجهیز را ببینید؛ بارگذاری کامل یا انتخاب و ویرایش فقط با تصمیم شما انجام می‌شود.',
          initialTabIndex: 0,
        );
      case 'inspectionForm':
        return EquipmentSetupPage(
          assets: _assets,
          title: 'قالب بازرسی تجهیز',
          description: 'تجهیز را انتخاب کنید تا قالب‌های مرتبط یا پیشنهاد بازرسی همان نوع تجهیز را ببینید؛ کتابخانه کامل فرم‌ها نمایش داده نمی‌شود.',
          initialTabIndex: 4,
          referenceMode: 'inspection',
        );
      case 'overhaulPlan':
        return EquipmentSetupPage(
          assets: _assets,
          title: 'برنامه اورهال تجهیز',
          description: 'تجهیز را انتخاب کنید تا پیشنهادهای مرتبط با اورهال همان تجهیز بررسی و در صورت تأیید ثبت شوند.',
          initialTabIndex: 0,
          referenceMode: 'overhaul',
        );
      case 'workOrder':
        return EquipmentSetupPage(
          assets: _assets,
          title: 'صدور اولین دستورکار',
          description: 'ابتدا تجهیز واقعی را انتخاب کنید؛ دستورکار از پرونده همان تجهیز صادر و به آن متصل می‌شود.',
          initialTabIndex: 3,
        );
      case 'teamAccess':
        return const AccessManagementPage();
      default:
        return const AssetRegistryPage();
    }
  }

  int get _openOrders => _countWhere(
        (order) =>
            order['status'] != 'completed' && order['status'] != 'cancelled',
      );

  int get _emergencyOrders => _countWhere(
        (order) =>
            (order['workOrderType'] == 'emergency' ||
                order['workOrderType'] == 'overhaul') &&
            order['status'] != 'completed' &&
            order['status'] != 'cancelled',
      );

  String get _updatedLabel {
    final value = _lastUpdated;
    if (value == null) return 'هنوز همگام‌سازی نشده';
    final two = (int number) => number.toString().padLeft(2, '0');
    return 'آخرین دریافت: ' +
        two(value.hour) +
        ':' +
        two(value.minute);
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            backgroundColor: const Color(0xFFF3F6F8),
            surfaceTintColor: Colors.transparent,
            titleSpacing: 20,
            title: Row(
              children: [
                Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0B5961), Color(0xFF16877F)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.factory_rounded,
                    color: Colors.white,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 11),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DABERIA',
                      style: TextStyle(
                        color: Color(0xFF153946),
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                    Text(
                      'مدیریت نگهداری تأسیسات',
                      style: TextStyle(
                        color: Color(0xFF80939C),
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              if (_sessionAvailable)
                IconButton(
                  tooltip: 'به‌روزرسانی داشبورد',
                  onPressed: _loading ? null : _loadDashboard,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              if (_sessionAvailable)
                IconButton(
                  tooltip: 'خروج از حساب',
                  onPressed: _loading ? null : _signOut,
                  icon: const Icon(Icons.logout_rounded),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (!_sessionAvailable) return _authenticationGate(context);
                if (!_onboardingLoaded) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.cloud_off_outlined, size: 42, color: Color(0xFF718790)),
                          const SizedBox(height: 12),
                          Text(
                            _onboardingError ?? 'در حال دریافت تنظیمات راه‌اندازی سازمان...',
                            textAlign: TextAlign.center,
                            style: const TextStyle(height: 1.7),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _loading ? null : _loadDashboard,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('تلاش دوباره'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                if (!_guidedSetupComplete) {
                  return GuidedSetupPage(
                    requiredSteps: _requiredSetupSteps,
                    completion: _setupCompletion,
                    canManageSettings: _canManageOnboarding,
                    onOpenSettings: () => _openSetupStep(
                      context,
                      const OnboardingSettingsPage(),
                    ),
                    onOpenStep: (step) => _openSetupStep(
                      context,
                      _pageForSetupStep(step),
                    ),
                    onRefresh: _loading ? () {} : _loadDashboard,
                  );
                }
                final isWide = constraints.maxWidth >= 1000;
                final isTablet = constraints.maxWidth >= 650;
                final horizontal = isWide ? 34.0 : (isTablet ? 26.0 : 16.0);
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal, 34),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1320),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _heroCard(isWide: isWide, isTablet: isTablet),
                          const SizedBox(height: 25),
                          const DashboardSectionTitle(
                            title: 'داشبورد مدیریت نگهداری و تعمیرات',
                            subtitle: 'نمای زنده وضعیت دارایی‌ها، تعمیرات و نگهداری کارخانه',
                          ),
                          const SizedBox(height: 4),
                          DashboardSectionTitle(
                            title: 'نمای کلی عملکرد',
                            subtitle: _updatedLabel,
                            trailing: _loading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : null,
                          ),
                          GridView.count(
                            crossAxisCount: isWide ? 4 : (isTablet ? 2 : 2),
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: isWide ? 1.42 : (isTablet ? 1.45 : .96),
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              DashboardMetricCard(
                                title: 'کل تجهیزات',
                                value: _assets.length.toString(),
                                icon: Icons.precision_manufacturing_rounded,
                                accent: const Color(0xFF197C83),
                                caption: 'دارایی‌های ثبت‌شده',
                                onTap: () => _open(context, const AssetRegistryPage()),
                              ),
                              DashboardMetricCard(
                                title: 'دستورکارهای باز',
                                value: _openOrders.toString(),
                                icon: Icons.assignment_late_rounded,
                                accent: const Color(0xFFD18B32),
                                caption: 'نیازمند پیگیری',
                                onTap: () => _open(context, const WorkOrdersPage()),
                              ),
                              DashboardMetricCard(
                                title: 'اضطراری و اورهال',
                                value: _emergencyOrders.toString(),
                                icon: Icons.warning_amber_rounded,
                                accent: const Color(0xFFB95C52),
                                caption: 'دستورکارهای ویژه باز',
                                onTap: () => _open(
                                  context,
                                  const WorkOrdersPage(typeFilter: 'overhaul'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 26),
                          const DashboardSectionTitle(
                            title: 'تحلیل عملیات',
                            subtitle: 'بر پایه اطلاعات دریافت‌شده از پایگاه داده',
                          ),
                          if (isTablet)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _statusChart()),
                                const SizedBox(width: 14),
                                Expanded(child: _workloadChart()),
                              ],
                            )
                          else ...[
                            _statusChart(),
                            const SizedBox(height: 14),
                            _workloadChart(),
                          ],
                          const SizedBox(height: 27),
                          const DashboardSectionTitle(
                            title: 'ماژول‌های عملیاتی',
                            subtitle: 'برای ورود به هر بخش، کارت مربوطه را انتخاب کنید',
                          ),
                          GridView.count(
                            crossAxisCount: isWide ? 3 : (isTablet ? 2 : 2),
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: isWide ? 2.1 : (isTablet ? 1.75 : 1.08),
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              _ModuleCard(
                                icon: Icons.precision_manufacturing_rounded,
                                title: 'شناسنامه و بانک تجهیزات',
                                subtitle: 'شناسنامه، نوع و مکان عملکردی',
                                accent: const Color(0xFF197C83),
                                onTap: () => _open(context, const AssetRegistryPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.account_tree_rounded,
                                title: 'درخت تجهیزات',
                                subtitle: 'رابطه تجهیز اصلی و زیرتجهیزها',
                                accent: const Color(0xFF16877F),
                                onTap: () => _open(
                                  context,
                                  EquipmentSetupPage(
                                    assets: _assets,
                                    title: 'درخت تجهیزات',
                                    description: 'یک تجهیز را انتخاب کنید تا ساختار والد و زیرتجهیزهای واقعی همان تجهیز را در پرونده مهندسی مشاهده و تکمیل کنید.',
                                    initialTabIndex: 1,
                                  ),
                                ),
                              ),
                              _ModuleCard(
                                icon: Icons.inventory_2_outlined,
                                title: 'BOM قطعات',
                                subtitle: 'فهرست مهندسی قطعات هر تجهیز',
                                accent: const Color(0xFF7864A8),
                                onTap: () => _open(
                                  context,
                                  EquipmentSetupPage(
                                    assets: _assets,
                                    title: 'BOM قطعات تجهیز',
                                    description: 'یک تجهیز را انتخاب کنید تا BOM همان تجهیز را ببینید، قطعات و زیرمجموعه‌ها را اضافه یا ویرایش کنید و در صورت وجود الگوی مرجع، آن را انتخابی وارد کنید.',
                                    initialTabIndex: 2,
                                  ),
                                ),
                              ),
                              _ModuleCard(
                                icon: Icons.assignment_rounded,
                                title: 'درخواست و دستورکار',
                                subtitle: 'ارجاع، اجرا و خاتمه عملیات',
                                accent: const Color(0xFFD18B32),
                                onTap: () => _open(context, const WorkOrdersPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.analytics_rounded,
                                title: 'گزارش‌های مدیریتی',
                                subtitle: 'شاخص‌ها و تحلیل عملکرد',
                                accent: const Color(0xFF7864A8),
                                onTap: () => _open(context, const ReportsPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.admin_panel_settings_rounded,
                                title: 'مدیریت کاربران و دسترسی',
                                subtitle: 'تعریف نقش مدیر، برنامه‌ریز و تکنسین',
                                accent: const Color(0xFF7765A8),
                                onTap: () => _open(context, const AccessManagementPage()),
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          _footer(),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );

  Future<void> _openSetupStep(BuildContext context, Widget page) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) await _loadDashboard();
  }

  Widget _heroCard({required bool isWide, required bool isTablet}) => Container(
        constraints: const BoxConstraints(minHeight: 230),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF103C4A), Color(0xFF0A6268), Color(0xFF13847B)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x28103C4A),
              blurRadius: 28,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              Positioned(
                left: -20,
                top: -50,
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: .08), width: 25),
                  ),
                ),
              ),
              Positioned(
                left: 80,
                bottom: -100,
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: .07), width: 34),
                  ),
                ),
              ),
              PositionedDirectional(
                end: isWide ? 32 : 4,
                bottom: -3,
                child: Opacity(
                  opacity: .20,
                  child: CustomPaint(
                    size: Size(isWide ? 310 : 195, isWide ? 205 : 145),
                    painter: _IndustrialIllustrationPainter(),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(isWide ? 30 : 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .13),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: Colors.white.withValues(alpha: .16)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _connected ? Icons.cloud_done_rounded : Icons.cloud_outlined,
                            color: _connected ? const Color(0xFF9FF0D0) : Colors.white,
                            size: 15,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            _connected
                                ? 'اتصال به سامانه برقرار است'
                                : (DemoApiSession.offlineReadOnlyMode
                                    ? 'حالت آفلاین ـ نمایش داده ذخیره‌شده'
                                    : 'داشبورد مدیریت عملیات'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 23),
                    Text(
                      'کنترل هوشمند\nنگهداری و تعمیرات',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isWide ? 31 : (isTablet ? 28 : 25),
                        height: 1.3,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.4,
                      ),
                    ),
                    const SizedBox(height: 9),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 490),
                      child: Text(
                        'تصویر یکپارچه دارایی‌ها، برنامه‌های نگهداری و عملیات تعمیراتی کارخانه',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .79),
                          fontSize: 12,
                          height: 1.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 9,
                      runSpacing: 9,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF105C62),
                            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                          ),
                          onPressed: () => _open(context, const WorkOrdersPage()),
                          icon: const Icon(Icons.add_task_rounded, size: 18),
                          label: const Text('ورود به دستورکارها'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(color: Colors.white.withValues(alpha: .45)),
                            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                          ),
                          onPressed: () => _open(context, const AssetRegistryPage()),
                          icon: const Icon(Icons.precision_manufacturing_outlined, size: 18),
                          label: const Text('مشاهده تجهیزات'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _statusChart() => DashboardChartPanel(
        title: 'ترکیب وضعیت دستورکارها',
        subtitle: 'نمای توزیع وضعیت عملیات ثبت‌شده',
        child: DashboardDonutChart(
          values: [
            DonutDatum('باز', _statusCount('open'), const Color(0xFFD59A42)),
            DonutDatum('ارجاع‌شده', _statusCount('assigned'), const Color(0xFF5688BC)),
            DonutDatum('در حال اجرا', _statusCount('inProgress'), const Color(0xFF15918B)),
            DonutDatum('تکمیل‌شده', _statusCount('completed'), const Color(0xFF74A77D)),
          ],
        ),
      );

  Widget _workloadChart() => DashboardChartPanel(
        title: 'حجم کار عملیاتی',
        subtitle: 'تعداد دستورکار بر اساس نوع فعالیت',
        child: DashboardBarChart(
          values: [
            StatusBarDatum(
              'اصلاحی',
              _typeCount('corrective'),
              const Color(0xFFD59A42),
            ),
            StatusBarDatum(
              'پیشگیرانه',
              _typeCount('preventive'),
              const Color(0xFF5688BC),
            ),
            StatusBarDatum(
              'بازرسی',
              _typeCount('inspection'),
              const Color(0xFF15918B),
            ),
            StatusBarDatum(
              'اضطراری',
              _typeCount('emergency') + _typeCount('overhaul'),
              const Color(0xFFB95C52),
            ),
          ],
        ),
      );

  int _statusCount(String status) =>
      _orders.where((item) => item['status'] == status).length;

  int _typeCount(String type) =>
      _orders.where((item) => item['workOrderType'] == type).length;

  Widget _footer() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFE8EFF2),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          children: [
            Icon(Icons.shield_outlined, color: Color(0xFF47717E), size: 18),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                'DABERIA  •  دابریا | مهندسی دارایی و نگهداری',
                style: TextStyle(
                  color: Color(0xFF607D88),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              'نسخه دمو',
              style: TextStyle(color: Color(0xFF8299A2), fontSize: 10),
            ),
          ],
        ),
      );

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }
}



class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE4ECEF)),
            ),
            child: Row(
              children: [
                Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: accent, size: 23),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Color(0xFF214653),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Color(0xFF718790),
                          fontSize: 10,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left_rounded, color: Color(0xFF9AABB1)),
              ],
            ),
          ),
        ),
      );
}

class _IndustrialIllustrationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final baseline = size.height * .88;
    final factory = Path()
      ..moveTo(size.width * .04, baseline)
      ..lineTo(size.width * .04, size.height * .48)
      ..lineTo(size.width * .24, size.height * .30)
      ..lineTo(size.width * .24, size.height * .48)
      ..lineTo(size.width * .43, size.height * .31)
      ..lineTo(size.width * .43, baseline)
      ..close();
    canvas.drawPath(factory, stroke);

    final roof = Path()
      ..moveTo(size.width * .48, baseline)
      ..lineTo(size.width * .48, size.height * .50)
      ..lineTo(size.width * .63, size.height * .50)
      ..lineTo(size.width * .63, size.height * .20)
      ..lineTo(size.width * .72, size.height * .20)
      ..lineTo(size.width * .72, size.height * .50)
      ..lineTo(size.width * .96, size.height * .50)
      ..lineTo(size.width * .96, baseline);
    canvas.drawPath(roof, stroke);

    for (var row = 0; row < 2; row++) {
      for (var column = 0; column < 3; column++) {
        final rect = Rect.fromLTWH(
          size.width * (.09 + column * .105),
          size.height * (.58 + row * .13),
          size.width * .055,
          size.height * .07,
        );
        canvas.drawRect(rect, fill);
      }
    }

    canvas.drawLine(
      Offset(size.width * .79, size.height * .28),
      Offset(size.width * .79, size.height * .50),
      stroke,
    );
    canvas.drawLine(
      Offset(size.width * .86, size.height * .28),
      Offset(size.width * .86, size.height * .50),
      stroke,
    );
    canvas.drawLine(
      Offset(size.width * .75, size.height * .28),
      Offset(size.width * .90, size.height * .28),
      stroke,
    );
    canvas.drawLine(Offset(0, baseline), Offset(size.width, baseline), stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
