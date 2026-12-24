import 'package:flutter/foundation.dart' show kDebugMode;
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
  List<Map<String, dynamic>> _duePlans = [];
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
  bool _sessionExpiryHandling = false;

  @override
  void initState() {
    super.initState();
    DemoApiSession.onSessionExpired = _handleSessionExpired;
    if (DemoApiSession.localDemoAllowedForBuild) _issuerController.text = DemoApiSession.baseUrl;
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
    if (!DemoApiSession.localDemoAllowedForBuild || !DemoApiSession.canUseLocalDemoAt(url)) {
      setState(() => _authError = 'ورود دمو فقط به API محلی ویندوز در 127.0.0.1:5080 مجاز است.');
      return;
    }
    setState(() { _authBusy = true; _authError = null; });
    try {
      final token = await requestDevelopmentToken(
        baseUrl: url,
        username: DemoApiSession.demoUsername,
        password: DemoApiSession.demoPassword,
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

  Future<void> _handleSessionExpired() async {
    if (!mounted || _sessionExpiryHandling) return;
    _sessionExpiryHandling = true;
    try {
      // Always clear the local credential set. Server-side revoke can fail
      // when the identity provider is the reason the access/refresh token died.
      try {
        await DemoApiSession.signOut();
      } catch (_) {
        // signOut clears local fields in its finally block.
      }
      if (!mounted) return;
      setState(() {
        _sessionAvailable = false;
        _connected = false;
        _loading = false;
        _assets = [];
        _orders = [];
        _duePlans = [];
        _onboarding = {};
        _onboardingLoaded = false;
        _onboardingError = null;
        _lastUpdated = null;
        _selectedDestination = 0;
        _activeWorkspace = null;
        _authError = 'نشست سازمانی منقضی یا باطل شده است؛ دوباره وارد حساب سازمانی شوید.';
      });
      Navigator.of(context).popUntil((route) => route.isFirst);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('نشست شما پایان یافته است. برای ادامه دوباره وارد شوید.')),
        );
      }
    } finally {
      _sessionExpiryHandling = false;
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
      _duePlans = [];
      _onboarding = {};
      _onboardingLoaded = false;
      _lastUpdated = null;
      _selectedDestination = 0;
      _activeWorkspace = null;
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
    if (DemoApiSession.onSessionExpired == _handleSessionExpired) {
      DemoApiSession.onSessionExpired = null;
    }
    _issuerController.dispose();
    super.dispose();
  }

  Widget _authenticationGate(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 470),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: const Color(0xFFDCE6EA)),
                boxShadow: const [
                  BoxShadow(color: Color(0x12132D3A), blurRadius: 28, offset: Offset(0, 12)),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(25, 28, 25, 26),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF173946), Color(0xFF0F7778)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 66,
                          height: 66,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white.withValues(alpha: .2)),
                          ),
                          child: const Icon(Icons.factory_rounded, color: Color(0xFFFFC46B), size: 34),
                        ),
                        const SizedBox(height: 13),
                        const Text(
                          'ورود به DABERIA',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'سامانه مهندسی دارایی و نگهداری',
                          style: TextStyle(color: Color(0xFFD0E2E2), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 23, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'اتصال به سامانه سازمان',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: Color(0xFF183B48),
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'برای دسترسی به اطلاعات کارخانه، به سرور سازمان خود متصل شوید.',
                          style: TextStyle(color: Color(0xFF718790), fontSize: 11, height: 1.7),
                        ),
                        const SizedBox(height: 20),
                        TextField(
                          controller: _issuerController,
                          keyboardType: TextInputType.url,
                          decoration: const InputDecoration(
                            labelText: 'نشانی سرور سازمان',
                            hintText: 'https://cmms.example.com',
                            prefixIcon: Icon(Icons.dns_outlined),
                          ),
                          onChanged: (_) => setState(() => _authError = null),
                        ),
                        if (_authError != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF0EE),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFF2D3CF)),
                            ),
                            child: Text(
                              _authError!,
                              style: const TextStyle(color: Color(0xFFAD4942), fontSize: 11, height: 1.5),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          height: 49,
                          child: ElevatedButton.icon(
                            onPressed: _authBusy ? null : _signIn,
                            icon: _authBusy
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.lock_open_rounded),
                            label: const Text('ورود سازمانی امن'),
                          ),
                        ),
                        if (DemoApiSession.localDemoAllowedForBuild &&
                            DemoApiSession.canUseLocalDemoAt(_issuerController.text)) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _authBusy ? null : _signInLocalDemo,
                            icon: const Icon(Icons.developer_mode_rounded),
                            label: const Text('ورود دمو محلی (توسعه)'),
                          ),
                        ],
                        const SizedBox(height: 14),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.verified_user_outlined, color: Color(0xFF71919A), size: 15),
                            SizedBox(width: 6),
                            Text(
                              'ارتباط با هویت‌سنج سازمان و نشست امن',
                              style: TextStyle(color: Color(0xFF81959D), fontSize: 9),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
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

      // Due-plan visibility depends on the organization's role policy. Keep
      // the essential dashboard and onboarding available when this optional
      // analysis endpoint is not granted to the signed-in role.
      var duePlans = <Map<String, dynamic>>[];
      try {
        duePlans = await api.listDuePlans();
      } on ApiException catch (error) {
        if (error.statusCode == 401) rethrow;
      } catch (_) {
        // The copilot can explain that due-plan analysis is unavailable.
      }
      if (!mounted || DemoApiSession.bearerToken.isEmpty) return;

      setState(() {
        _assets = results[0] as List<Map<String, dynamic>>;
        _orders = results[1] as List<Map<String, dynamic>>;
        _onboarding = results[2] as Map<String, dynamic>;
        _duePlans = duePlans;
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
      (_onboarding['hasContinuedToWorkspace'] == true ||
          _requiredSetupSteps.every((step) => _setupCompletion[step] == true));

  Future<void> _continueToWorkspace(BuildContext context) async {
    if (_loading || !_sessionAvailable) return;
    setState(() => _loading = true);
    try {
      await DemoApiSession.client.continueToWorkspace();
      if (!mounted) return;
      await _loadDashboard();
      if (!mounted) return;

      if (_onboardingLoaded && _onboarding['hasContinuedToWorkspace'] == true) {
        setState(() {
          _selectedDestination = 0;
          _activeWorkspace = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('راه‌اندازی پایان یافت؛ به محیط عملیاتی وارد شدی.')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ثبت ادامه از سرور تأیید نشد؛ اتصال را بررسی و دوباره تلاش کن.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ثبت پایان راه‌اندازی انجام نشد: $error')),
      );
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Widget _guidedSetupPage(BuildContext context) => GuidedSetupPage(
        requiredSteps: _requiredSetupSteps,
        completion: _setupCompletion,
        hasContinuedToWorkspace: _onboarding['hasContinuedToWorkspace'] == true,
        onContinueToWorkspace: _loading ? null : () => _continueToWorkspace(context),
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
          description: 'یک تجهیز اصلی مثل کمپرسور را انتخاب کنید؛ در پرونده آن وارد تب «درخت تجهیز» شوید و دکمه «افزودن زیرتجهیز به این تجهیز» را بزنید. سایت و والد خودکار انتخاب می‌شوند.',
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
                  return _guidedSetupPage(context);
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
          assets: _assets,
          orders: _orders,
          duePlans: _duePlans,
          onDataChanged: _loadDashboard,
          onOpen: (page) => _open(context, page),
          onOpenSetupChecklist: () => _open(context, _guidedSetupPage(context)),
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

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dashboardHero(isWide: isWide),
              const SizedBox(height: 20),
              const DashboardSectionTitle(
                title: 'نمای کلی عملیات',
                subtitle: 'وضعیت فعلی دارایی‌ها و کارهای باز سازمان در یک نگاه.',
              ),
              _dashboardMetrics(),
              const SizedBox(height: 25),
              const DashboardSectionTitle(
                title: 'میانبرهای عملیاتی',
                subtitle: 'مسیرهای پرتکرار را مستقیم و بدون جست‌وجو باز کنید.',
              ),
              _quickActions(),
              const SizedBox(height: 28),
              const DashboardSectionTitle(
                title: '۱. عملیات روزانه',
                subtitle: 'برای پیگیری، ارجاع، چاپ و ثبت نتیجه کار وارد صف دستورکارها شوید.',
              ),
              _workQueueCard(context, isWide: isWide),
              const SizedBox(height: 24),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dashboardHero({required bool isWide}) {
    final statusLabel = _connected
        ? 'متصل به سرور سازمان'
        : (DemoApiSession.offlineReadOnlyMode ? 'حالت آفلاین' : 'اتصال بررسی شود');

    return Container(
      padding: EdgeInsets.all(isWide ? 27 : 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF102E3B), Color(0xFF0D5961), Color(0xFF117C76)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24102E3B),
            blurRadius: 28,
            offset: Offset(0, 13),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            left: -48,
            top: -72,
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: .07), width: 1.2),
              ),
            ),
          ),
          Positioned(
            left: 18,
            bottom: -96,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .035),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: Colors.white.withValues(alpha: .16)),
                          ),
                          child: const Icon(Icons.factory_rounded, color: Color(0xFFFFC46B), size: 19),
                        ),
                        const SizedBox(width: 10),
                        const Flexible(
                          child: Text(
                            'DABERIA  /  OPERATIONS CONTROL',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(0xFFB7D7D5),
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.05,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 19),
                    Text(
                      'مرکز فرماندهی نگهداری',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isWide ? 29 : 22,
                        fontWeight: FontWeight.w900,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'وضعیت تجهیزات، اولویت‌های تعمیراتی و جریان اجرای کار را از یک نقطه مدیریت کنید.',
                      style: TextStyle(
                        color: Color(0xFFD0E2E2),
                        fontSize: 12,
                        height: 1.8,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 17),
                    Wrap(
                      spacing: 9,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: Colors.white.withValues(alpha: .15)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _connected ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                                color: _connected ? const Color(0xFF8BE0B5) : const Color(0xFFFFD18A),
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                statusLabel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _updatedLabel,
                          style: const TextStyle(color: Color(0xFFB7D0D1), fontSize: 10),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(width: isWide ? 20 : 8),
              _heroEquipmentGraphic(compact: !isWide),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroEquipmentGraphic({required bool compact}) {
    final size = compact ? 76.0 : 142.0;
    return SizedBox(
      width: compact ? 78 : 164,
      height: compact ? 86 : 158,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .075),
              border: Border.all(color: Colors.white.withValues(alpha: .17), width: 1.2),
            ),
            child: Icon(
              Icons.precision_manufacturing_rounded,
              color: const Color(0xFFFFC46B),
              size: compact ? 38 : 70,
            ),
          ),
          if (!compact) ...[
            Positioned(
              top: 0,
              right: 2,
              child: _heroOrbitIcon(Icons.monitor_heart_rounded),
            ),
            Positioned(
              bottom: 1,
              left: 0,
              child: _heroOrbitIcon(Icons.settings_suggest_rounded),
            ),
            Positioned(
              top: 47,
              right: -1,
              child: Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(color: Color(0xFF8BE0B5), shape: BoxShape.circle),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _heroOrbitIcon(IconData icon) => Container(
        width: 37,
        height: 37,
        decoration: BoxDecoration(
          color: const Color(0xFF1C6970),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: .22)),
          boxShadow: const [
            BoxShadow(color: Color(0x33102E3B), blurRadius: 12, offset: Offset(0, 4)),
          ],
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      );

  Widget _dashboardMetrics() => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth >= 900
              ? (constraints.maxWidth - 24) / 3
              : constraints.maxWidth >= 540
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _dashboardMetricCard(
                width: width,
                title: 'تجهیزات ثبت‌شده',
                value: _assets.length.toString(),
                caption: 'دارایی‌های شناسایی‌شده سازمان',
                icon: Icons.precision_manufacturing_rounded,
                accent: const Color(0xFF16847F),
              ),
              _dashboardMetricCard(
                width: width,
                title: 'دستورکارهای باز',
                value: _openOrders.toString(),
                caption: 'در انتظار اجرا یا پیگیری',
                icon: Icons.assignment_rounded,
                accent: const Color(0xFFD18B32),
              ),
              _dashboardMetricCard(
                width: width,
                title: 'کارهای فوری',
                value: _emergencyOrders.toString(),
                caption: 'اضطراری و اورهالِ باز',
                icon: Icons.priority_high_rounded,
                accent: const Color(0xFFB95C52),
              ),
            ],
          );
        },
      );

  Widget _dashboardMetricCard({
    required double width,
    required String title,
    required String value,
    required String caption,
    required IconData icon,
    required Color accent,
  }) =>
      Container(
        width: width,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: accent.withValues(alpha: .16)),
          boxShadow: const [
            BoxShadow(color: Color(0x08132D3A), blurRadius: 17, offset: Offset(0, 7)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(icon, color: accent, size: 25),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      color: Color(0xFF163946),
                      fontSize: 27,
                      fontWeight: FontWeight.w900,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF385864),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF8A9AA1), fontSize: 9),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _quickActions() => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth >= 900
              ? (constraints.maxWidth - 24) / 3
              : constraints.maxWidth >= 540
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _quickActionTile(
                width: width,
                title: 'صدور و پیگیری دستورکار',
                subtitle: 'صف اجرا، ارجاع و چاپ برگه کار',
                icon: Icons.post_add_rounded,
                accent: const Color(0xFFD18B32),
                onTap: () => _open(context, const WorkOrdersPage()),
              ),
              _quickActionTile(
                width: width,
                title: 'ثبت تجهیز جدید',
                subtitle: 'افزودن دارایی به شناسنامه سازمان',
                icon: Icons.add_box_rounded,
                accent: const Color(0xFF16847F),
                onTap: () => _open(context, const AssetRegistryPage()),
              ),
              _quickActionTile(
                width: width,
                title: 'پرونده فنی تجهیزات',
                subtitle: 'درخت، قطعات و برنامه‌های نگهداری',
                icon: Icons.account_tree_rounded,
                accent: const Color(0xFF477EAD),
                onTap: () => _open(
                  context,
                  EquipmentSetupPage(
                    assets: _assets,
                    title: 'پرونده فنی تجهیزات',
                    description: 'یک تجهیز را انتخاب کنید تا شناسنامه و اطلاعات فنی همان تجهیز را مدیریت کنید.',
                    initialTabIndex: 0,
                  ),
                ),
              ),
            ],
          );
        },
      );

  Widget _quickActionTile({
    required double width,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required VoidCallback onTap,
  }) =>
      Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: width,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE5ECEF)),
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
                  child: Icon(icon, color: accent, size: 22),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF244753),
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF82949C),
                          fontSize: 9,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                Icon(Icons.arrow_back_ios_new_rounded, color: accent, size: 13),
              ],
            ),
          ),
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
    await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(builder: (_) => page),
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
            if (kDebugMode)
              Text(
                'نسخه توسعه',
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
