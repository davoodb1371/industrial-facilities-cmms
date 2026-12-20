import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'dashboard_visuals.dart';
import 'session_required_panel.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _duePlans = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreSession());
  }

  Future<void> _restoreSession() async {
    if (mounted) setState(() => _loading = true);
    try {
      await DemoApiSession.restoreSession();
      if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
      final api = DemoApiSession.client;
      setState(() => _api = api);
      await _load();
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
        api.listWorkOrders(),
        api.listDuePlans(),
      ]);
      if (!mounted) return;
      setState(() {
        _assets = results[0];
        _orders = results[1];
        _duePlans = results[2];
      });
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _errorText(Object error) =>
      error is ApiException ? error.message : error.toString();

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  int _count(String status) =>
      _orders.where((item) => item['status'] == status).length;

  int get _openOrders => _orders.where((order) {
        final status = order['status'];
        return status != 'completed' && status != 'cancelled';
      }).length;

  int get _criticalAssets => _assets.where((asset) {
        return asset['criticality'] == 'critical' ||
            asset['criticality'] == 'high';
      }).length;

  int get _breakdownOrders => _orders.where((order) {
        final type = order['workOrderType'];
        return type == 'corrective' || type == 'emergency';
      }).length;

  double? get _pmCompletionRate {
    final pmOrders = _orders.where((order) =>
        order['workOrderType'] == 'preventive' &&
        order['status'] != 'cancelled');
    if (pmOrders.isEmpty) return null;
    final completed =
        pmOrders.where((order) => order['status'] == 'completed').length;
    return completed * 100 / pmOrders.length;
  }

  String get _pmRateLabel {
    final value = _pmCompletionRate;
    return value == null ? '—' : value.toStringAsFixed(1) + '٪';
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            title: const Text('گزارش‌های مدیریتی'),
            backgroundColor: const Color(0xFFF3F6F8),
            surfaceTintColor: Colors.transparent,
            actions: [
              IconButton(
                tooltip: 'به‌روزرسانی گزارش‌ها',
                onPressed: _loading || _api == null ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: _api == null
                ? _connectionPanel()
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 940;
                      final isTablet = constraints.maxWidth >= 650;
                      final horizontal = isWide ? 30.0 : 16.0;
                      final columns = isWide ? 4 : 2;
                      return RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            horizontal,
                            18,
                            horizontal,
                            28,
                          ),
                          children: [
                            const DashboardSectionTitle(
                              title: 'وضعیت نگهداری و تعمیرات',
                              subtitle:
                                  'نمای مدیریتی بر اساس اطلاعات ثبت‌شده در سازمان',
                            ),
                            if (_loading) ...[
                              const SizedBox(height: 4),
                              const LinearProgressIndicator(),
                              const SizedBox(height: 12),
                            ],
                            if (DemoApiSession.offlineReadOnlyMode) ...[
                              const Card(
                                color: Color(0xFFFFF3CD),
                                child: ListTile(
                                  dense: true,
                                  leading: Icon(
                                    Icons.cloud_off_outlined,
                                    color: Color(0xFF795B00),
                                  ),
                                  title: Text('گزارش‌ها بر اساس آخرین داده ذخیره‌شده هستند.'),
                                  subtitle: Text(
                                    'برای مشاهده وضعیت به‌روز، اتصال سازمانی را برقرار کنید.',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            GridView.count(
                              crossAxisCount: columns,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: isWide ? 1.65 : (isTablet ? 1.3 : 1.0),
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              children: [
                                DashboardMetricCard(
                                  title: 'کل تجهیزات',
                                  value: _assets.length.toString(),
                                  icon: Icons.precision_manufacturing_rounded,
                                  accent: const Color(0xFF197C83),
                                  caption: 'دارایی‌های ثبت‌شده',
                                ),
                                DashboardMetricCard(
                                  title: 'تجهیزات مهم',
                                  value: _criticalAssets.toString(),
                                  icon: Icons.warning_amber_rounded,
                                  accent: const Color(0xFFB95C52),
                                  caption: 'اهمیت زیاد و بحرانی',
                                ),
                                DashboardMetricCard(
                                  title: 'دستورکار باز',
                                  value: _openOrders.toString(),
                                  icon: Icons.assignment_late_rounded,
                                  accent: const Color(0xFFD18B32),
                                  caption: 'نیازمند پیگیری',
                                ),
                                DashboardMetricCard(
                                  title: 'تکمیل PM',
                                  value: _pmRateLabel,
                                  icon: Icons.event_available_rounded,
                                  accent: const Color(0xFF537BA8),
                                  caption: 'از دستورکارهای PM ثبت‌شده',
                                ),
                              ],
                            ),
                            const SizedBox(height: 26),
                            DashboardSectionTitle(
                              title: 'ترکیب وضعیت دستورکارها',
                              subtitle: _orders.length.toString() +
                                  ' دستورکار در محدوده داده‌های دریافت‌شده',
                              trailing: Text(
                                _duePlans.length.toString() + ' برنامه سررسیدشده',
                                style: const TextStyle(
                                  color: Color(0xFF718790),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (isTablet)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: _statusPanel()),
                                  const SizedBox(width: 14),
                                  Expanded(child: _typePanel()),
                                ],
                              )
                            else ...[
                              _statusPanel(),
                              const SizedBox(height: 14),
                              _typePanel(),
                            ],
                            const SizedBox(height: 18),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8EFF2),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                'تعداد کارهای اصلاحی و اضطراری: ' +
                                    _breakdownOrders.toString() +
                                    '  •  برنامه‌های سررسیدشده: ' +
                                    _duePlans.length.toString(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFF607D88),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      );

  Widget _connectionPanel() => SessionRequiredPanel(
        loading: _loading,
        onRetry: _restoreSession,
        title: 'نشست سازمانی برای گزارش‌ها در دسترس نیست',
      );

  Widget _statusPanel() => DashboardChartPanel(
        title: 'وضعیت دستورکارها',
        subtitle: 'توزیع کارهای جاری و تکمیل‌شده',
        child: DashboardDonutChart(
          values: [
            DonutDatum('باز', _count('open'), const Color(0xFFD59A42)),
            DonutDatum('ارجاع‌شده', _count('assigned'), const Color(0xFF5688BC)),
            DonutDatum(
              'در حال اجرا',
              _count('inProgress'),
              const Color(0xFF15918B),
            ),
            DonutDatum(
              'تکمیل‌شده',
              _count('completed'),
              const Color(0xFF74A77D),
            ),
          ],
        ),
      );

  Widget _typePanel() => DashboardChartPanel(
        title: 'نوع فعالیت',
        subtitle: 'حجم کار نگهداری و تعمیرات',
        child: DashboardBarChart(
          values: [
            StatusBarDatum(
              'اصلاحی / خرابی',
              _breakdownOrders,
              const Color(0xFFD18B32),
            ),
            StatusBarDatum(
              'پیشگیرانه',
              _orders
                  .where((order) => order['workOrderType'] == 'preventive')
                  .length,
              const Color(0xFF4779B9),
            ),
            StatusBarDatum(
              'بازرسی',
              _orders
                  .where((order) => order['workOrderType'] == 'inspection')
                  .length,
              const Color(0xFF15918B),
            ),
            StatusBarDatum(
              'اضطراری و اورهال',
              _orders.where((order) {
                final type = order['workOrderType'];
                return type == 'emergency' || type == 'overhaul';
              }).length,
              const Color(0xFFB95C52),
            ),
          ],
        ),
      );
}
