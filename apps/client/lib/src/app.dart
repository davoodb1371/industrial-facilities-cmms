import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'access_management_page.dart';
import 'api_client.dart';
import 'oidc_auth_service.dart';
import 'asset_registry_page.dart';
import 'dashboard_visuals.dart';
import 'forms_documents_page.dart';
import 'guided_setup_page.dart';
import 'preventive_maintenance_page.dart';
import 'reports_page.dart';
import 'reference_plant_page.dart';
import 'work_orders_page.dart';

class AppHomePage extends StatefulWidget {
  const AppHomePage({super.key});

  @override
  State<AppHomePage> createState() => _AppHomePageState();
}

class _AppHomePageState extends State<AppHomePage> {
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _duePlans = [];
  List<Map<String, dynamic>> _plans = [];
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
      _duePlans = [];
      _plans = [];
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
      final results = await Future.wait([
        api.listAssetRegistry(),
        api.listWorkOrders(includeClosed: true),
        api.listDuePlans(),
        api.listPlans(),
      ]);
      if (!mounted) return;
      setState(() {
        _assets = results[0];
        _orders = results[1];
        _duePlans = results[2];
        _plans = results[3];
        _connected = !DemoApiSession.offlineReadOnlyMode;
        _lastUpdated = DateTime.now();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _connected = false;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _countWhere(bool Function(Map<String, dynamic>) predicate) =>
      _orders.where(predicate).length;

  bool get _hasPlanForRegisteredAsset => _plans.any((plan) {
        final planAssetId = plan['assetId']?.toString();
        return planAssetId != null &&
            _assets.any((asset) => asset['id']?.toString() == planAssetId);
      });

  bool get _hasWorkOrderForRegisteredAsset => _orders.any((order) {
        final orderAssetId = order['assetId']?.toString();
        return orderAssetId != null &&
            _assets.any((asset) => asset['id']?.toString() == orderAssetId);
      });

  bool get _guidedSetupComplete =>
      _assets.isNotEmpty && _hasPlanForRegisteredAsset && _hasWorkOrderForRegisteredAsset;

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
                if (!_guidedSetupComplete) {
                  return GuidedSetupPage(
                    hasAssets: _assets.isNotEmpty,
                    hasMaintenancePlans: _hasPlanForRegisteredAsset,
                    hasWorkOrders: _hasWorkOrderForRegisteredAsset,
                    onOpenAssets: () => _openSetupStep(
                      context,
                      const AssetRegistryPage(),
                    ),
                    onOpenWorkOrders: () => _openSetupStep(
                      context,
                      const WorkOrdersPage(),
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
                          if (_connected && _assets.isEmpty) ...[
                            const SizedBox(height: 18),
                            _emptyPlantSetupCard(context),
                          ],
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
                                title: 'سررسیدهای PM',
                                value: _duePlans.length.toString(),
                                icon: Icons.event_available_rounded,
                                accent: const Color(0xFF4779B9),
                                caption: 'برنامه‌های نزدیک موعد',
                                onTap: () => _open(context, const PreventiveMaintenancePage()),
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
                                icon: Icons.factory_rounded,
                                title: 'کارخانه مرجع',
                                subtitle: 'نصب بانک جامع تجهیزات، PM و فرم‌های آماده',
                                accent: const Color(0xFF0D7778),
                                onTap: () => _openReferencePlant(context),
                              ),
                              _ModuleCard(
                                icon: Icons.calendar_month_rounded,
                                title: 'برنامه نگهداری',
                                subtitle: 'برنامه، سررسید و تولید کار',
                                accent: const Color(0xFF4779B9),
                                onTap: () => _open(context, const PreventiveMaintenancePage()),
                              ),
                              _ModuleCard(
                                icon: Icons.assignment_rounded,
                                title: 'درخواست و دستورکار',
                                subtitle: 'ارجاع، اجرا و خاتمه عملیات',
                                accent: const Color(0xFFD18B32),
                                onTap: () => _open(context, const WorkOrdersPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.handyman_rounded,
                                title: 'تعمیرات و اورهال',
                                subtitle: 'تعمیرات اساسی و توقف برنامه‌ریزی‌شده',
                                accent: const Color(0xFFB95C52),
                                onTap: () => _open(
                                  context,
                                  const WorkOrdersPage(typeFilter: 'overhaul'),
                                ),
                              ),
                              _ModuleCard(
                                icon: Icons.analytics_rounded,
                                title: 'گزارش‌های مدیریتی',
                                subtitle: 'شاخص‌ها و تحلیل عملکرد',
                                accent: const Color(0xFF7864A8),
                                onTap: () => _open(context, const ReportsPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.fact_check_rounded,
                                title: 'فرم‌های اجرایی و سوابق',
                                subtitle: 'قالب‌های بازرسی و سرویس، گزارش اجرا و چاپ A4',
                                accent: const Color(0xFF528A69),
                                onTap: () => _open(context, const FormsDocumentsPage()),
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

  Future<void> _openReferencePlant(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ReferencePlantPage()),
    );
    if (mounted) await _loadDashboard();
  }

  Widget _emptyPlantSetupCard(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFD8E9E8)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0B164653),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F3F1),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(
                    Icons.factory_rounded,
                    color: Color(0xFF0D7778),
                    size: 25,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'بانک تجهیزات این کارخانه هنوز راه‌اندازی نشده است',
                        style: TextStyle(
                          color: Color(0xFF173F4B),
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'برای شروع، بسته کارخانه مرجع را نصب و خانواده‌های موردنیاز را انتخاب کن.',
                        style: TextStyle(
                          color: Color(0xFF718790),
                          fontSize: 11,
                          height: 1.7,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SetupCountChip(value: '۱۲', label: 'خانواده تجهیز'),
                _SetupCountChip(value: '۵۶', label: 'نوع تجهیز'),
                _SetupCountChip(value: '۶۰', label: 'دارایی نمونه'),
                _SetupCountChip(value: '۷۰', label: 'فرم آماده'),
              ],
            ),
            const SizedBox(height: 15),
            FilledButton.icon(
              onPressed: () => _openReferencePlant(context),
              icon: const Icon(Icons.playlist_add_check_circle_rounded),
              label: const Text('راه‌اندازی کارخانه و افزودن تجهیزات'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D7778),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              'اطلاعات نمونه جایگزین شناسنامه واقعی نیست؛ نصب، غیرمخرب و قابل تکرار است و داده‌های فعلی را حذف نمی‌کند.',
              style: TextStyle(
                color: Color(0xFF899BA2),
                fontSize: 10,
                height: 1.7,
              ),
            ),
          ],
        ),
      );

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

class _SetupCountChip extends StatelessWidget {
  const _SetupCountChip({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F6F7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Color(0xFF176D70),
                fontSize: 14,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF6F858E),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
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
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE5ECF0)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x060D3142),
                  blurRadius: 16,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 47,
                      height: 47,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [accent.withValues(alpha: .18), accent.withValues(alpha: .07)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(icon, color: accent, size: 25),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.arrow_outward_rounded,
                      color: Color(0xFF9BAEB6),
                      size: 17,
                    ),
                  ],
                ),
                const SizedBox(height: 17),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF234653),
                      ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        height: 1.6,
                        color: const Color(0xFF8599A2),
                      ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _IndustrialIllustrationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = Colors.white;
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .018
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final baseY = size.height * .83;
    canvas.drawRect(
      Rect.fromLTWH(size.width * .06, baseY, size.width * .88, size.height * .11),
      fill,
    );

    void building(double x, double y, double w, double h) {
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), fill);
      final rows = (h / (size.height * .15)).floor().clamp(1, 5);
      final columns = (w / (size.width * .12)).floor().clamp(1, 4);
      for (var row = 0; row < rows; row++) {
        for (var col = 0; col < columns; col++) {
          final window = Rect.fromLTWH(
            x + w * .12 + col * w * .22,
            y + h * .12 + row * h * .21,
            w * .09,
            h * .08,
          );
          canvas.drawRect(window, line);
        }
      }
    }

    building(size.width * .08, size.height * .42, size.width * .24, size.height * .41);
    building(size.width * .38, size.height * .26, size.width * .25, size.height * .57);
    building(size.width * .69, size.height * .48, size.width * .23, size.height * .35);

    canvas.drawRect(
      Rect.fromLTWH(size.width * .46, size.height * .12, size.width * .08, size.height * .14),
      fill,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * .73, size.height * .28, size.width * .07, size.height * .20),
      fill,
    );
    canvas.drawLine(
      Offset(size.width * .14, size.height * .37),
      Offset(size.width * .14, size.height * .19),
      line,
    );
    canvas.drawLine(
      Offset(size.width * .14, size.height * .19),
      Offset(size.width * .22, size.height * .19),
      line,
    );
    canvas.drawLine(
      Offset(size.width * .22, size.height * .19),
      Offset(size.width * .22, size.height * .37),
      line,
    );
    canvas.drawCircle(Offset(size.width * .80, size.height * .17), size.width * .045, line);
    canvas.drawLine(
      Offset(size.width * .80, size.height * .215),
      Offset(size.width * .80, size.height * .28),
      line,
    );
  }

  @override
  bool shouldRepaint(covariant _IndustrialIllustrationPainter oldDelegate) => false;
}
