import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'oidc_auth_service.dart';
import 'access_management_page.dart';
import 'asset_registry_page.dart';
import 'asset_workbench_page.dart';
import 'forms_documents_page.dart';
import 'maintenance_copilot_page.dart';
import 'maintenance_intelligence.dart';
import 'preventive_maintenance_page.dart';
import 'reference_plant_page.dart';
import 'reports_page.dart';
import 'work_orders_page.dart';

class ExecutiveCommandPage extends StatefulWidget {
  const ExecutiveCommandPage({super.key});

  @override
  State<ExecutiveCommandPage> createState() => _ExecutiveCommandPageState();
}

class _ExecutiveCommandPageState extends State<ExecutiveCommandPage> {
  static const _ink = Color(0xFF132D3A);
  static const _muted = Color(0xFF718590);
  static const _line = Color(0xFFE5EBEF);
  static const _canvas = Color(0xFFF4F6F8);

  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _duePlans = [];
  bool _loading = false;
  bool _connected = false;
  bool _hasSession = false;
  bool _authBusy = false;
  final TextEditingController _apiUrlController = TextEditingController();
  final TextEditingController _issuerController = TextEditingController();
  DateTime? _lastUpdated;

  static const int _dashboardSection = 0;
  static const int _assetsSection = 1;
  static const int _pmSection = 2;
  static const int _ordersSection = 3;
  static const int _reportsSection = 4;
  static const int _referenceSection = 5;
  static const int _formsSection = 6;
  static const int _assistantSection = 7;
  static const int _accessSection = 8;

  int _activeSection = _dashboardSection;
  final Set<int> _visitedSections = {_dashboardSection};

