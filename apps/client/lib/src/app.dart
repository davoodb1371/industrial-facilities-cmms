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
import 'more_workspace_page.dart';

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
  int _selectedDestination = 0;
  Widget? _activeWorkspace;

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
          appBar: (!_sessionAvailable ||
                  !_onboardingLoaded ||
                  !_guidedSetupComplete ||
                  (_selectedDestination == 0 && _activeWorkspace == null))
              ? AppBar(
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
          )
              : null,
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
                final isWide = constraints.maxWidth >= 900;
                final workspace = _workspaceForDestination(context);
                if (!isWide) return workspace;
                return Row(
                  children: [
                    _navigationRail(),
                    const VerticalDivider(width: 1, thickness: 1, color: Color(0xFFE2EAED)),
                    Expanded(child: workspace),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: _sessionAvailable &&
                  _onboardingLoaded &&
                  _guidedSetupComplete &&
                  MediaQuery.sizeOf(context).width < 900
              ? _mobileNavigationBar()
              : null,
        ),
      );



  Widget _workspaceForDestination(BuildContext context) {
    final active = _activeWorkspace;
    if (active != null) return active;

    switch (_selectedDestination) {
      case 1:
        return const WorkOrdersPage();
      case 2:
        return const AssetRegistryPage();
      case 3:
        return EquipmentSetupPage(
          assets: _assets,
          title: 'پرونده فنی تجهیزات',
          description: 'یک تجهیز را انتخاب کنید تا شناسنامه، درخت، قطعات و برنامه‌های فنی همان تجهیز را مدیریت کنید.',
          initialTabIndex: 0,
        );
      case 4:
        return MoreWorkspacePage(
          canManageOnboarding: _canManageOnboarding,
          onOpen: (page) => _open(context, page),
          onSignOut: _signOut,
        );
      default:
        return _dashboardHome(context, MediaQuery.sizeOf(context).width >= 900
            ? const BoxConstraints(maxWidth: 1200)
            : BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width));
    }
  }

  void _selectDestination(int index) {
    if (index == _selectedDestination && _activeWorkspace == null) return;
    setState(() {
      _selectedDestination = index;
      _activeWorkspace = null;
    });
  }

  NavigationRail _navigationRail() => NavigationRail(
        selectedIndex: _selectedDestination,
        onDestinationSelected: _selectDestination,
        labelType: NavigationRailLabelType.all,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFDCEFED),
        selectedIconTheme: const IconThemeData(color: Color(0xFF126A6B)),
        unselectedIconTheme: const IconThemeData(color: Color(0xFF718790)),
        selectedLabelTextStyle: const TextStyle(
          color: Color(0xFF165D62),
          fontSize: 11,
          fontWeight: FontWeight.w900,
        ),
        unselectedLabelTextStyle: const TextStyle(
          color: Color(0xFF718790),
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
        leading: Padding(
          padding: const EdgeInsets.fromLTRB(5, 14, 5, 22),
          child: Column(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0B5961), Color(0xFF16877F)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.factory_rounded, color: Colors.white),
              ),
              const SizedBox(height: 7),
              const Text(
                'DABERIA',
                style: TextStyle(
                  color: Color(0xFF153946),
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .7,
                ),
              ),
            ],
          ),
        ),
        trailing: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: IconButton(
            tooltip: 'خروج از حساب',
            onPressed: _loading ? null : _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ),
        destinations: const [
          NavigationRailDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: Text('خانه'),
          ),
          NavigationRailDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment_rounded),
            label: Text('دستورکارها'),
          ),
          NavigationRailDestination(
            icon: Icon(Icons.precision_manufacturing_outlined),
            selectedIcon: Icon(Icons.precision_manufacturing_rounded),
            label: Text('تجهیزات'),
          ),
          NavigationRailDestination(
            icon: Icon(Icons.account_tree_outlined),
            selectedIcon: Icon(Icons.account_tree_rounded),
            label: Text('پرونده فنی'),
          ),
          NavigationRailDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: Text('بیشتر'),
          ),
        ],
      );

  NavigationBar _mobileNavigationBar() => NavigationBar(
        selectedIndex: _selectedDestination,
        onDestinationSelected: _selectDestination,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFDCEFED),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 66,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'خانه',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment_rounded),
            label: 'دستورکار',
          ),
          NavigationDestination(
            icon: Icon(Icons.precision_manufacturing_outlined),
            selectedIcon: Icon(Icons.precision_manufacturing_rounded),
            label: 'تجهیزات',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_tree_outlined),
            selectedIcon: Icon(Icons.account_tree_rounded),
            label: 'پرونده فنی',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'بیشتر',
          ),
        ],
      );

  Widget _dashboardHome(BuildContext context, BoxConstraints constraints) {
    final isWide = constraints.maxWidth >= 1000;
    final horizontal = isWide ? 34.0 : 16.0;
    final cardColumns = isWide ? 2 : 1;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'مرکز عملیات',
                          style: TextStyle(
                            color: Color(0xFF173E4A),
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'برای هر کار، مسیر مشخص و کوتاه در اختیار شماست.',
                          style: TextStyle(
                            color: Color(0xFF728790),
                            fontSize: 12,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _connected
                          ? const Color(0xFFE7F4EE)
                          : const Color(0xFFEAF0F2),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _connected
                              ? Icons.cloud_done_rounded
                              : Icons.cloud_outlined,
                          color: _connected
                              ? const Color(0xFF23865F)
                              : const Color(0xFF718790),
                          size: 15,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _connected
                              ? 'متصل'
                              : (DemoApiSession.offlineReadOnlyMode
                                  ? 'آفلاین'
                                  : 'وضعیت نامشخص'),
                          style: const TextStyle(
                            color: Color(0xFF46616B),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                _updatedLabel,
                style: const TextStyle(
                  color: Color(0xFF8A9AA1),
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 9,
                runSpacing: 9,
                children: [
                  _summaryPill(
                    icon: Icons.precision_manufacturing_rounded,
                    value: _assets.length.toString(),
                    label: 'تجهیز ثبت‌شده',
                    accent: const Color(0xFF197C83),
                  ),
                  _summaryPill(
                    icon: Icons.assignment_late_rounded,
                    value: _openOrders.toString(),
                    label: 'دستورکار باز',
                    accent: const Color(0xFFD18B32),
                  ),
                  if (_emergencyOrders > 0)
                    _summaryPill(
                      icon: Icons.warning_amber_rounded,
                      value: _emergencyOrders.toString(),
                      label: 'اضطراری / اورهال باز',
                      accent: const Color(0xFFB95C52),
                    ),
                ],
              ),
              const SizedBox(height: 26),
              const DashboardSectionTitle(
                title: '۱. عملیات روزانه',
                subtitle: 'برای پیگیری، ارجاع، چاپ و ثبت نتیجه کار وارد صف دستورکارها شوید.',
              ),
              _workQueueCard(context, isWide: isWide),
              const SizedBox(height: 28),
              const DashboardSectionTitle(
                title: '۲. دارایی و مهندسی',
                subtitle: 'ابتدا تجهیز را پیدا کنید؛ سپس پرونده و برنامه فنی همان تجهیز را تکمیل کنید.',
              ),
              GridView.count(
                crossAxisCount: cardColumns,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: isWide ? 3.8 : 2.9,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _ModuleCard(
                    icon: Icons.precision_manufacturing_rounded,
                    title: 'بانک تجهیزات',
                    subtitle: 'ثبت سایت، مکان عملکردی و شناسنامه دارایی',
                    accent: const Color(0xFF197C83),
                    onTap: () => _open(context, const AssetRegistryPage()),
                  ),
                  _ModuleCard(
                    icon: Icons.account_tree_rounded,
                    title: 'پرونده فنی تجهیز',
                    subtitle: 'درخت، BOM و برنامه‌های نگهداری و بازرسی وابسته',
                    accent: const Color(0xFF7864A8),
                    onTap: () => _open(
                      context,
                      EquipmentSetupPage(
                        assets: _assets,
                        title: 'پرونده فنی تجهیزات',
                        description: 'یک تجهیز را انتخاب کنید تا ساختار، قطعات و برنامه‌های فنی همان تجهیز را مدیریت کنید.',
                        initialTabIndex: 0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              const DashboardSectionTitle(
                title: '۳. مدیریت و پایش',
                subtitle: 'گزارش‌ها و دسترسی کاربران در یک بخش جدا از کار اجرایی قرار دارند.',
              ),
              GridView.count(
                crossAxisCount: cardColumns,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: isWide ? 3.8 : 2.9,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _ModuleCard(
                    icon: Icons.analytics_rounded,
                    title: 'گزارش‌های مدیریتی',
                    subtitle: 'وضعیت عملیات و سوابق نگهداری',
                    accent: const Color(0xFF537BA8),
                    onTap: () => _open(context, const ReportsPage()),
                  ),
                  _ModuleCard(
                    icon: Icons.admin_panel_settings_rounded,
                    title: 'کاربران و دسترسی',
                    subtitle: 'اعضا، نقش‌ها و سطح مجوزها',
                    accent: const Color(0xFF7765A8),
                    onTap: () => _open(context, const AccessManagementPage()),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryPill({
    required IconData icon,
    required String value,
    required String label,
    required Color accent,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE4ECEF)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: accent),
            const SizedBox(width: 7),
            Text(
              value,
              style: TextStyle(
                color: accent,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF647D87),
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );

  Widget _workQueueCard(BuildContext context, {required bool isWide}) {
    final summary = Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3DF),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.assignment_rounded,
            color: Color(0xFFB97820),
            size: 24,
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'صف دستورکارها',
                style: TextStyle(
                  color: Color(0xFF214653),
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _openOrders == 0
                    ? 'در حال حاضر دستورکار بازی برای پیگیری ندارید.'
                    : '$_openOrders دستورکار باز برای پیگیری و اجرا وجود دارد.',
                style: const TextStyle(
                  color: Color(0xFF718790),
                  fontSize: 11,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final action = FilledButton.icon(
      onPressed: () => _open(context, const WorkOrdersPage()),
      icon: const Icon(Icons.arrow_back_rounded, size: 17),
      label: const Text('بازکردن دستورکارها'),
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF0D696B),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE3EAED)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0B173E4A),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: isWide
          ? Row(
              children: [
                Expanded(child: summary),
                const SizedBox(width: 16),
                action,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 15),
                action,
              ],
            ),
    );
  }

  Future<void> _openSetupStep(BuildContext context, Widget page) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) await _loadDashboard();
  }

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
    final destination = switch (page) {
      WorkOrdersPage() => 1,
      AssetRegistryPage() => 2,
      EquipmentSetupPage() => 3,
      ReportsPage() || AccessManagementPage() || OnboardingSettingsPage() => 4,
      _ => _selectedDestination,
    };
    setState(() {
      _selectedDestination = destination;
      _activeWorkspace = page;
    });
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
