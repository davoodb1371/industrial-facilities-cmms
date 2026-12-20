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
    await DemoApiSession.restoreSession();
    if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
    setState(() {
      _api = DemoApiSession.client;
      _baseUrlController.text = DemoApiSession.baseUrl;
      _tokenController.text = DemoApiSession.bearerToken;
    });
    await _load();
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
      _message(error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
        order['status'] != 'cancelled').toList();
    if (pmOrders.isEmpty) return null;
    final completed = pmOrders.where((order) => order['status'] == 'completed').length;
    return completed * 100 / pmOrders.length;
  }

  String get _pmRateLabel {
    final value = _pmCompletionRate;
    return value == null ? '—' : value.toStringAsFixed(1) + '٪';
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Widget _connectionPanel() => SessionRequiredPanel(
        loading: _loading,
        onRetry: _restoreSession,
        title: 'نشست سازمانی برای گزارش‌ها در دسترس نیست',
      );


  Widget _reportHero(bool isWide) => Container(
        padding: EdgeInsets.all(isWide ? 27 : 21),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF102E3B), Color(0xFF0D5961), Color(0xFF117C76)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'DABERIA  |  ENGINEERING OPERATIONS',
                    style: TextStyle(
                      color: Color(0xFFC9D2F1),
                      letterSpacing: 1.1,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 13),
                  Text(
                    'گزارش مهندسی عملیات\nتجهیزات و دستورکارها',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      height: 1.35,
                      fontSize: isWide ? 27 : 22,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'نمای وضعیت اجرا، حجم کار و برنامه‌های نگهداری ثبت‌شده',
                    style: TextStyle(color: Color(0xFFD7DDEB), fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: isWide ? 95 : 65,
              height: isWide ? 95 : 65,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: .18)),
              ),
              child: Icon(
                Icons.query_stats_rounded,
                size: isWide ? 55 : 39,
                color: Colors.white,
              ),
            ),
          ],
        ),
      );

  Widget _statusPanel() => DashboardChartPanel(
        title: 'توزیع وضعیت دستورکارها',
        subtitle: 'مقایسه وضعیت عملیات جاری',
        child: DashboardDonutChart(
          values: [
            DonutDatum('باز', _count('open'), const Color(0xFFD59A42)),
            DonutDatum('ارجاع‌شده', _count('assigned'), const Color(0xFF5688BC)),
            DonutDatum('در حال اجرا', _count('inProgress'), const Color(0xFF15918B)),
            DonutDatum('تکمیل‌شده', _count('completed'), const Color(0xFF74A77D)),
          ],
        ),
      );

  Widget _typePanel() => DashboardChartPanel(
        title: 'ترکیب نوع فعالیت',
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
              _orders.where((order) => order['workOrderType'] == 'preventive').length,
              const Color(0xFF4779B9),
            ),
            StatusBarDatum(
              'بازرسی',
              _orders.where((order) => order['workOrderType'] == 'inspection').length,
              const Color(0xFF15918B),
            ),
            StatusBarDatum(
              'اضطراری و اورهال',
              _orders.where((order) =>
                  order['workOrderType'] == 'emergency' ||
                  order['workOrderType'] == 'overhaul').length,
              const Color(0xFFB95C52),
            ),
          ],
        ),
      );
}
