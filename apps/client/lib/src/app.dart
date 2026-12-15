import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'asset_registry_page.dart';
import 'dashboard_visuals.dart';
import 'forms_documents_page.dart';
import 'maintenance_assistant_page.dart';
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
  bool _loading = false;
  bool _connected = false;
  DateTime? _lastUpdated;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreDashboard());
  }

  Future<void> _restoreDashboard() async {
    await DemoApiSession.restoreSession();
    if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
    await _loadDashboard();
  }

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
          backgroundColor: const Color(0xFFF2F5F7),
          drawer: Drawer(
            backgroundColor: const Color(0xFF102F3B),
            child: _navigationPanel(context, inDrawer: true),
          ),
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF183746),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            titleSpacing: 18,
            title: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0B5961), Color(0xFF16877F)],
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.factory_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 10),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'IFCMMS',
                      style: TextStyle(
                        color: Color(0xFF163A47),
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        letterSpacing: 1.0,
                      ),
                    ),
                    Text(
                      'مرکز فرمان نگهداری و قابلیت اطمینان',
                      style: TextStyle(
                        color: Color(0xFF84969E),
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'همیار هوشمند نگهداری',
                onPressed: () => _open(context, const MaintenanceAssistantPage()),
                icon: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xFF0C817A),
                ),
              ),
              IconButton(
                tooltip: 'به‌روزرسانی داده‌ها',
                onPressed: _loading ? null : _loadDashboard,
                icon: const Icon(Icons.refresh_rounded),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isDesktop = constraints.maxWidth >= 1180;
                final isTablet = constraints.maxWidth >= 700;
                final horizontal = isDesktop ? 30.0 : (isTablet ? 24.0 : 15.0);
                final dashboard = SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(horizontal, 22, horizontal, 36),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1420),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _heroCard(isWide: isDesktop, isTablet: isTablet),
                          if (_connected && _assets.isEmpty) ...[
                            const SizedBox(height: 18),
                            _emptyPlantSetupCard(context),
                          ],
                          const SizedBox(height: 28),
                          DashboardSectionTitle(
                            title: 'نمای مدیریتی عملیات',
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
                            crossAxisCount: isDesktop ? 4 : 2,
                            crossAxisSpacing: 13,
                            mainAxisSpacing: 13,
                            childAspectRatio: isDesktop ? 1.65 : (isTablet ? 1.55 : 1.12),
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              DashboardMetricCard(
                                title: 'دارایی‌های ثبت‌شده',
                                value: _assets.length.toString(),
                                icon: Icons.precision_manufacturing_rounded,
                                accent: const Color(0xFF167E82),
                                caption: 'پرونده‌های تجهیز',
                                onTap: () => _open(context, const AssetRegistryPage()),
                              ),
                              DashboardMetricCard(
                                title: 'دستورکارهای باز',
                                value: _openOrders.toString(),
                                icon: Icons.assignment_late_rounded,
                                accent: const Color(0xFFD18B32),
                                caption: 'در انتظار اقدام یا تکمیل',
                                onTap: () => _open(context, const WorkOrdersPage()),
                              ),
                              DashboardMetricCard(
                                title: 'PM در پنجره موعد',
                                value: _duePlans.length.toString(),
                                icon: Icons.event_available_rounded,
                                accent: const Color(0xFF4779B9),
                                caption: 'نیازمند کنترل برنامه',
                                onTap: () => _open(context, const PreventiveMaintenancePage()),
                              ),
                              DashboardMetricCard(
                                title: 'بحرانی / اضطراری',
                                value: _criticalOpenOrders.toString(),
                                icon: Icons.warning_amber_rounded,
                                accent: const Color(0xFFB95C52),
                                caption: 'اولویت رسیدگی فوری',
                                onTap: () => _open(context, const WorkOrdersPage()),
                              ),
                            ],
                          ),
                          const SizedBox(height: 26),
                          _engineeringBriefing(context, isWide: isDesktop),
                          const SizedBox(height: 27),
                          const DashboardSectionTitle(
                            title: 'تحلیل وضعیت عملیات',
                            subtitle: 'توزیع واقعی دستورکارهای دریافت‌شده از سرویس',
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
                          const SizedBox(height: 28),
                          const DashboardSectionTitle(
                            title: 'محیط‌های کاری',
                            subtitle: 'دسترسی مستقیم به جریان‌های اصلی سامانه',
                          ),
                          GridView.count(
                            crossAxisCount: isDesktop ? 4 : (isTablet ? 2 : 2),
                            crossAxisSpacing: 13,
                            mainAxisSpacing: 13,
                            childAspectRatio: isDesktop ? 1.9 : (isTablet ? 1.65 : 1.17),
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              _ModuleCard(
                                icon: Icons.precision_manufacturing_rounded,
                                title: 'بانک دارایی و تجهیزات',
                                subtitle: 'شناسنامه، طبقه‌بندی و مکان عملکردی',
                                accent: const Color(0xFF197C83),
                                onTap: () => _open(context, const AssetRegistryPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.factory_rounded,
                                title: 'کارخانه مرجع',
                                subtitle: 'کتابخانه خانواده‌ها، PM و فرم‌های نمونه',
                                accent: const Color(0xFF0D7778),
                                onTap: () => _openReferencePlant(context),
                              ),
                              _ModuleCard(
                                icon: Icons.calendar_month_rounded,
                                title: 'برنامه‌ریزی نگهداری',
                                subtitle: 'برنامه‌ها، سررسید و تولید دستورکار',
                                accent: const Color(0xFF4779B9),
                                onTap: () => _open(context, const PreventiveMaintenancePage()),
                              ),
                              _ModuleCard(
                                icon: Icons.assignment_rounded,
                                title: 'درخواست و دستورکار',
                                subtitle: 'اولویت، تخصیص، اجرا و خاتمه',
                                accent: const Color(0xFFD18B32),
                                onTap: () => _open(context, const WorkOrdersPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.handyman_rounded,
                                title: 'تعمیرات اساسی و اورهال',
                                subtitle: 'کارهای ویژه و توقف برنامه‌ریزی‌شده',
                                accent: const Color(0xFFB95C52),
                                onTap: () => _open(context, const WorkOrdersPage(typeFilter: 'overhaul')),
                              ),
                              _ModuleCard(
                                icon: Icons.analytics_rounded,
                                title: 'گزارش و قابلیت اطمینان',
                                subtitle: 'KPI، عملکرد و تحلیل تعمیرات',
                                accent: const Color(0xFF7864A8),
                                onTap: () => _open(context, const ReportsPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.fact_check_rounded,
                                title: 'فرم‌ها و مدارک فنی',
                                subtitle: 'فرم‌های کنترل‌شده و مستندات',
                                accent: const Color(0xFF528A69),
                                onTap: () => _open(context, const FormsDocumentsPage()),
                              ),
                              _ModuleCard(
                                icon: Icons.auto_awesome_rounded,
                                title: 'همیار هوشمند نگهداری',
                                subtitle: 'تحلیل ریسک، اولویت‌بندی و پیشنهاد اقدام',
                                accent: const Color(0xFF0B7774),
                                onTap: () => _open(context, const MaintenanceAssistantPage()),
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

                if (!isDesktop) return dashboard;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _navigationPanel(context),
                    Expanded(child: dashboard),
                  ],
                );
              },
            ),
          ),
        ),
      );

  int get _criticalOpenOrders => _orders.where((order) {
        final status = order['status']?.toString();
        final isOpen = status != 'completed' && status != 'cancelled';
        return isOpen &&
            (order['priority'] == 'critical' ||
                order['workOrderType'] == 'emergency');
      }).length;

  int get _unassignedOpenOrders => _orders.where((order) {
        final status = order['status']?.toString();
        final isOpen = status != 'completed' && status != 'cancelled';
        return isOpen && order['assignedToUserId'] == null;
      }).length;

  Widget _engineeringBriefing(BuildContext context, {required bool isWide}) {
    final signals = <Widget>[];

    if (_criticalOpenOrders > 0) {
      signals.add(_EngineeringSignal(
        icon: Icons.priority_high_rounded,
        title: 'دستورکار بحرانی یا اضطراری',
        value: _criticalOpenOrders.toString(),
        description: 'اثر بر تولید و وضعیت ایمن تجهیز را بررسی کنید؛ مسئول شیفت باید اولویت اقدام را تأیید کند.',
        accent: const Color(0xFFB64E4E),
        onTap: () => _open(context, const WorkOrdersPage()),
      ));
    }
    if (_duePlans.isNotEmpty) {
      signals.add(_EngineeringSignal(
        icon: Icons.event_busy_rounded,
        title: 'برنامه PM در پنجره موعد',
        value: _duePlans.length.toString(),
        description: 'امکان اجرا، منابع، قطعه و هرگونه تعویق مصوب را کنترل و ثبت کنید.',
        accent: const Color(0xFFB47A27),
        onTap: () => _open(context, const PreventiveMaintenancePage()),
      ));
    }
    if (_unassignedOpenOrders > 0) {
      signals.add(_EngineeringSignal(
        icon: Icons.person_off_rounded,
        title: 'دستورکار بدون مسئول اجرایی',
        value: _unassignedOpenOrders.toString(),
        description: 'بر اساس صلاحیت، تخصص و ظرفیت شیفت، مسئول مشخص کنید.',
        accent: const Color(0xFF4779B9),
        onTap: () => _open(context, const WorkOrdersPage()),
      ));
    }

    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: const Color(0xFFE0E8EC)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x070D3142),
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
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5F3F1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.engineering_rounded,
                  color: Color(0xFF0B7774),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'میز تصمیم‌گیری مهندسی',
                      style: TextStyle(
                        color: Color(0xFF183746),
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'سیگنال‌های عملیاتی که از داده‌های ثبت‌شده استخراج شده‌اند',
                      style: TextStyle(
                        color: Color(0xFF82949D),
                        fontSize: 10,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (isWide)
                FilledButton.icon(
                  onPressed: () => _open(context, const MaintenanceAssistantPage()),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0B7774),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                  label: const Text('تحلیل هوشمند'),
                ),
            ],
          ),
          const SizedBox(height: 17),
          if (!_connected && _assets.isEmpty && _orders.isEmpty && _duePlans.isEmpty)
            const Text(
              'برای نمایش اولویت‌های واقعی، ابتدا به API متصل شوید. اعداد نمونه یا ساختگی در این پنل نمایش داده نمی‌شوند.',
              style: TextStyle(
                color: Color(0xFF71868F),
                height: 1.8,
                fontSize: 11,
              ),
            )
          else if (signals.isEmpty)
            const Text(
              'با قواعد غربالگری فعلی، سیگنال فوری در داده‌های دریافت‌شده پیدا نشد. این نتیجه به معنی نبود ریسک نیست؛ کامل‌بودن داده‌ها و سوابق را بررسی کنید.',
              style: TextStyle(
                color: Color(0xFF71868F),
                height: 1.8,
                fontSize: 11,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 850 ? 3 : 1;
                return GridView.count(
                  crossAxisCount: columns,
                  crossAxisSpacing: 11,
                  mainAxisSpacing: 11,
                  childAspectRatio: columns == 3 ? 1.72 : 2.45,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: signals,
                );
              },
            ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFF64808A)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'این لایه، غربالگری شفاف مبتنی بر قواعد و داده‌های فعلی است؛ تشخیص قطعی خرابی، FMEA یا جایگزین قضاوت مهندس و مسئول ایمنی نیست.',
                    style: TextStyle(
                      color: Color(0xFF6D838C),
                      fontSize: 10,
                      height: 1.7,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!isWide) ...[
            const SizedBox(height: 13),
            OutlinedButton.icon(
              onPressed: () => _open(context, const MaintenanceAssistantPage()),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('گفت‌وگو با همیار هوشمند'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _navigationPanel(BuildContext context, {bool inDrawer = false}) {
    Widget item({
      required IconData icon,
      required String title,
      required VoidCallback action,
      bool selected = false,
    }) =>
        InkWell(
          onTap: () {
            if (inDrawer) Navigator.of(context).pop();
            action();
          },
          borderRadius: BorderRadius.circular(13),
          child: Container(
            margin: const EdgeInsets.only(bottom: 5),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFF1E5960) : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
              border: selected
                  ? Border.all(color: const Color(0xFF34777A))
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: selected ? Colors.white : const Color(0xFFA8BBC1),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xFFD0DCE0),
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.circle,
                    size: 7,
                    color: Color(0xFF66D2C0),
                  ),
              ],
            ),
          ),
        );

    return Container(
      width: inDrawer ? null : 248,
      color: const Color(0xFF102F3B),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 18, 13, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 3, 9, 22),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0E807A), Color(0xFF25A095)],
                        ),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.factory_rounded,
                        color: Colors.white,
                        size: 23,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'IFCMMS',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            letterSpacing: 1.1,
                          ),
                        ),
                        Text(
                          'ENGINEERING CMMS',
                          style: TextStyle(
                            color: Color(0xFF91A9B1),
                            fontSize: 8,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(10, 0, 10, 9),
                child: Text(
                  'مرکز فرمان',
                  style: TextStyle(
                    color: Color(0xFF79939D),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              item(
                icon: Icons.dashboard_rounded,
                title: 'داشبورد مهندسی',
                action: () {},
                selected: true,
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(10, 16, 10, 9),
                child: Text(
                  'مدیریت دارایی و عملیات',
                  style: TextStyle(
                    color: Color(0xFF79939D),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              item(
                icon: Icons.precision_manufacturing_rounded,
                title: 'بانک دارایی و تجهیزات',
                action: () => _open(context, const AssetRegistryPage()),
              ),
              item(
                icon: Icons.factory_rounded,
                title: 'کارخانه مرجع',
                action: () => _openReferencePlant(context),
              ),
              item(
                icon: Icons.calendar_month_rounded,
                title: 'برنامه‌ریزی نگهداری',
                action: () => _open(context, const PreventiveMaintenancePage()),
              ),
              item(
                icon: Icons.assignment_rounded,
                title: 'درخواست و دستورکار',
                action: () => _open(context, const WorkOrdersPage()),
              ),
              item(
                icon: Icons.handyman_rounded,
                title: 'تعمیرات اساسی و اورهال',
                action: () => _open(context, const WorkOrdersPage(typeFilter: 'overhaul')),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(10, 16, 10, 9),
                child: Text(
                  'تحلیل و مستندات',
                  style: TextStyle(
                    color: Color(0xFF79939D),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              item(
                icon: Icons.analytics_rounded,
                title: 'گزارش‌ها و قابلیت اطمینان',
                action: () => _open(context, const ReportsPage()),
              ),
              item(
                icon: Icons.fact_check_rounded,
                title: 'فرم‌ها و مدارک',
                action: () => _open(context, const FormsDocumentsPage()),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFF17434E),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: const Color(0xFF285A63)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          color: Color(0xFF68D4C1),
                          size: 17,
                        ),
                        SizedBox(width: 7),
                        Text(
                          'همیار هوشمند',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'تحلیل وضعیت، اولویت‌بندی و پیشنهاد اقدام مهندسی',
                      style: TextStyle(
                        color: Color(0xFFB4C7CC),
                        fontSize: 9,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () {
                        if (inDrawer) Navigator.of(context).pop();
                        _open(context, const MaintenanceAssistantPage());
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF16877F),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                      child: const Text(
                        'ورود به همیار',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 13),
              Text(
                _connected ? '●  متصل به سرویس' : '○  در انتظار اتصال به سرویس',
                style: TextStyle(
                  color: _connected ? const Color(0xFF81D8BC) : const Color(0xFF9BB0B7),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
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
                        'تصویر یکپارچه از دارایی‌ها، قابلیت اطمینان تجهیزات و عملیات تعمیراتی کارخانه',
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
                'IFCMMS  •  سامانه مدیریت دارایی و نگهداری تأسیسات صنعتی',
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

class _EngineeringSignal extends StatelessWidget {
  const _EngineeringSignal({
    required this.icon,
    required this.title,
    required this.value,
    required this.description,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final String description;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFFFAFCFD),
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: accent.withValues(alpha: .24)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, color: accent, size: 19),
                    ),
                    const Spacer(),
                    Text(
                      value,
                      style: TextStyle(
                        color: accent,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF234653),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Expanded(
                  child: Text(
                    description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF748991),
                      fontSize: 9,
                      height: 1.65,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Text(
                      'مشاهده و پیگیری',
                      style: TextStyle(
                        color: accent,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_back_rounded, color: accent, size: 13),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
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
