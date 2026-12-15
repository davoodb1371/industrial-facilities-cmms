import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'asset_registry_page.dart';
import 'asset_workbench_page.dart';
import 'forms_documents_page.dart';
import 'maintenance_copilot_page.dart';
import 'maintenance_intelligence.dart';
import 'preventive_maintenance_page.dart';
import 'reference_plant_page.dart';
import 'reports_page.dart';
import 'work_orders_page.dart';

class OperationsOverviewPage extends StatefulWidget {
  const OperationsOverviewPage({super.key});

  @override
  State<OperationsOverviewPage> createState() => _OperationsOverviewPageState();
}

class _OperationsOverviewPageState extends State<OperationsOverviewPage> {
  static const _ink = Color(0xFF17333E);
  static const _muted = Color(0xFF71848C);
  static const _line = Color(0xFFE5EAED);
  static const _canvas = Color(0xFFF3F6F7);
  static const _teal = Color(0xFF087F7A);
  static const _navy = Color(0xFF102E3A);

  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _duePlans = [];
  bool _loading = false;
  bool _connected = false;
  bool _hasSession = false;
  String? _loadError;
  DateTime? _lastUpdated;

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
    if (!mounted) return;
    if (!restored || DemoApiSession.bearerToken.isEmpty) {
      setState(() {
        _hasSession = false;
        _connected = false;
      });
      return;
    }
    setState(() {
      _hasSession = true;
      _loadError = null;
    });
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
      _loadError = null;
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
      setState(() {
        _connected = false;
        _loadError = error.toString();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => page),
    );
    if (mounted) await _loadDashboard();
  }

  Future<void> _openCopilot() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MaintenanceCopilotPage(
          assets: _assets,
          orders: _orders,
          duePlans: _duePlans,
          onDataChanged: _loadDashboard,
        ),
      ),
    );
    if (mounted) await _loadDashboard();
  }

  Future<void> _generateDueOrders() async {
    final eligible = _insights.autoGenerationEligibleCount;
    if (!_connected || eligible == 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تولید دستورکارهای PM'),
          content: Text(
            'سامانه فقط برنامه‌های فعالِ دارای گزینه تولید خودکار و موعد رسیده را بررسی می‌کند. دستورکارهای قبلی تکرار نمی‌شوند. تعداد برنامه‌های واجد شرایط فعلی: ' +
                eligible.toString() +
                '.\n\nاین عملیات در پایگاه داده ثبت می‌شود. ادامه می‌دهی؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('بازگشت'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('تأیید و اجرا'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      final response = await DemoApiSession.client.generateDue();
      final count = (response['generatedCount'] as num?)?.toInt() ?? 0;
      await _loadDashboard();
      if (!mounted) return;
      _notify(count == 0
          ? 'عملیات بررسی شد؛ دستورکار جدیدی ایجاد نشد. شاید برنامه واجد شرایطی نمانده یا قبلاً تولید شده است.'
          : count.toString() + ' دستورکار جدید با موفقیت ایجاد شد.');
    } catch (error) {
      _notify('تولید دستورکار انجام نشد: ' + error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: _canvas,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final desktop = constraints.maxWidth >= 1180;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (desktop) _sidebar(),
                    Expanded(
                      child: Column(
                        children: [
                          _topBar(desktop: desktop),
                          Expanded(
                            child: _hasSession
                                ? RefreshIndicator(
                                    onRefresh: _loadDashboard,
                                    color: _teal,
                                    child: _dashboard(constraints.maxWidth),
                                  )
                                : _connectionRequired(),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: MediaQuery.of(context).size.width < 1180
              ? _bottomNavigation()
              : null,
        ),
      );

  Widget _topBar({required bool desktop}) => Container(
        height: 72,
        padding: EdgeInsets.symmetric(horizontal: desktop ? 30 : 17),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: _line)),
        ),
        child: Row(
          children: [
            if (!desktop) ...[
              Container(
                height: 40,
                width: 40,
                decoration: BoxDecoration(
                  color: _navy,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.factory_rounded, color: Colors.white, size: 21),
              ),
              const SizedBox(width: 11),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    desktop ? 'مرکز کنترل عملیات نگهداری' : 'مرکز کنترل نگهداری',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _lastUpdated == null
                        ? 'تصویر یکپارچه دارایی، ریسک و فعالیت‌های تعمیراتی'
                        : 'آخرین همگام‌سازی: ' + _clock(_lastUpdated!),
                    style: const TextStyle(color: _muted, fontSize: 10),
                  ),
                ],
              ),
            ),
            _connectionPill(),
            const SizedBox(width: 9),
            IconButton.filledTonal(
              onPressed: _loading ? null : _restoreAndLoad,
              tooltip: 'همگام‌سازی داده‌ها',
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFE8F2F1),
                foregroundColor: _teal,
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
                ? 'داده ذخیره‌شده'
                : 'نیازمند بررسی اتصال';
    final color = _connected
        ? const Color(0xFF18836D)
        : const Color(0xFFB8793E);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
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
  }

  Widget _sidebar() => Container(
        width: 252,
        decoration: const BoxDecoration(
          color: _navy,
          border: Border(left: BorderSide(color: Color(0xFF294652))),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(21, 25, 21, 30),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF23A89A), Color(0xFF08716F)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(Icons.factory_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'IFCMMS',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                          letterSpacing: 1.1,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'ENGINEERING OPERATIONS',
                        style: TextStyle(
                          color: Color(0xFF9AB2BA),
                          fontSize: 8,
                          letterSpacing: .6,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(21, 0, 21, 11),
              child: Text(
                'مدیریت عملیات',
                style: TextStyle(
                  color: Color(0xFF7F9AA3),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            _sideItem(Icons.space_dashboard_rounded, 'نمای کلی', selected: true, onTap: () {}),
            _sideItem(Icons.precision_manufacturing_rounded, 'بانک تجهیزات', onTap: () => _open(const AssetRegistryPage())),
            _sideItem(Icons.assignment_rounded, 'درخواست و دستورکار', onTap: () => _open(const WorkOrdersPage())),
            _sideItem(Icons.event_repeat_rounded, 'PM و بازرسی', onTap: () => _open(const PreventiveMaintenancePage())),
            _sideItem(Icons.analytics_rounded, 'تحلیل و گزارش‌ها', onTap: () => _open(const ReportsPage())),
            _sideItem(Icons.folder_copy_rounded, 'فرم‌ها و مدارک', onTap: () => _open(const FormsDocumentsPage())),
            const Padding(
              padding: EdgeInsets.fromLTRB(21, 24, 21, 11),
              child: Text(
                'تصمیم‌یار هوشمند',
                style: TextStyle(
                  color: Color(0xFF7F9AA3),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            _sideItem(
              Icons.auto_awesome_rounded,
              'دستیار مهندسی',
              accent: true,
              onTap: _openCopilot,
            ),
            const Spacer(),
            Container(
              margin: const EdgeInsets.all(15),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1A3D49),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF31535D)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.verified_user_outlined, color: Color(0xFF83D7C6), size: 17),
                      SizedBox(width: 8),
                      Text(
                        'کنترل انسانی محفوظ است',
                        style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    'سامانه تحلیل و پیشنهاد می‌دهد؛ عملیات اثرگذار فقط با مجوز و تأیید مسئول اجرا می‌شود.',
                    style: TextStyle(color: Color(0xFFADC0C5), fontSize: 9, height: 1.8),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _sideItem(
    IconData icon,
    String label, {
    required VoidCallback onTap,
    bool selected = false,
    bool accent = false,
  }) {
    final color = selected
        ? Colors.white
        : accent
            ? const Color(0xFF7AD8C8)
            : const Color(0xFFB8C8CD);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Material(
        color: selected ? const Color(0xFF176D70) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
            child: Row(
              children: [
                Icon(icon, size: 19, color: color),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: selected || accent ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (selected)
                  const Icon(Icons.chevron_left_rounded, color: Colors.white70, size: 17),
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
        indicatorColor: const Color(0xFFE1F1EE),
        selectedIndex: 0,
        onDestinationSelected: (index) {
          switch (index) {
            case 1:
              _open(const AssetRegistryPage());
              break;
            case 2:
              _open(const WorkOrdersPage());
              break;
            case 3:
              _openCopilot();
              break;
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded),
            label: 'نمای کلی',
          ),
          NavigationDestination(
            icon: Icon(Icons.precision_manufacturing_outlined),
            selectedIcon: Icon(Icons.precision_manufacturing_rounded),
            label: 'تجهیزات',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment_rounded),
            label: 'دستورکار',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'دستیار',
          ),
        ],
      );

  Widget _dashboard(double screenWidth) {
    final insights = _insights;
    final horizontal = screenWidth >= 1450
        ? 38.0
        : screenWidth >= 900
            ? 26.0
            : screenWidth >= 600
                ? 21.0
                : 15.0;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1500),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _hero(insights),
              if (!_connected && DemoApiSession.offlineReadOnlyMode) ...[
                const SizedBox(height: 13),
                _offlineNotice(),
              ],
              if (_loadError != null) ...[
                const SizedBox(height: 13),
                _errorNotice(_loadError!),
              ],
              const SizedBox(height: 22),
              _sectionHeading(
                'وضعیت واقعی سایت',
                'شاخص‌ها از اطلاعات دریافت‌شده از پایگاه داده محاسبه شده‌اند.',
                trailing: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
              ),
              const SizedBox(height: 12),
              _metricGrid(insights, screenWidth),
              const SizedBox(height: 23),
              _sectionHeading(
                'اولویت‌های مهندسی',
                'مواردی که با توجه به داده‌های فعلی نیاز به بررسی یا اقدام دارند.',
              ),
              const SizedBox(height: 12),
              _adaptiveRow(
                screenWidth,
                _priorityPanel(insights),
                _riskPanel(insights),
                firstFlex: 6,
                secondFlex: 5,
              ),
              const SizedBox(height: 16),
              _adaptiveRow(
                screenWidth,
                _schedulePanel(insights),
                _dataQualityPanel(insights),
                firstFlex: 6,
                secondFlex: 5,
              ),
              const SizedBox(height: 20),
              _assistantPanel(insights),
              const SizedBox(height: 22),
              _modulePanel(),
              const SizedBox(height: 19),
              _engineeringBoundaryNote(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(MaintenanceInsightSnapshot insights) => Container(
        padding: const EdgeInsets.all(25),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF102E3A), Color(0xFF0D5961), Color(0xFF0B8079)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(25),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1D102E3A),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 720;
            final intro = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: Colors.white.withValues(alpha: .16)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.radar_rounded, size: 15, color: Color(0xFF8DE5D2)),
                      SizedBox(width: 7),
                      Text(
                        'دید مهندسی از وضعیت دارایی‌ها',
                        style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 17),
                const Text(
                  'اول مسئله را ببین؛\nبعد تصمیم درست بگیر.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    height: 1.35,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  insights.totalAssets == 0
                      ? 'هنوز داده تجهیزی در این نشست دریافت نشده است. پس از ورود و ثبت دارایی‌ها، اولویت‌ها و ریسک‌های قابل مشاهده در همین صفحه نمایش داده می‌شوند.'
                      : 'در حال حاضر ' +
                          insights.totalAssets.toString() +
                          ' تجهیز فعال، ' +
                          insights.totalOpenOrders.toString() +
                          ' دستورکار باز و ' +
                          insights.duePlanCount.toString() +
                          ' برنامه در محدوده سررسید در تحلیل قرار دارند.',
                  style: const TextStyle(
                    color: Color(0xFFD9E9E8),
                    fontSize: 12,
                    height: 1.9,
                  ),
                ),
                const SizedBox(height: 17),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    FilledButton.icon(
                      onPressed: _openCopilot,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                      label: const Text('تحلیل با دستیار'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF145D61),
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _open(const WorkOrdersPage()),
                      icon: const Icon(Icons.assignment_outlined, size: 17),
                      label: const Text('رفتن به صف کارها'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: .4)),
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                      ),
                    ),
                  ],
                ),
              ],
            );

            final signal = Container(
              width: narrow ? double.infinity : 270,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: Colors.white.withValues(alpha: .16)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.insights_rounded, color: Color(0xFF9CE2D3), size: 19),
                      SizedBox(width: 8),
                      Text(
                        'سیگنال عملیاتی',
                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Expanded(
                        child: _heroSignal(
                          insights.highRiskCount.toString(),
                          'ریسک بالا / بحرانی',
                        ),
                      ),
                      Container(width: 1, height: 45, color: Colors.white24),
                      Expanded(
                        child: _heroSignal(
                          insights.overduePlans.length.toString(),
                          'PM عقب‌افتاده',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Divider(color: Colors.white.withValues(alpha: .18), height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        _connected ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                        color: _connected ? const Color(0xFF9CE2D3) : const Color(0xFFFFD18B),
                        size: 17,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _connected
                              ? 'اطلاعات از سرویس آنلاین دریافت شده است.'
                              : DemoApiSession.offlineReadOnlyMode
                                  ? 'نمایش بر اساس آخرین داده ذخیره‌شده؛ ثبت عملیات غیرفعال است.'
                                  : 'وضعیت اتصال نیازمند بررسی است.',
                          style: const TextStyle(color: Color(0xFFD6E6E5), fontSize: 9.5, height: 1.6),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );

            return narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [intro, const SizedBox(height: 20), signal],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: intro),
                      const SizedBox(width: 24),
                      signal,
                    ],
                  );
          },
        ),
      );

  Widget _heroSignal(String value, String label) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 29, fontWeight: FontWeight.w900, height: 1.1),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Color(0xFFD5E7E5), fontSize: 9, height: 1.5),
          ),
        ],
      );

  Widget _metricGrid(MaintenanceInsightSnapshot insights, double width) {
    final metrics = <_MetricData>[
      _MetricData(
        'تجهیزات فعال',
        insights.totalAssets.toString(),
        'دارایی‌های ثبت‌شده',
        Icons.precision_manufacturing_rounded,
        const Color(0xFF13877E),
        () => _open(const AssetRegistryPage()),
      ),
      _MetricData(
        'ریسک بالا یا بحرانی',
        insights.highRiskCount.toString(),
        'نیازمند بازبینی مهندسی',
        Icons.health_and_safety_outlined,
        const Color(0xFFBE674D),
        () => _open(const AssetRegistryPage()),
      ),
      _MetricData(
        'دستورکار باز',
        insights.totalOpenOrders.toString(),
        insights.unassignedOrders.length.toString() + ' مورد بدون مسئول',
        Icons.assignment_late_rounded,
        const Color(0xFF507DAF),
        () => _open(const WorkOrdersPage()),
      ),
      _MetricData(
        'PM در محدوده موعد',
        insights.duePlanCount.toString(),
        insights.overduePlans.length.toString() + ' مورد عقب‌افتاده',
        Icons.event_repeat_rounded,
        const Color(0xFF8A70B2),
        () => _open(const PreventiveMaintenancePage()),
      ),
    ];

    final columns = width >= 1180 ? 4 : 2;
    final ratio = width < 500 ? 1.48 : width < 800 ? 1.9 : 2.25;
    return GridView.count(
      crossAxisCount: columns,
      crossAxisSpacing: 13,
      mainAxisSpacing: 13,
      childAspectRatio: ratio,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: metrics.map(_metricCard).toList(growable: false),
    );
  }

  Widget _metricCard(_MetricData metric) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: metric.onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _line),
              boxShadow: const [
                BoxShadow(color: Color(0x060B2632), blurRadius: 15, offset: Offset(0, 5)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: metric.color.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(metric.icon, color: metric.color, size: 20),
                    ),
                    const Spacer(),
                    const Icon(Icons.north_west_rounded, color: Color(0xFFA8B5BA), size: 14),
                  ],
                ),
                Text(
                  metric.value,
                  style: const TextStyle(color: _ink, fontSize: 29, fontWeight: FontWeight.w900, height: 1),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(metric.title, style: const TextStyle(color: _ink, fontSize: 11, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(metric.caption, style: const TextStyle(color: _muted, fontSize: 9.5)),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  Widget _adaptiveRow(
    double width,
    Widget first,
    Widget second, {
    int firstFlex = 1,
    int secondFlex = 1,
  }) {
    if (width < 940) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: 15), second],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: firstFlex, child: first),
        const SizedBox(width: 15),
        Expanded(flex: secondFlex, child: second),
      ],
    );
  }

  Widget _panel({
    required String title,
    required String subtitle,
    required Widget child,
    Widget? trailing,
  }) =>
      Container(
        padding: const EdgeInsets.all(19),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: _line),
          boxShadow: const [
            BoxShadow(color: Color(0x060B2632), blurRadius: 16, offset: Offset(0, 5)),
          ],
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
                      const SizedBox(height: 5),
                      Text(subtitle, style: const TextStyle(color: _muted, fontSize: 9.5, height: 1.6)),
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

  Widget _sectionHeading(String title, String subtitle, {Widget? trailing}) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(color: _muted, fontSize: 10, height: 1.6)),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      );

  Widget _priorityPanel(MaintenanceInsightSnapshot insights) {
    final actions = <_Recommendation>[];

    if (insights.criticalOpenOrders.isNotEmpty) {
      actions.add(_Recommendation(
        title: 'دستورکارهای بحرانی و اضطراری',
        evidence: insights.criticalOpenOrders.length.toString() + ' مورد باز با اولویت بحرانی یا نوع اضطراری ثبت شده است.',
        action: 'بازبینی صف',
        color: const Color(0xFFB64F49),
        icon: Icons.priority_high_rounded,
        onTap: () => _open(const WorkOrdersPage()),
      ));
    }

    if (insights.overduePlans.isNotEmpty) {
      actions.add(_Recommendation(
        title: 'برنامه‌های PM عقب‌افتاده',
        evidence: insights.overduePlans.length.toString() + ' برنامه از تاریخ موعد عبور کرده‌اند؛ اثر آن‌ها روی ریسک تجهیز نیز لحاظ شده است.',
        action: 'مرور برنامه',
        color: const Color(0xFF9B6AAE),
        icon: Icons.event_busy_rounded,
        onTap: () => _open(const PreventiveMaintenancePage()),
      ));
    }

    if (insights.unassignedOrders.isNotEmpty) {
      actions.add(_Recommendation(
        title: 'دستورکارهای بدون مسئول',
        evidence: insights.unassignedOrders.length.toString() + ' دستورکار باز هنوز مسئول اجرایی ثبت‌شده ندارند.',
        action: 'تخصیص کار',
        color: const Color(0xFF4F7DAF),
        icon: Icons.person_search_rounded,
        onTap: () => _open(const WorkOrdersPage()),
      ));
    }

    if (insights.highRiskCount > 0) {
      actions.add(_Recommendation(
        title: 'تجهیزات با ریسک بالا',
        evidence: insights.highRiskCount.toString() + ' تجهیز در غربالگری فعلی امتیاز بالا یا بحرانی گرفته‌اند.',
        action: 'مشاهده دلایل',
        color: const Color(0xFFBE7946),
        icon: Icons.health_and_safety_outlined,
        onTap: () => _open(const AssetRegistryPage()),
      ));
    }

    if (insights.incompleteAssets.isNotEmpty) {
      actions.add(_Recommendation(
        title: 'نقص در شناسنامه تجهیزات',
        evidence: insights.incompleteAssets.length.toString() + ' شناسنامه دست‌کم یک مشخصه مهم هویتیِ ناقص دارد.',
        action: 'تکمیل اطلاعات',
        color: const Color(0xFF6D82A8),
        icon: Icons.assignment_late_outlined,
        onTap: () => _open(const AssetRegistryPage()),
      ));
    }

    if (actions.isEmpty) {
      actions.add(_Recommendation(
        title: 'هشدار برجسته‌ای از داده‌های فعلی استخراج نشد',
        evidence: 'این نتیجه به معنی سلامت قطعی کارخانه نیست؛ ثبت داده‌های بازرسی، خرابی و ساعات کارکرد برای تحلیل عمیق‌تر لازم است.',
        action: 'بازبینی PM',
        color: _teal,
        icon: Icons.fact_check_outlined,
        onTap: () => _open(const PreventiveMaintenancePage()),
      ));
    }

    return _panel(
      title: 'صف اقدام‌های پیشنهادی',
      subtitle: 'هر پیشنهاد به یک نشانه واقعی در داده‌های سایت متصل است.',
      trailing: _tag(actions.length.toString() + ' اولویت', const Color(0xFF287C73)),
      child: Column(
        children: [
          ...actions.take(5).map(_recommendationTile),
          if (_connected && insights.autoGenerationEligibleCount > 0) ...[
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF5F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFD3E8E2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_mode_rounded, color: _teal, size: 22),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('تولید گروهی دستورکارهای PM', style: TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(
                          insights.autoGenerationEligibleCount.toString() + ' برنامه دارای مجوز تولید خودکار هستند.',
                          style: const TextStyle(color: _muted, fontSize: 9, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _loading ? null : _generateDueOrders,
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    ),
                    child: const Text('اجرا با تأیید', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _recommendationTile(_Recommendation item) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: const Color(0xFFFAFBFC),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: item.onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _line),
              ),
              child: Row(
                children: [
                  Container(
                    width: 39,
                    height: 39,
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(item.icon, color: item.color, size: 20),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title, style: const TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(item.evidence, style: const TextStyle(color: _muted, fontSize: 9.2, height: 1.65)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: item.onTap,
                    style: TextButton.styleFrom(
                      foregroundColor: item.color,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(item.action, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _riskPanel(MaintenanceInsightSnapshot insights) => _panel(
        title: 'رتبه‌بندی ریسک دارایی‌ها',
        subtitle: 'امتیاز غربالگری همراه با علت‌های قابل مشاهده؛ انتخاب هر ردیف جزئیات را نشان می‌دهد.',
        trailing: TextButton(
          onPressed: () => _open(const AssetRegistryPage()),
          child: const Text('همه دارایی‌ها', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
        ),
        child: insights.risks.isEmpty
            ? _emptyMessage('برای ارزیابی، ابتدا باید تجهیز در بانک دارایی ثبت شود.', Icons.precision_manufacturing_outlined)
            : Column(
                children: insights.risks.take(6).map(_riskTile).toList(growable: false),
              ),
      );

  Widget _riskTile(AssetRiskAssessment risk) {
    final color = _riskColor(risk.level);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: const Color(0xFFFAFBFC),
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: () => _showRiskDetails(risk),
          borderRadius: BorderRadius.circular(13),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Row(
              children: [
                SizedBox(
                  width: 45,
                  height: 45,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: risk.score / 100,
                        strokeWidth: 4,
                        backgroundColor: const Color(0xFFE8EDF0),
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                      Text(risk.score.toString(), style: const TextStyle(color: _ink, fontSize: 11, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(risk.assetName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(
                        risk.assetCode +
                            '  •  ' +
                            risk.openOrderCount.toString() +
                            ' دستورکار باز  •  ' +
                            risk.overduePlanCount.toString() +
                            ' PM عقب‌افتاده',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 8.5, height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _tag(risk.level, color),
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
    final factors = risk.factors.isEmpty
        ? ['عامل افزاینده ریسک در داده‌های فعلی ثبت نشده است.']
        : risk.factors;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.fromLTRB(21, 21, 21, 28),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        risk.assetName,
                        style: const TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w900),
                      ),
                    ),
                    _tag('ریسک ' + risk.level + ' • ' + risk.score.toString() + '/۱۰۰', _riskColor(risk.level)),
                  ],
                ),
                const SizedBox(height: 7),
                Text('کد تجهیز: ' + risk.assetCode, style: const TextStyle(color: _muted, fontSize: 10)),
                const SizedBox(height: 19),
                const Text('مبنای محاسبه امتیاز', style: TextStyle(color: _ink, fontSize: 12, fontWeight: FontWeight.w900)),
                const SizedBox(height: 11),
                ...factors.map(
                  (factor) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.circle, color: Color(0xFFC28A45), size: 7),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(factor, style: const TextStyle(color: Color(0xFF506570), fontSize: 10, height: 1.7)),
                        ),
                      ],
                    ),
                  ),
                ),
                if (risk.missingIdentityFields > 0) ...[
                  const SizedBox(height: 7),
                  Text(
                    'کیفیت داده: ' +
                        risk.missingIdentityFields.toString() +
                        ' مشخصه هویتی از سازنده، مدل، شماره سریال یا تگ ناقص است.',
                    style: const TextStyle(color: Color(0xFF956C37), fontSize: 9.5, height: 1.7),
                  ),
                ],
                const SizedBox(height: 15),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _open(AssetWorkbenchPage(asset: risk.asset));
                  },
                  icon: const Icon(Icons.folder_open_rounded),
                  label: const Text('باز کردن پرونده تجهیز'),
                ),
                const SizedBox(height: 9),
                const Text(
                  'این امتیاز یک غربالگری اولویت‌بندی بر پایه داده‌های ثبت‌شده است؛ جایگزین FMEA، RBI، پایش وضعیت یا تشخیص قطعی خرابی نیست.',
                  style: TextStyle(color: _muted, fontSize: 9, height: 1.7),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _schedulePanel(MaintenanceInsightSnapshot insights) {
    final events = <_TimelineEntry>[];
    for (final plan in insights.duePlans) {
      final date = DateTime.tryParse((plan['nextDueOn'] ?? '').toString());
      if (date == null) continue;
      events.add(_TimelineEntry(
        date: date,
        title: (plan['title'] ?? plan['code'] ?? 'برنامه نگهداری').toString(),
        subtitle: 'برنامه PM / بازرسی',
        late: _isBeforeToday(date),
      ));
    }
    for (final order in insights.openOrders) {
      final date = DateTime.tryParse((order['dueAtUtc'] ?? '').toString());
      if (date == null) continue;
      events.add(_TimelineEntry(
        date: date,
        title: (order['title'] ?? order['workOrderNumber'] ?? 'دستورکار').toString(),
        subtitle: 'دستورکار ' + (order['workOrderNumber'] ?? '').toString(),
        late: _isBeforeToday(date),
      ));
    }
    events.sort((a, b) => a.date.compareTo(b.date));
    final visible = events.take(6).toList(growable: false);

    return _panel(
      title: 'تقویم نزدیک عملیات',
      subtitle: 'موعدهای ثبت‌شده در برنامه نگهداری و دستورکارها.',
      trailing: IconButton(
        onPressed: () => _open(const PreventiveMaintenancePage()),
        tooltip: 'باز کردن برنامه PM',
        icon: const Icon(Icons.calendar_month_rounded, color: Color(0xFF64818A), size: 20),
      ),
      child: visible.isEmpty
          ? _emptyMessage('موعد معتبری در داده‌های دریافت‌شده وجود ندارد.', Icons.event_available_outlined)
          : Column(
              children: visible.map(_timelineTile).toList(growable: false),
            ),
    );
  }

  Widget _timelineTile(_TimelineEntry event) {
    final color = event.late ? const Color(0xFFB64F49) : const Color(0xFF527F91);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 48,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Column(
              children: [
                Text(event.date.day.toString().padLeft(2, '0'), style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.w900, height: 1)),
                const SizedBox(height: 4),
                Text('ماه ' + event.date.month.toString(), style: TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(event.subtitle, style: const TextStyle(color: _muted, fontSize: 9)),
              ],
            ),
          ),
          if (event.late) _tag('عقب‌افتاده', color),
        ],
      ),
    );
  }

  Widget _dataQualityPanel(MaintenanceInsightSnapshot insights) => _panel(
        title: 'کیفیت و کامل‌بودن داده‌ها',
        subtitle: 'شناسنامه ناقص می‌تواند ردیابی، تعمیر و برنامه‌ریزی قطعه را مختل کند.',
        trailing: _tag(
          insights.incompleteAssets.length.toString() + ' ناقص',
          insights.incompleteAssets.isEmpty ? _teal : const Color(0xFFB47A3A),
        ),
        child: insights.incompleteAssets.isEmpty
            ? _emptyMessage(
                'برای فیلدهای کلیدیِ بررسی‌شده، نقصی در داده‌های دریافت‌شده پیدا نشد.',
                Icons.verified_outlined,
              )
            : Column(
                children: [
                  ...insights.incompleteAssets.take(5).map((item) {
                    final asset = item.asset;
                    final missing = <String>[
                      if (_isBlank(asset['manufacturer'])) 'سازنده',
                      if (_isBlank(asset['model'])) 'مدل',
                      if (_isBlank(asset['serialNumber'])) 'سریال',
                      if (_isBlank(asset['tagNumber'])) 'تگ',
                    ];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Color(0xFFB47A3A), size: 18),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.assetName, style: const TextStyle(color: _ink, fontSize: 10, fontWeight: FontWeight.w800)),
                                const SizedBox(height: 3),
                                Text('موارد ناقص: ' + missing.join('، '), style: const TextStyle(color: _muted, fontSize: 8.8)),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => _open(AssetWorkbenchPage(asset: asset)),
                            child: const Text('تکمیل', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    );
                  }),
                  if (insights.incompleteAssets.length > 5)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: () => _open(const AssetRegistryPage()),
                        child: const Text('مشاهده همه موارد ناقص', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
                      ),
                    ),
                ],
              ),
      );

  Widget _assistantPanel(MaintenanceInsightSnapshot insights) => Container(
        padding: const EdgeInsets.all(21),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFE9F4F2), Color(0xFFF5F8FA)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFD6E9E5)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 680;
            final description = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, color: _teal, size: 19),
                    SizedBox(width: 9),
                    Text('دستیار مهندسی و تصمیم‌یار', style: TextStyle(color: _ink, fontSize: 14, fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'بر اساس اطلاعات همین سایت می‌توانی اولویت تعمیرات را بپرسی، عوامل ریسک را بررسی کنی، PMهای عقب‌افتاده را مرور کنی و اقدام‌های تکراریِ مجاز را با تأیید اجرا کنی.',
                  style: const TextStyle(color: Color(0xFF607780), fontSize: 10, height: 1.8),
                ),
                const SizedBox(height: 11),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    _promptChip('اولویت امروز چیست؟'),
                    _promptChip('کدام تجهیز بیشترین ریسک را دارد؟'),
                    _promptChip('چه PMهایی عقب افتاده‌اند؟'),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'تحلیل محلی همیشه فعال است؛ پاسخ مدل زبانی فقط در صورت پیکربندی سرویس AI روی سرور استفاده می‌شود.',
                  style: TextStyle(color: Color(0xFF71848C), fontSize: 9, height: 1.6),
                ),
              ],
            );

            final action = FilledButton.icon(
              onPressed: _openCopilot,
              icon: const Icon(Icons.forum_rounded, size: 17),
              label: const Text('گفتگو با دستیار'),
              style: FilledButton.styleFrom(
                backgroundColor: _teal,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
            );

            return narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [description, const SizedBox(height: 15), Align(alignment: AlignmentDirectional.centerStart, child: action)],
                  )
                : Row(
                    children: [Expanded(child: description), const SizedBox(width: 20), action],
                  );
          },
        ),
      );

  Widget _promptChip(String prompt) => ActionChip(
        label: Text(prompt, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700)),
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFD6E7E3)),
        onPressed: _openCopilot,
      );

  Widget _modulePanel() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('فضاهای کاری', style: TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          const Text(
            'از یک صفحه به فعالیت اصلی برو؛ دارایی، دستورکار، PM و مدارک در یک گردش‌کار متصل‌اند.',
            style: TextStyle(color: _muted, fontSize: 10, height: 1.6),
          ),
          const SizedBox(height: 13),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1000 ? 3 : constraints.maxWidth >= 580 ? 2 : 1;
              return GridView.count(
                crossAxisCount: columns,
                crossAxisSpacing: 11,
                mainAxisSpacing: 11,
                childAspectRatio: columns == 1 ? 5.2 : 2.9,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _moduleCard('بانک تجهیزات', 'شناسنامه، طبقه‌بندی و پرونده دارایی', Icons.precision_manufacturing_rounded, const Color(0xFF16877F), () => _open(const AssetRegistryPage())),
                  _moduleCard('دستورکار و تعمیرات', 'درخواست، ارجاع، اجرا و خاتمه کار', Icons.assignment_rounded, const Color(0xFF4F7DAF), () => _open(const WorkOrdersPage())),
                  _moduleCard('نگهداری پیشگیرانه', 'برنامه‌ها، سررسیدها و تولید کار', Icons.event_repeat_rounded, const Color(0xFF8B70B2), () => _open(const PreventiveMaintenancePage())),
                  _moduleCard('فرم‌ها و مستندات', 'فرم‌های کنترل‌شده و سوابق', Icons.folder_copy_rounded, const Color(0xFF56866B), () => _open(const FormsDocumentsPage())),
                  _moduleCard('گزارش مدیریتی', 'شاخص‌ها و تحلیل عملکرد', Icons.insights_rounded, const Color(0xFFB57C42), () => _open(const ReportsPage())),
                  _moduleCard('کارخانه مرجع', 'راه‌اندازی ساختار و داده‌های اولیه', Icons.factory_rounded, const Color(0xFF507B95), () => _open(const ReferencePlantPage())),
                ],
              );
            },
          ),
        ],
      );

  Widget _moduleCard(
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) =>
      Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: _line),
            ),
            child: Row(
              children: [
                Container(
                  width: 41,
                  height: 41,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(color: _ink, fontSize: 10.5, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted, fontSize: 8.7, height: 1.5)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left_rounded, color: Color(0xFFA3B0B5), size: 18),
              ],
            ),
          ),
        ),
      );

  Widget _engineeringBoundaryNote() => Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF0F2),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.science_outlined, color: Color(0xFF52747E), size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'مرز اعتبار تحلیل: امتیاز ریسک فعلی از بحرانیّت ثبت‌شده، دستورکارهای باز و موعدهای PM ساخته می‌شود. این امتیاز برای اولویت‌بندی بررسی است، نه پیش‌بینی خرابی یا شاخص سلامت قطعی. برای MTBF، MTTR، دسترس‌پذیری و تحلیل پیش‌بینانه به تاریخچه خرابی، زمان کارکرد و داده‌های پایش وضعیت نیاز داریم.',
                style: TextStyle(color: Color(0xFF607780), fontSize: 9, height: 1.8),
              ),
            ),
          ],
        ),
      );

  Widget _connectionRequired() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(25),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 500),
            padding: const EdgeInsets.all(27),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: _line),
              boxShadow: const [
                BoxShadow(color: Color(0x090B2632), blurRadius: 20, offset: Offset(0, 6)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 65,
                  height: 65,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F3F1),
                    borderRadius: BorderRadius.circular(19),
                  ),
                  child: const Icon(Icons.hub_rounded, color: _teal, size: 30),
                ),
                const SizedBox(height: 18),
                const Text(
                  'به محیط کاری وصل شو',
                  style: TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 9),
                const Text(
                  'برای نمایش وضعیت واقعی کارخانه، نشست کاربری و ارتباط API لازم است. این داشبورد داده ساختگی نشان نمی‌دهد.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 11, height: 1.9),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _restoreAndLoad,
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('بررسی دوباره اتصال'),
                ),
                const SizedBox(height: 9),
                OutlinedButton.icon(
                  onPressed: () => _open(const PreventiveMaintenancePage()),
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('ورود دمو / تنظیم اتصال سرور'),
                ),
                const SizedBox(height: 10),
                const Text(
                  'فرم اتصال و ورود در فضای کاری PM قرار دارد. پس از ورود، به این صفحه برگرد.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 9, height: 1.7),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _offlineNotice() => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF5E8),
          border: Border.all(color: const Color(0xFFF0D7B5)),
          borderRadius: BorderRadius.circular(13),
        ),
        child: const Row(
          children: [
            Icon(Icons.cloud_off_rounded, color: Color(0xFF9B6B32), size: 19),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                'داده‌های ذخیره‌شده نمایش داده می‌شوند. تا زمان برقراری اتصال، عملیات ثبت و تغییر اطلاعات در دسترس نیست.',
                style: TextStyle(color: Color(0xFF805C31), fontSize: 9.5, height: 1.7),
              ),
            ),
          ],
        ),
      );

  Widget _errorNotice(String message) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF0EF),
          border: Border.all(color: const Color(0xFFF0D2CF)),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFB64F49), size: 19),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'دریافت اطلاعات کامل نشد: ' + message,
                style: const TextStyle(color: Color(0xFF8E4741), fontSize: 9.5, height: 1.7),
              ),
            ),
            IconButton(
              onPressed: _loadDashboard,
              tooltip: 'تلاش دوباره',
              icon: const Icon(Icons.refresh_rounded, color: Color(0xFF8E4741)),
            ),
          ],
        ),
      );

  Widget _tag(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          label,
          style: TextStyle(color: color, fontSize: 8.8, fontWeight: FontWeight.w900),
        ),
      );

  Widget _emptyMessage(String value, IconData icon) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFFA8B7BD), size: 23),
            const SizedBox(width: 11),
            Expanded(
              child: Text(value, style: const TextStyle(color: _muted, fontSize: 10, height: 1.7)),
            ),
          ],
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
    final now = DateTime.now();
    return DateTime(date.year, date.month, date.day).isBefore(
      DateTime(now.year, now.month, now.day),
    );
  }

  bool _isBlank(Object? value) => value == null || value.toString().trim().isEmpty;

  String _clock(DateTime date) =>
      date.hour.toString().padLeft(2, '0') +
      ':' +
      date.minute.toString().padLeft(2, '0');

  @override
  void dispose() {
    super.dispose();
  }
}

class _MetricData {
  const _MetricData(
    this.title,
    this.value,
    this.caption,
    this.icon,
    this.color,
    this.onTap,
  );

  final String title;
  final String value;
  final String caption;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class _Recommendation {
  const _Recommendation({
    required this.title,
    required this.evidence,
    required this.action,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String evidence;
  final String action;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;
}

class _TimelineEntry {
  const _TimelineEntry({
    required this.date,
    required this.title,
    required this.subtitle,
    required this.late,
  });

  final DateTime date;
  final String title;
  final String subtitle;
  final bool late;
}