  MaintenanceInsightSnapshot get _insights => MaintenanceInsightSnapshot.build(
        assets: _assets,
        orders: _orders,
        duePlans: _duePlans,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreAndLoad());
  }

  Future<void> _restoreAndLoad() async {
    final restored = await DemoApiSession.restoreSession();
    if (_apiUrlController.text.isEmpty &&
        DemoApiSession.baseUrl != 'http://127.0.0.1:5080') {
      _apiUrlController.text = DemoApiSession.baseUrl;
    }
    final savedIssuer = await DaberiaOidcAuthService.readSavedIssuer();
    if (_issuerController.text.isEmpty && savedIssuer != null) {
      _issuerController.text = savedIssuer;
    }

    if (!mounted) return;
    if (!restored || DemoApiSession.bearerToken.isEmpty) {
      setState(() {
        _hasSession = false;
        _connected = false;
      });
      return;
    }
    setState(() => _hasSession = true);
    await _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    if (DemoApiSession.bearerToken.isEmpty) {
      final restored = await DemoApiSession.restoreSession();
      if (!restored) {
        if (mounted) setState(() => _hasSession = false);
        return;
      }
    }
    if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
    DemoApiSession.beginReadCycle();
    setState(() {
      _loading = true;
      _hasSession = true;
    });
    try {
      final api = DemoApiSession.client;
      final results = await Future.wait([
        api.listAssetRegistry(),
        api.listWorkOrders(),
        api.listDuePlans(),
      ]);
      if (!mounted) return;
      setState(() {
        _assets = results[0];
        _orders = results[1];
        _duePlans = results[2];
        _connected = !DemoApiSession.offlineReadOnlyMode;
        _lastUpdated = DateTime.now();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _connected = false);
      _notify('دریافت اطلاعات کامل نشد: ' + error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _connectWithOidc() async {
    if (_authBusy) return;
    final apiUrl = _apiUrlController.text.trim();
    final issuer = _issuerController.text.trim();
    setState(() => _authBusy = true);
    try {
      await DemoApiSession.configureOidc(apiUrl: apiUrl, issuer: issuer);
      await DaberiaOidcAuthService.instance.initialize(issuer);
      await DaberiaOidcAuthService.instance.signIn();
      final token = await DaberiaOidcAuthService.instance.getAccessToken(
        minValidity: const Duration(seconds: 45),
      );
      if (token == null || token.isEmpty) {
        throw StateError('ورود انجام شد اما توکن API دریافت نشد.');
      }

      DemoApiSession.bearerToken = token;
      DemoApiSession.oidcMode = true;
      if (!mounted) return;
      setState(() {
        _hasSession = true;
        _connected = false;
      });
      await _loadDashboard();
      _notify('ورود سازمانی انجام شد.');
    } catch (error) {
      if (mounted) _notify('ورود سازمانی ناموفق بود: $error');
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  Future<void> _signOut() async {
    if (_authBusy) return;
    setState(() => _authBusy = true);
    try {
      await DemoApiSession.signOutOidc();
      if (!mounted) return;
      setState(() {
        _hasSession = false;
        _connected = false;
        _assets = [];
        _orders = [];
        _duePlans = [];
        _lastUpdated = null;
        _activeSection = _dashboardSection;
        _visitedSections
          ..clear()
          ..add(_dashboardSection);
      });
      _notify('از حساب سازمانی خارج شدید.');
    } catch (error) {
      if (mounted) _notify('خروج کامل نشد: $error');
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  void _selectSection(int section) {
    if (section < _dashboardSection || section > _accessSection || !mounted) return;
    if (!_hasSession && section != _dashboardSection) {
      _notify('برای دسترسی به بخش‌های عملیاتی ابتدا با حساب سازمانی وارد شوید.');
      return;
    }
    setState(() {
      _activeSection = section;
      _visitedSections.add(section);
    });
  }

  Future<void> _open(Widget page) async {
    if (page is AssetRegistryPage) {
      _selectSection(_assetsSection);
    } else if (page is PreventiveMaintenancePage) {
      _selectSection(_pmSection);
    } else if (page is WorkOrdersPage) {
      _selectSection(_ordersSection);
    } else if (page is ReportsPage) {
      _selectSection(_reportsSection);
    } else if (page is ReferencePlantPage) {
      _selectSection(_referenceSection);
    } else if (page is FormsDocumentsPage) {
      _selectSection(_formsSection);
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => page),
      );
      if (mounted) await _loadDashboard();
    }
  }

  void _openCopilot() => _selectSection(_assistantSection);

  Widget _sectionContent(int section, {required bool wide}) {
    switch (section) {
      case _dashboardSection:
        return Column(
          children: [
            _topBar(wide: wide),
            Expanded(
              child: _hasSession
                  ? RefreshIndicator(
                      onRefresh: _loadDashboard,
                      color: const Color(0xFF0D8580),
                      child: _dashboardBody(MediaQuery.of(context).size.width),
                    )
                  : _connectionRequired(),
            ),
          ],
        );
      case _assetsSection:
        return const AssetRegistryPage();
      case _pmSection:
        return const PreventiveMaintenancePage();
      case _ordersSection:
        return const WorkOrdersPage();
      case _reportsSection:
        return const ReportsPage();
      case _referenceSection:
        return const ReferencePlantPage();
      case _formsSection:
        return const FormsDocumentsPage();
      case _accessSection:
        return const AccessManagementPage();
      case _assistantSection:
        return MaintenanceCopilotPage(
          assets: _assets,
          orders: _orders,
          duePlans: _duePlans,
          onDataChanged: _loadDashboard,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  void _notify(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _canvas,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 1120;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (wide) _sidebar(),
                    Expanded(
                      child: IndexedStack(
                        index: _activeSection,
                        children: List<Widget>.generate(
                          _accessSection + 1,
                          (section) => _visitedSections.contains(section)
                              ? _sectionContent(section, wide: wide)
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: MediaQuery.of(context).size.width < 1120
              ? _bottomNavigation()
              : null,
        ),
      );

  Widget _topBar({required bool wide}) => Container(
        height: 74,
        padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 18),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: _line)),
        ),
        child: Row(
          children: [
            if (!wide) ...[
              Container(
                height: 40,
                width: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF123C49),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Center(
                  child: Text(
                    'D',
                    style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: -1),
                  ),
                ),
              ),
              const SizedBox(width: 11),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    wide ? 'مرکز فرمان نگهداری و دارایی‌ها' : 'DABERIA | دابریا',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: .25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _lastUpdated == null
                        ? (wide ? 'نمای یکپارچه وضعیت تجهیزات و عملیات' : 'مرکز کنترل مهندسی نگهداری')
                        : 'آخرین دریافت اطلاعات: ' + _clock(_lastUpdated!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 10),
                  ),
                ],
              ),
            ),
            _connectionPill(),
            if (DemoApiSession.oidcMode) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'خروج از حساب سازمانی',
                onPressed: _authBusy ? null : _signOut,
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
            if (wide) ...[
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                onPressed: () => _open(const WorkOrdersPage()),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE6F1F1),
                  foregroundColor: const Color(0xFF176B70),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                icon: const Icon(Icons.add_task_rounded, size: 17),
                label: const Text(
                  'ورود به صف دستورکار',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                ),
              ),
            ],
            const SizedBox(width: 10),
            IconButton.filledTonal(
              onPressed: _loading ? null : _loadDashboard,
              tooltip: 'همگام‌سازی داده‌ها',
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFEAF2F3),
                foregroundColor: const Color(0xFF176B70),
              ),
              icon: _loading
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded),
            ),
          ],
        ),
      );

  Widget _connectionPill() {
    final label = !_hasSession
        ? 'بدون نشست'
        : _connected
            ? 'متصل'
            : DemoApiSession.offlineReadOnlyMode
                ? 'آفلاین'
                : 'قطع اتصال';
    final color = _connected
        ? const Color(0xFF16836D)
        : const Color(0xFFB36B36);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _sidebar() => Container(
        width: 252,
        decoration: const BoxDecoration(
          color: Color(0xFF102D39),
          border: Border(left: BorderSide(color: Color(0xFF23434F))),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 24, 19, 25),
              child: Row(
                children: [
                  Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF1BA89B), Color(0xFF0C737B)], begin: Alignment.topRight, end: Alignment.bottomLeft),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.factory_rounded, color: Colors.white, size: 23),
                  ),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('DABERIA', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
                        SizedBox(height: 3),
                        Text('دابریا | مهندسی نگهداری و دارایی', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Color(0xFF9AB3BC), fontSize: 8, letterSpacing: .7)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _menuGroupLabel('کار روزانه'),
            _navItem(Icons.grid_view_rounded, 'مرکز فرمان', selected: _activeSection == _dashboardSection, onTap: () => _selectSection(_dashboardSection)),
            _navItem(Icons.precision_manufacturing_rounded, 'بانک تجهیزات', selected: _activeSection == _assetsSection, onTap: () => _selectSection(_assetsSection)),
            _navItem(Icons.event_repeat_rounded, 'برنامه PM و بازرسی', selected: _activeSection == _pmSection, onTap: () => _selectSection(_pmSection)),
            _navItem(Icons.assignment_rounded, 'صف دستورکارها', selected: _activeSection == _ordersSection, onTap: () => _selectSection(_ordersSection)),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 9),
              child: Text('کنترل و مستندات', style: TextStyle(color: Color(0xFF7896A0), fontSize: 10, fontWeight: FontWeight.w800)),
            ),
            _navItem(Icons.analytics_rounded, 'گزارش عملیات', selected: _activeSection == _reportsSection, onTap: () => _selectSection(_reportsSection)),
            _navItem(Icons.factory_rounded, 'پیکربندی کارخانه و مرجع فنی', selected: _activeSection == _referenceSection, onTap: () => _selectSection(_referenceSection)),
            _navItem(Icons.description_rounded, 'فرم‌ها و مدارک', selected: _activeSection == _formsSection, onTap: () => _selectSection(_formsSection)),
            _navItem(Icons.admin_panel_settings_outlined, 'مدیریت کاربران و دسترسی', selected: _activeSection == _accessSection, onTap: () => _selectSection(_accessSection)),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 9),
              child: Text('پشتیبانی تصمیم', style: TextStyle(color: Color(0xFF7896A0), fontSize: 10, fontWeight: FontWeight.w800)),
            ),
            _navItem(Icons.auto_awesome_rounded, 'دستیار نگهداری', selected: _activeSection == _assistantSection, accent: true, onTap: _openCopilot),
            const Spacer(),
            Container(
              margin: const EdgeInsets.all(14),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: const Color(0xFF1A3D49), borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFF2C515B))),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.account_tree_outlined, color: Color(0xFF71CFC0), size: 16),
                      SizedBox(width: 7),
                      Expanded(child: Text('ترتیب اجرای کار', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800))),
                    ],
                  ),
                  SizedBox(height: 7),
                  Text('تجهیز ← برنامه ← دستورکار ← ثبت اجرا و گزارش', style: TextStyle(color: Color(0xFF9BB2B9), fontSize: 9, height: 1.7)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _menuGroupLabel(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 9),
        child: Text(title, style: const TextStyle(color: Color(0xFF7896A0), fontSize: 10, fontWeight: FontWeight.w800)),
      );

  Widget _navItem(IconData icon, String title, {required VoidCallback onTap, bool selected = false, bool accent = false}) {
    final foreground = selected
        ? Colors.white
        : accent
            ? const Color(0xFF77D8C8)
            : const Color(0xFFB6C7CC);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 2),
      child: Material(
        color: selected ? const Color(0xFF176D70) : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 19, color: foreground),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 11,
                      fontWeight: selected || accent ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                if (selected) const Icon(Icons.chevron_left_rounded, color: Colors.white70, size: 17),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomNavigation() => NavigationBar(
        height: 68,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFE3F2EF),
        selectedIndex: _activeSection <= _ordersSection ? _activeSection : 4,
        onDestinationSelected: (index) {
          if (index == 4) {
            _showMoreMenu();
          } else {
            _selectSection(index);
          }
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: 'خانه'),
          NavigationDestination(icon: Icon(Icons.precision_manufacturing_outlined), selectedIcon: Icon(Icons.precision_manufacturing_rounded), label: 'تجهیزات'),
          NavigationDestination(icon: Icon(Icons.event_repeat_outlined), selectedIcon: Icon(Icons.event_repeat_rounded), label: 'برنامه PM'),
          NavigationDestination(icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment_rounded), label: 'دستورکار'),
          NavigationDestination(icon: Icon(Icons.more_horiz_rounded), selectedIcon: Icon(Icons.more_horiz_rounded), label: 'بیشتر'),
        ],
      );

  Future<void> _showMoreMenu() async {
    final section = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 2, 20, 12),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('بخش‌های تکمیلی', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _ink)),
                ),
              ),
              _moreMenuItem(sheetContext, Icons.analytics_outlined, 'گزارش عملیات', 'آمار اجرا و سوابق نگهداری', _reportsSection),
              _moreMenuItem(sheetContext, Icons.factory_outlined, 'پیکربندی کارخانه و مرجع فنی', 'تعریف ساختار پایه و داده‌های مرجع', _referenceSection),
              _moreMenuItem(sheetContext, Icons.description_outlined, 'فرم‌ها و مدارک', 'چک‌لیست‌ها، فرم‌های اجرا و مستندات', _formsSection),
              _moreMenuItem(sheetContext, Icons.admin_panel_settings_outlined, 'مدیریت کاربران و دسترسی', 'اعضا، نقش‌ها و لغو دسترسی', _accessSection),
              _moreMenuItem(sheetContext, Icons.auto_awesome_outlined, 'دستیار نگهداری', 'تحلیل و پیشنهاد با تأیید کاربر', _assistantSection),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
    if (section != null) _selectSection(section);
  }

  Widget _moreMenuItem(BuildContext sheetContext, IconData icon, String title, String subtitle, int section) =>
      ListTile(
        leading: Icon(icon, color: const Color(0xFF176B70)),
        title: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 10)),
        onTap: () => Navigator.pop(sheetContext, section),
      );

  Widget _dashboardBody(double screenWidth) {
    final insights = _insights;
    final horizontal = screenWidth >= 1400 ? 34.0 : screenWidth >= 800 ? 24.0 : 14.0;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1500),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _introPanel(insights, screenWidth),
              const SizedBox(height: 17),
              _metricCards(insights, screenWidth),
              const SizedBox(height: 20),
              _adaptiveRow(
                screenWidth,
                _decisionPanel(insights),
                _actionPanel(insights),
                leftFlex: 6,
                rightFlex: 5,
              ),
              const SizedBox(height: 18),
              _adaptiveRow(
                screenWidth,
                _riskPanel(insights),
                _schedulePanel(insights),
                leftFlex: 6,
                rightFlex: 5,
              ),
              const SizedBox(height: 18),
              _engineeringWorkQueue(),
              const SizedBox(height: 18),
              _assistantBanner(insights),
              const SizedBox(height: 19),
              _workflowGuide(),
              const SizedBox(height: 19),
              _engineeringNote(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _introPanel(MaintenanceInsightSnapshot insights, double screenWidth) {
    final desktop = screenWidth >= 900;
    return Container(
      constraints: const BoxConstraints(minHeight: 206),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF102E3B), Color(0xFF0D5961), Color(0xFF117C76)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(23),
        boxShadow: const [
          BoxShadow(color: Color(0x20102E3B), blurRadius: 22, offset: Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Stack(
          children: [
            Positioned(left: -42, top: -95, child: Container(width: 260, height: 260, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: .07), width: 28)))),
            Positioned(left: 150, bottom: -155, child: Container(width: 300, height: 300, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: .06), width: 38)))),
            Padding(
              padding: EdgeInsets.all(desktop ? 27 : 20),
              child: desktop
                  ? Row(
                      children: [
                        Expanded(flex: 7, child: _introText(insights)),
                        const SizedBox(width: 22),
                        Expanded(flex: 4, child: _shiftSnapshot(insights)),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _introText(insights),
                        const SizedBox(height: 16),
                        _shiftSnapshot(insights),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _introText(MaintenanceInsightSnapshot insights) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(30), border: Border.all(color: Colors.white.withValues(alpha: .16))),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.radar_rounded, color: Color(0xFF8DE5D2), size: 15),
                SizedBox(width: 7),
                Text('DABERIA  •  دابریا', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: .6)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('مرکز کنترل مهندسی دارایی\nو اجرای نگهداری کارخانه', style: TextStyle(color: Colors.white, fontSize: 25, height: 1.35, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Text(
            insights.totalAssets == 0
                ? 'پرونده تجهیز، برنامه PM، دستورکار، بازرسی و شواهد اجرایی را در یک گردش‌کار مهندسی به هم متصل کن.'
                : 'اطلاعات ' + insights.totalAssets.toString() + ' تجهیز با صف دستورکارها، برنامه‌های سررسید و کنترل‌های اجرایی یکپارچه شده است.',
            style: const TextStyle(color: Color(0xFFD4E5E5), fontSize: 11.5, height: 1.8),
          ),
          const SizedBox(height: 15),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _heroButton('گفتگو با دستیار', Icons.auto_awesome_rounded, _openCopilot, filled: true),
              _heroButton('بررسی تجهیزات', Icons.precision_manufacturing_rounded, () => _open(const AssetRegistryPage())),
            ],
          ),
        ],
      );

  Widget _heroButton(String title, IconData icon, VoidCallback action, {bool filled = false}) => OutlinedButton.icon(
        onPressed: action,
        icon: Icon(icon, size: 16),
        label: Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
        style: OutlinedButton.styleFrom(
          backgroundColor: filled ? Colors.white : Colors.white.withValues(alpha: .06),
          foregroundColor: filled ? const Color(0xFF145E62) : Colors.white,
          side: BorderSide(color: filled ? Colors.white : Colors.white.withValues(alpha: .32)),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        ),
      );

  Widget _shiftSnapshot(MaintenanceInsightSnapshot insights) {
    final controls = [
      ('دستورکار بحرانی / اضطراری', insights.criticalOpenOrders.length, Icons.priority_high_rounded),
      ('PM عقب‌افتاده', insights.overduePlans.length, Icons.event_busy_rounded),
      ('دستورکار بدون مسئول', insights.unassignedOrders.length, Icons.person_off_outlined),
      ('شناسنامه ناقص تجهیز', insights.incompleteAssets.length, Icons.assignment_late_outlined),
    ];
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('کنترل شروع شیفت', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(color: const Color(0xFF7EE0C9).withValues(alpha: .13), borderRadius: BorderRadius.circular(20)),
                child: const Text('داده عملیاتی', style: TextStyle(color: Color(0xFFBDEBE0), fontSize: 8, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 11),
          ...controls.map((item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(item.$3, size: 16, color: const Color(0xFF9EDFD2)),
                    const SizedBox(width: 9),
                    Expanded(child: Text(item.$1, style: const TextStyle(color: Color(0xFFE0EEEE), fontSize: 9.5, fontWeight: FontWeight.w600))),
                    Text(item.$2.toString(), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                  ],
                ),
              )),
          const SizedBox(height: 7),
          const Text(
            'مقادیر از دستورکارها، برنامه‌های PM و شناسنامه‌های دریافت‌شده استخراج شده‌اند.',
            style: TextStyle(color: Color(0xFFB1CECE), fontSize: 8.5, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _metricCards(MaintenanceInsightSnapshot insights, double width) {
    final metrics = [
      _Metric('تجهیزات فعال', insights.totalAssets.toString(), 'در بانک دارایی', Icons.precision_manufacturing_rounded, const Color(0xFF16877F), () => _open(const AssetRegistryPage())),
      _Metric('تجهیزات اولویت‌دار', insights.highRiskCount.toString(), 'نیازمند بازبینی فنی', Icons.warning_amber_rounded, const Color(0xFFCC754D), () => _open(const AssetRegistryPage())),
      _Metric('دستورکارهای باز', insights.totalOpenOrders.toString(), insights.unassignedOrders.length.toString() + ' مورد بدون مسئول', Icons.assignment_late_rounded, const Color(0xFF4F7DB7), () => _open(const WorkOrdersPage())),
      _Metric('برنامه‌های سررسید', insights.duePlanCount.toString(), insights.overduePlans.length.toString() + ' مورد عقب‌افتاده', Icons.event_repeat_rounded, const Color(0xFF8B70B8), () => _open(const PreventiveMaintenancePage())),
    ];
    final columns = width >= 1120 ? 4 : 2;
    return GridView.count(
      crossAxisCount: columns,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: width < 500 ? 1.55 : width < 850 ? 2.05 : 2.35,
      children: metrics.map(_metricCard).toList(growable: false),
    );
  }

  Widget _metricCard(_Metric metric) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: metric.onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _line),
              boxShadow: const [BoxShadow(color: Color(0x070C2832), blurRadius: 16, offset: Offset(0, 5))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(width: 35, height: 35, decoration: BoxDecoration(color: metric.accent.withValues(alpha: .10), borderRadius: BorderRadius.circular(11)), child: Icon(metric.icon, color: metric.accent, size: 19)),
                    const Spacer(),
                    const Icon(Icons.north_west_rounded, size: 14, color: Color(0xFF9AAAB1)),
                  ],
                ),
                Text(metric.value, style: const TextStyle(color: _ink, fontSize: 27, fontWeight: FontWeight.w900, height: 1)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(metric.title, style: const TextStyle(color: _ink, fontSize: 11, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(metric.caption, style: const TextStyle(color: _muted, fontSize: 9.5)),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  Widget _adaptiveRow(double width, Widget first, Widget second, {int leftFlex = 1, int rightFlex = 1}) {
    if (width < 920) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: 15), second],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: leftFlex, child: first),
        const SizedBox(width: 15),
        Expanded(flex: rightFlex, child: second),
      ],
    );
  }

  Widget _panel({required String title, required String subtitle, required Widget child, Widget? trailing}) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line),
          boxShadow: const [BoxShadow(color: Color(0x060B2632), blurRadius: 16, offset: Offset(0, 5))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(color: _ink, fontSize: 13, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(subtitle, style: const TextStyle(color: _muted, fontSize: 9.5)),
                    ],
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      );

  Widget _decisionPanel(MaintenanceInsightSnapshot insights) => _panel(
        title: 'نمای تصمیم‌گیری مهندسی',
        subtitle: 'مهم‌ترین نشانه‌ها در داده‌های فعلی، به ترتیب اثر عملیاتی',
        trailing: _smallTag('قابل توضیح', const Color(0xFF247E73)),
        child: Column(
          children: [
            _decisionBar(
              'تجهیزات پرریسک',
              insights.highRiskCount.toString(),
              insights.totalAssets == 0 ? 0 : insights.highRiskCount / insights.totalAssets,
              const Color(0xFFD77B50),
            ),
            const SizedBox(height: 12),
            _decisionBar(
              'دستورکار بدون مسئول',
              insights.unassignedOrders.length.toString(),
              insights.totalOpenOrders == 0 ? 0 : insights.unassignedOrders.length / insights.totalOpenOrders,
              const Color(0xFF587FB2),
            ),
            const SizedBox(height: 12),
            _decisionBar(
              'PM عقب‌افتاده',
              insights.overduePlans.length.toString(),
              insights.duePlanCount == 0 ? 0 : insights.overduePlans.length / insights.duePlanCount,
              const Color(0xFF9D78B8),
            ),
            const SizedBox(height: 12),
            _decisionBar(
              'شناسنامه ناقص',
              insights.incompleteAssets.length.toString(),
              insights.totalAssets == 0 ? 0 : insights.incompleteAssets.length / insights.totalAssets,
              const Color(0xFFB88A49),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFF5F8F9), borderRadius: BorderRadius.circular(12)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline_rounded, color: Color(0xFFB27B37), size: 18),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      insights.generatedInsightCount == 0 && insights.incompleteAssets.isEmpty
                          ? 'در داده‌های فعلی هشدار عملیاتی برجسته‌ای دیده نشد. این به معنی سلامت قطعی تجهیزات نیست؛ برای ارزیابی وضعیت، داده‌های بازرسی و اندازه‌گیری نیز لازم‌اند.'
                          : 'موتور تصمیم‌یار ' + insights.generatedInsightCount.toString() + ' نشانه عملیاتی را برای بررسی اولویت‌بندی کرده است. ' +
                              insights.incompleteAssets.length.toString() +
                              ' شناسنامه نیز به تکمیل اطلاعات هویتی نیاز دارد؛ روی موارد پرریسک بزن تا دلایل امتیازدهی را ببینی.',
                      style: const TextStyle(color: Color(0xFF60747E), fontSize: 10, height: 1.8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _decisionBar(String title, String value, double ratio, Color color) {
    final progress = ratio.clamp(0.0, 1.0);
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: const TextStyle(color: Color(0xFF506570), fontSize: 10, fontWeight: FontWeight.w700))),
            Text(value, style: const TextStyle(color: _ink, fontSize: 12, fontWeight: FontWeight.w900)),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            minHeight: 8,
            value: progress,
            backgroundColor: const Color(0xFFF0F3F5),
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }

  Widget _smallTag(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800)),
      );

  Widget _actionPanel(MaintenanceInsightSnapshot insights) {
    final actions = <_ActionItem>[];
    if (insights.criticalOpenOrders.isNotEmpty) {
      actions.add(_ActionItem(
        'موارد بحرانی و اضطراری را تعیین تکلیف کن',
        insights.criticalOpenOrders.length.toString() + ' دستورکار با اولویت بحرانی یا نوع اضطراری باز است.',
        'بازبینی صف',
        Icons.priority_high_rounded,
        const Color(0xFFB94E47),
        () => _open(const WorkOrdersPage()),
      ));
    }
    if (insights.overduePlans.isNotEmpty || insights.duePlanCount > 0) {
      actions.add(_ActionItem(
        'برنامه‌های PM و بازرسی سررسیدشده را بازبینی کن',
        insights.overduePlans.length.toString() + ' برنامه عقب‌افتاده؛ هر برنامه باید جداگانه بررسی و صادر شود.',
        'بازبینی برنامه‌ها',
        Icons.event_repeat_rounded,
        const Color(0xFF8E6CB1),
        () => _open(const PreventiveMaintenancePage()),
      ));
    }
    if (insights.unassignedOrders.isNotEmpty) {
      actions.add(_ActionItem(
        'دستورکارهای بدون مسئول را تخصیص بده',
        insights.unassignedOrders.length.toString() + ' دستورکار هنوز مسئول اجرایی ثبت‌شده ندارند.',
        'تخصیص کار',
        Icons.person_search_rounded,
        const Color(0xFF4F7CB0),
        () => _open(const WorkOrdersPage()),
      ));
    }
    if (insights.highRiskCount > 0 && insights.risks.isNotEmpty) {
      actions.add(_ActionItem(
        'تجهیزات با ریسک بالا را بازبینی کن',
        insights.risks.where((item) => item.level == 'بالا' || item.level == 'بحرانی').length.toString() + ' تجهیز نیازمند ارزیابی مسئول فنی است.',
        'مشاهده تجهیزات',
        Icons.health_and_safety_outlined,
        const Color(0xFFB87949),
        () => _open(const AssetRegistryPage()),
      ));
    }
    if (insights.incompleteAssets.isNotEmpty) {
      actions.add(_ActionItem(
        'شناسنامه‌های ناقص را تکمیل کن',
        insights.incompleteAssets.length.toString() + ' تجهیز حداقل یکی از فیلدهای هویتی مهم را ندارد.',
        'تکمیل شناسنامه',
        Icons.assignment_late_outlined,
        const Color(0xFF6D82A8),
        () => _open(const AssetRegistryPage()),
      ));
    }
    if (actions.isEmpty) {
      actions.add(_ActionItem(
        'بازبینی روزانه را انجام بده',
        'فعلاً موردی با اولویت بالا از روی داده‌های ثبت‌شده پیدا نشد؛ برنامه‌ها و نتایج بازرسی را مرور کن.',
        'مرور PM',
        Icons.fact_check_outlined,
        const Color(0xFF16877F),
        () => _open(const PreventiveMaintenancePage()),
      ));
    }
    return _panel(
      title: 'اقدام‌های پیشنهادی امروز',
      subtitle: 'کارهایی که می‌توانی همین‌جا شروع یا پیگیری کنی',
      trailing: _smallTag(actions.length.toString() + ' اقدام', const Color(0xFF477E78)),
      child: Column(
        children: actions.take(5).map((item) => _actionTile(item)).toList(growable: false),
      ),
    );
  }

  Widget _actionTile(_ActionItem item) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: const Color(0xFFFAFBFC),
            border: Border.all(color: _line),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: item.color.withValues(alpha: .10), borderRadius: BorderRadius.circular(11)), child: Icon(item.icon, color: item.color, size: 19)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, style: const TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(item.description, style: const TextStyle(color: _muted, fontSize: 9, height: 1.6)),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              TextButton(
                onPressed: item.onTap,
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8), visualDensity: VisualDensity.compact),
                child: Text(item.action, style: TextStyle(color: item.color, fontSize: 9, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      );

  Widget _riskPanel(MaintenanceInsightSnapshot insights) => _panel(
        title: 'فهرست تجهیزات نیازمند بازبینی',
        subtitle: 'اولویت بررسی بر پایه بحرانیّت ثبت‌شده، دستورکار و PM',
        trailing: TextButton(
          onPressed: () => _open(const AssetRegistryPage()),
          child: const Text('همه تجهیزات', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
        ),
        child: insights.risks.isEmpty
            ? _emptyMessage('تجهیزی برای تحلیل وجود ندارد.', Icons.precision_manufacturing_outlined)
            : Column(
                children: insights.risks.take(5).map((risk) => _riskTile(risk)).toList(growable: false),
              ),
      );

  Widget _riskTile(AssetRiskAssessment risk) {
    final color = _riskColor(risk.level);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: const Color(0xFFFAFBFC),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => _showRiskDetails(risk),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.precision_manufacturing_rounded, color: color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(risk.assetName, style: const TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text(risk.assetCode + '  •  ' + risk.openOrderCount.toString() + ' دستورکار باز  •  ' + risk.overduePlanCount.toString() + ' PM عقب‌افتاده', style: const TextStyle(color: _muted, fontSize: 8.5)),
                    ],
                  ),
                ),
                _smallTag(risk.level, color),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_left_rounded, color: Color(0xFF9AAAB1), size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showRiskDetails(AssetRiskAssessment risk) {
    final factors = risk.factors.isEmpty ? ['عامل افزاینده ریسک در داده‌های فعلی ثبت نشده است.'] : risk.factors;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(risk.assetName, style: const TextStyle(color: _ink, fontSize: 17, fontWeight: FontWeight.w900))),
                    _smallTag('اولویت ' + risk.level, _riskColor(risk.level)),
                  ],
                ),
                const SizedBox(height: 6),
                Text('شناسه تجهیز: ' + risk.assetCode, style: const TextStyle(color: _muted, fontSize: 10)),
                const SizedBox(height: 17),
                const Text('شواهد ثبت‌شده برای بازبینی', style: TextStyle(color: _ink, fontSize: 12, fontWeight: FontWeight.w900)),
                const SizedBox(height: 9),
                ...factors.map((factor) => Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.circle, color: Color(0xFFB47A3A), size: 7),
                          const SizedBox(width: 8),
                          Expanded(child: Text(factor, style: const TextStyle(color: Color(0xFF506570), fontSize: 10, height: 1.6))),
                        ],
                      ),
                    )),
                const SizedBox(height: 8),
                if (risk.missingIdentityFields > 0)
                  Text('هشدار کیفیت داده: ' + risk.missingIdentityFields.toString() + ' مشخصه هویتی از سازنده، مدل، سریال یا تگ ناقص است.', style: const TextStyle(color: Color(0xFF956C37), fontSize: 9.5, height: 1.7)),
                const SizedBox(height: 13),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _open(AssetWorkbenchPage(asset: risk.asset));
                  },
                  icon: const Icon(Icons.folder_open_rounded),
                  label: const Text('رفتن به بانک تجهیزات'),
                ),
                const SizedBox(height: 7),
                const Text('این امتیاز برای اولویت‌بندی بازبینی است و از داده‌های ثبت‌شده ساخته شده؛ مقدار ارتعاش، دما، ضخامت، نرخ خرابی یا وضعیت واقعی تجهیز را حدس نمی‌زند.', style: TextStyle(color: _muted, fontSize: 9, height: 1.6)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _schedulePanel(MaintenanceInsightSnapshot insights) {
    final events = <_ScheduleItem>[];
    for (final plan in insights.duePlans) {
      final date = DateTime.tryParse((plan['nextDueOn'] ?? '').toString());
      if (date == null) continue;
      events.add(_ScheduleItem(
        date: date,
        title: (plan['title'] ?? plan['code'] ?? 'برنامه نگهداری').toString(),
        subtitle: 'برنامه PM / بازرسی',
        isLate: _isBeforeToday(date),
      ));
    }
    for (final order in insights.openOrders) {
      final date = DateTime.tryParse((order['dueAtUtc'] ?? '').toString());
      if (date == null) continue;
      events.add(_ScheduleItem(
        date: date,
        title: (order['title'] ?? order['workOrderNumber'] ?? 'دستورکار').toString(),
        subtitle: 'دستورکار ' + (order['workOrderNumber'] ?? '').toString(),
        isLate: _isBeforeToday(date),
      ));
    }
    events.sort((a, b) => a.date.compareTo(b.date));
    final filtered = events.take(6).toList(growable: false);
    return _panel(
      title: 'تقویم نزدیک عملیات',
      subtitle: 'نزدیک‌ترین موعدهای ثبت‌شده در برنامه‌ها و دستورکارها',
      trailing: IconButton(
        onPressed: () => _open(const PreventiveMaintenancePage()),
        tooltip: 'تقویم کامل',
        icon: const Icon(Icons.calendar_month_rounded, color: Color(0xFF62818A), size: 19),
      ),
      child: filtered.isEmpty
          ? _emptyMessage('برای روزهای آینده موعد ثبت‌شده‌ای در داده‌های دریافتی نیست.', Icons.event_available_outlined)
          : Column(
              children: filtered.map((event) => _scheduleTile(event)).toList(growable: false),
            ),
    );
  }

  Widget _scheduleTile(_ScheduleItem event) {
    final color = event.isLate ? const Color(0xFFB95C52) : const Color(0xFF477C94);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        children: [
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(10)),
            child: Column(
              children: [
                Text(event.date.day.toString().padLeft(2, '0'), style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w900, height: 1)),
                const SizedBox(height: 3),
                Text(_month(event.date.month), style: TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _ink, fontSize: 10, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(event.subtitle, style: const TextStyle(color: _muted, fontSize: 8.5)),
              ],
            ),
          ),
          if (event.isLate) _smallTag('عقب‌افتاده', color),
        ],
      ),
    );
  }

  Widget _engineeringWorkQueue() {
    final now = DateTime.now();
    final queue = _orders.where((order) {
      final status = (order['status'] ?? '').toString();
      if (status == 'completed' || status == 'cancelled') return false;
      final priority = (order['priority'] ?? '').toString();
      final type = (order['workOrderType'] ?? '').toString();
      final due = DateTime.tryParse((order['dueAtUtc'] ?? '').toString())?.toLocal();
      final overdue = due != null && due.isBefore(now);
      return priority == 'critical' || priority == 'high' || type == 'emergency' || overdue;
    }).toList()
      ..sort((a, b) {
        int rank(Map<String, dynamic> order) {
          if (order['priority'] == 'critical' || order['workOrderType'] == 'emergency') return 0;
          if (order['priority'] == 'high') return 1;
          final due = DateTime.tryParse((order['dueAtUtc'] ?? '').toString());
          if (due != null && due.isBefore(DateTime.now().toUtc())) return 2;
          return 3;
        }
        final priorityCompare = rank(a).compareTo(rank(b));
        if (priorityCompare != 0) return priorityCompare;
        final aDue = DateTime.tryParse((a['dueAtUtc'] ?? '').toString()) ?? DateTime(9999);
        final bDue = DateTime.tryParse((b['dueAtUtc'] ?? '').toString()) ?? DateTime(9999);
        return aDue.compareTo(bDue);
      });

    return _panel(
      title: 'صف اقدام مهندسی',
      subtitle: 'دستورکارهای بحرانی، اضطراری، اولویت بالا و سررسیدگذشته از داده واقعی سامانه',
      trailing: TextButton.icon(
        onPressed: () => _open(const WorkOrdersPage()),
        icon: const Icon(Icons.open_in_new_rounded, size: 15),
        label: const Text('همه دستورکارها', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
      ),
      child: queue.isEmpty
          ? _emptyMessage('در داده‌های دریافتی دستورکار اولویت‌دار برای نمایش وجود ندارد.', Icons.assignment_turned_in_outlined)
          : Column(children: queue.take(7).map((order) => _workOrderQueueTile(order)).toList(growable: false)),
    );
  }

  Widget _workOrderQueueTile(Map<String, dynamic> order) {
    final priority = (order['priority'] ?? '').toString();
    final status = (order['status'] ?? '').toString();
    final type = (order['workOrderType'] ?? '').toString();
    final due = DateTime.tryParse((order['dueAtUtc'] ?? '').toString())?.toLocal();
    final overdue = due != null && due.isBefore(DateTime.now());
    final color = overdue || priority == 'critical' || type == 'emergency'
        ? const Color(0xFFB95C52)
        : priority == 'high'
            ? const Color(0xFFD18B32)
            : const Color(0xFF4779B9);
    final assetId = (order['assetId'] ?? '').toString();
    final dueLabel = due == null
        ? 'بدون موعد ثبت‌شده'
        : 'موعد ' + due.year.toString() + '/' + due.month.toString().padLeft(2, '0') + '/' + due.day.toString().padLeft(2, '0');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: const Color(0xFFFAFBFC),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => _open(const WorkOrdersPage()),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(width: 4, height: 48, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text((order['title'] ?? 'بدون عنوان').toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(
                        (order['workOrderNumber'] ?? 'بدون شماره').toString() +
                            '  •  ' + _workOrderTypeLabel(type) +
                            (assetId.isEmpty ? '' : '  •  تجهیز ' + assetId.substring(0, assetId.length > 8 ? 8 : assetId.length)),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 8.5),
                      ),
                      const SizedBox(height: 4),
                      Text(dueLabel, style: TextStyle(color: overdue ? color : _muted, fontSize: 8.5, fontWeight: overdue ? FontWeight.w800 : FontWeight.w500)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _smallTag(_workOrderPriorityLabel(priority), color),
                    const SizedBox(height: 5),
                    _smallTag(_workOrderStatusLabel(status), const Color(0xFF587B89)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _workOrderTypeLabel(String type) {
    switch (type) {
      case 'corrective': return 'اصلاحی';
      case 'preventive': return 'پیشگیرانه';
      case 'inspection': return 'بازرسی';
      case 'emergency': return 'اضطراری';
      case 'overhaul': return 'اورهال';
      default: return type.isEmpty ? 'نامشخص' : type;
    }
  }

  String _workOrderPriorityLabel(String priority) {
    switch (priority) {
      case 'critical': return 'بحرانی';
      case 'high': return 'بالا';
      case 'medium': return 'متوسط';
      case 'low': return 'پایین';
      default: return priority.isEmpty ? 'نامشخص' : priority;
    }
  }

  String _workOrderStatusLabel(String status) {
    switch (status) {
      case 'open': return 'باز';
      case 'assigned': return 'ارجاع‌شده';
      case 'inProgress': return 'در حال اجرا';
      case 'onHold': return 'متوقف';
      case 'completed': return 'تکمیل';
      case 'cancelled': return 'لغو';
      default: return status.isEmpty ? 'نامشخص' : status;
    }
  }

  Widget _assistantBanner(MaintenanceInsightSnapshot insights) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFE9F4F2), Color(0xFFF4F8FA)], begin: Alignment.topRight, end: Alignment.bottomLeft),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFD8EAE6)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 620;
            final text = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, color: Color(0xFF16877F), size: 18),
                    SizedBox(width: 8),
                    Text('دستیار هوشمند نگهداری', style: TextStyle(color: _ink, fontSize: 13, fontWeight: FontWeight.w900)),
                    SizedBox(width: 8),
                    _BetaTag(),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  insights.totalAssets == 0
                      ? 'سؤال بپرس، وضعیت سایت را تحلیل کن یا برای تولید کارهای تکراری از دستیار کمک بگیر.'
                      : 'داده‌های این سایت آماده تحلیل است: ' + insights.totalAssets.toString() + ' تجهیز، ' + insights.openOrders.length.toString() + ' دستورکار باز و ' + insights.duePlans.length.toString() + ' برنامه نزدیک موعد.',
                  style: const TextStyle(color: Color(0xFF617780), fontSize: 10, height: 1.7),
                ),
              ],
            );
            final button = FilledButton.icon(
              onPressed: _openCopilot,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F7778), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13)),
              icon: const Icon(Icons.forum_rounded, size: 17),
              label: const Text('باز کردن دستیار', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
            );
            return narrow
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, const SizedBox(height: 14), Align(alignment: AlignmentDirectional.centerStart, child: button)])
                : Row(children: [Expanded(child: text), const SizedBox(width: 14), button]);
          },
        ),
      );

  Widget _workflowGuide() => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'مسیر استاندارد کار در DABERIA',
              style: TextStyle(color: _ink, fontSize: 14, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 5),
            const Text(
              'هر فعالیت نگهداری از شناسایی تجهیز شروع می‌شود و با ثبت نتیجه قابل پیگیری خاتمه می‌یابد.',
              style: TextStyle(color: _muted, fontSize: 9.5, height: 1.7),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 640;
                final steps = [
                  _workflowStep('۰۱', 'شناسنامه تجهیز', 'شناسه، موقعیت و مشخصات فنی', Icons.precision_manufacturing_outlined, () => _selectSection(_assetsSection)),
                  _workflowStep('۰۲', 'برنامه نگهداری', 'تناوب، فعالیت و موعد اجرا', Icons.event_repeat_outlined, () => _selectSection(_pmSection)),
                  _workflowStep('۰۳', 'دستورکار', 'ارجاع، اولویت و زمان‌بندی', Icons.assignment_outlined, () => _selectSection(_ordersSection)),
                  _workflowStep('۰۴', 'ثبت اجرا و گزارش', 'نتیجه، فرم و سابقه کار', Icons.fact_check_outlined, () => _selectSection(_reportsSection)),
                ];
                return compact
                    ? Column(
                        children: [
                          for (var index = 0; index < steps.length; index++) ...[
                            steps[index],
                            if (index < steps.length - 1)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 3),
                                child: Icon(Icons.south_rounded, color: Color(0xFF9BAEB5), size: 17),
                              ),
                          ],
                        ],
                      )
                    : Row(
                        children: [
                          for (var index = 0; index < steps.length; index++) ...[
                            Expanded(child: steps[index]),
                            if (index < steps.length - 1)
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 5),
                                child: Icon(Icons.chevron_left_rounded, color: Color(0xFF9BAEB5)),
                              ),
                          ],
                        ],
                      );
              },
            ),
          ],
        ),
      );

  Widget _workflowStep(String number, String title, String detail, IconData icon, VoidCallback action) =>
      Material(
        color: const Color(0xFFF7F9FA),
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: action,
          borderRadius: BorderRadius.circular(13),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4F1EF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: const Color(0xFF176F70)),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(number + '  ' + title, style: const TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(detail, style: const TextStyle(color: _muted, fontSize: 8.5, height: 1.5)),
                    ],
                  ),
                ),
                const Icon(Icons.open_in_new_rounded, size: 14, color: Color(0xFF82969D)),
              ],
            ),
          ),
        ),
      );

  Widget _engineeringNote() => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: const Color(0xFFEAF0F2), borderRadius: BorderRadius.circular(13)),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.science_outlined, color: Color(0xFF52747E), size: 17),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                'مبنای اولویت بازبینی: بحرانیّت ثبت‌شده تجهیز، دستورکارهای باز یا اضطراری و PMهای عقب‌افتاده است. این فهرست جایگزین بازرسی، اندازه‌گیری یا تشخیص مسئول فنی نیست؛ قرائت سنسوری یا نتیجه فنیِ ثبت‌نشده در آن ساخته نمی‌شود.',
                style: TextStyle(color: Color(0xFF607780), fontSize: 9, height: 1.7),
              ),
            ),
          ],
        ),
      );

  Widget _emptyMessage(String value, IconData icon) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFFA8B7BD), size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(value, style: const TextStyle(color: _muted, fontSize: 10, height: 1.7))),
          ],
        ),
      );

  Widget _connectionRequired() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 520),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE7F3F1),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(
                      Icons.verified_user_rounded,
                      color: Color(0xFF167A78),
                      size: 28,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'ورود امن به محیط کاری',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'با حساب سازمانی وارد شوید. احراز هویت در مرورگر امن سیستم انجام می‌شود و رمز عبور شما داخل دابریا دریافت یا ذخیره نمی‌شود.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 11, height: 1.8),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _apiUrlController,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'نشانی API کارخانه',
                    hintText: 'https://cmms.example.com',
                    helperText: 'نشانی سرویس عملیاتی که تجهیزات و دستورکارها در آن قرار دارند.',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _issuerController,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'نشانی صادرکننده هویت (OIDC)',
                    hintText: 'https://identity.example.com',
                    helperText: 'آدرس صادرکننده‌ای که مدیر سامانه برای سازمان پیکربندی کرده است.',
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _authBusy ? null : _connectWithOidc,
                  icon: _authBusy
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.open_in_browser_rounded),
                  label: Text(_authBusy ? 'در حال برقراری نشست…' : 'ورود سازمانی با مرورگر امن'),
                ),
                const SizedBox(height: 9),
                OutlinedButton.icon(
                  onPressed: _authBusy ? null : _restoreAndLoad,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('بازیابی نشست ذخیره‌شده'),
                ),
                if (DemoApiSession.localDemoAllowed) ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _authBusy
                        ? null
                        : () => Navigator.of(context).push<void>(
                              MaterialPageRoute<void>(
                                builder: (_) => const PreventiveMaintenancePage(),
                              ),
                            ),
                    icon: const Icon(Icons.science_outlined),
                    label: const Text('ورود به محیط آزمایشی محلی'),
                  ),
                ],
                const SizedBox(height: 10),
                const Text(
                  'برای نصب سازمانی، مدیر IT باید صادرکننده OIDC و کلاینت‌های Android و Windows را ثبت کرده باشد. ارتباط غیرمحلی فقط با HTTPS مجاز است.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 9, height: 1.7),
                ),
              ],
            ),
          ),
        ),
      );

  Color _riskColor(String level) {
    switch (level) {
      case 'بحرانی':
        return const Color(0xFFB64F49);
      case 'بالا':
        return const Color(0xFFC17A3A);
      case 'متوسط':
        return const Color(0xFF6485A9);
      default:
        return const Color(0xFF378C79);
    }
  }

  bool _isBeforeToday(DateTime date) {
    final today = DateTime.now();
    return DateTime(date.year, date.month, date.day).isBefore(DateTime(today.year, today.month, today.day));
  }

  String _clock(DateTime date) => date.hour.toString().padLeft(2, '0') + ':' + date.minute.toString().padLeft(2, '0');

  String _month(int value) => 'ماه ' + value.toString().padLeft(2, '0');

  @override
  void dispose() {
    _apiUrlController.dispose();
    _issuerController.dispose();
    super.dispose();
  }
}

class _Metric {
  const _Metric(this.title, this.value, this.caption, this.icon, this.accent, this.onTap);
  final String title;
  final String value;
  final String caption;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
}

class _ActionItem {
  const _ActionItem(this.title, this.description, this.action, this.icon, this.color, this.onTap);
  final String title;
  final String description;
  final String action;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class _ScheduleItem {
  const _ScheduleItem({required this.date, required this.title, required this.subtitle, required this.isLate});
  final DateTime date;
  final String title;
  final String subtitle;
  final bool isLate;
}

class _BetaTag extends StatelessWidget {
  const _BetaTag();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFFDCEEEA), borderRadius: BorderRadius.circular(20)),
        child: const Text('AI OPTIONAL', style: TextStyle(color: Color(0xFF18776D), fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .5)),
      );
}
