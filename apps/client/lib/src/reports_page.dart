import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'dashboard_visuals.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final _baseUrlController = TextEditingController(text: DemoApiSession.baseUrl);
  final _tokenController = TextEditingController(text: DemoApiSession.bearerToken);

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

  @override
  void dispose() {
    _baseUrlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() => _loading = true);
    try {
      final token = _tokenController.text.trim().isEmpty
          ? await requestDevelopmentToken(
              baseUrl: _baseUrlController.text,
              username: 'demo-admin',
              password: 'Demo-Only-2026!',
            )
          : _tokenController.text.trim();
      await DemoApiSession.configure(url: _baseUrlController.text, token: token);
      _api = DemoApiSession.client;
      _tokenController.text = token;
      await _load();
    } catch (error) {
      _message(error.toString());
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

  int get _assetsWithMultipleBreakdownOrders {
    final counts = <String, int>{};
    for (final order in _orders) {
      final type = order['workOrderType'];
      final id = order['assetId']?.toString();
      if ((type != 'corrective' && type != 'emergency') ||
          id == null ||
          id.isEmpty ||
          order['status'] == 'cancelled') {
        continue;
      }
      counts.update(id, (value) => value + 1, ifAbsent: () => 1);
    }
    return counts.values.where((value) => value >= 2).length;
  }

  List<Map<String, dynamic>> get _completedBreakdownOrders =>
      _orders.where((order) =>
          order['status'] == 'completed' &&
          (order['workOrderType'] == 'corrective' ||
              order['workOrderType'] == 'emergency')).toList();

  List<Map<String, dynamic>> get _completedBreakdownOrdersWithDuration =>
      _completedBreakdownOrders.where((order) {
        final duration = order['actualDurationMinutes'];
        return duration is num && duration > 0;
      }).toList();

  int get _completedBreakdownOrdersWithoutDuration =>
      _completedBreakdownOrders.length -
      _completedBreakdownOrdersWithDuration.length;

  double? get _meanRepairMinutes {
    final samples = _completedBreakdownOrdersWithDuration
        .map((order) => (order['actualDurationMinutes'] as num).toDouble())
        .toList();
    if (samples.isEmpty) return null;
    return samples.reduce((a, b) => a + b) / samples.length;
  }

  String get _mttrLabel {
    final value = _meanRepairMinutes;
    if (value == null) return 'بدون داده';
    final minutes = value.round();
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    if (hours == 0) return remainder.toString() + ' دقیقه';
    return hours.toString() + ' ساعت و ' + remainder.toString() + ' دقیقه';
  }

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

  Widget _connectionPanel() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            margin: const EdgeInsets.all(20),
            padding: const EdgeInsets.all(23),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFE5ECF0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.analytics_rounded, size: 44, color: Color(0xFF7864A8)),
                const SizedBox(height: 13),
                Text(
                  'اتصال برای مشاهده گزارش‌های واقعی',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF183746),
                      ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _baseUrlController,
                  decoration: const InputDecoration(labelText: 'آدرس سرویس API'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _tokenController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'توکن (برای ورود خودکار خالی بگذارید)',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _loading ? null : _connect,
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('ورود دمو و محاسبه شاخص‌ها'),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            title: const Text('گزارش‌های مدیریتی و شاخص‌ها'),
            actions: [
              IconButton(
                tooltip: 'به‌روزرسانی گزارش',
                onPressed: _loading ? null : _load,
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
                      final horizontal = isWide ? 32.0 : (isTablet ? 24.0 : 15.0);
                      return RefreshIndicator(
                        onRefresh: _load,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(horizontal, 10, horizontal, 30),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1250),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _reportHero(isWide),
                                  if (_loading)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 14),
                                      child: LinearProgressIndicator(),
                                    ),
                                  if (DemoApiSession.offlineReadOnlyMode)
                                    const Card(
                                      color: Color(0xFFFFF3CD),
                                      child: ListTile(
                                        dense: true,
                                        leading: Icon(Icons.cloud_off_outlined),
                                        title: Text('حالت آفلاین — شاخص‌ها از آخرین داده‌های ذخیره‌شده‌اند.'),
                                        subtitle: Text('برای به‌روزرسانی و ثبت عملیات به سرویس متصل شوید.'),
                                      ),
                                    ),
                                  const SizedBox(height: 24),
                                  const DashboardSectionTitle(
                                    title: 'شاخص‌های کلیدی عملکرد',
                                    subtitle: 'محاسبه‌شده از سوابق ثبت‌شده در سامانه',
                                  ),
                                  GridView.count(
                                    crossAxisCount: isWide ? 4 : 2,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    childAspectRatio: isWide ? 1.55 : (isTablet ? 1.75 : 1.25),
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
                                        title: 'دستورکارهای باز',
                                        value: _openOrders.toString(),
                                        icon: Icons.assignment_late_rounded,
                                        accent: const Color(0xFFD18B32),
                                        caption: 'در انتظار اقدام',
                                      ),
                                      DashboardMetricCard(
                                        title: 'تجهیزات بحرانی',
                                        value: _criticalAssets.toString(),
                                        icon: Icons.warning_amber_rounded,
                                        accent: const Color(0xFFB95C52),
                                        caption: 'بحرانی و با اهمیت بالا',
                                      ),
                                      DashboardMetricCard(
                                        title: 'PM تکمیل‌شده',
                                        value: _pmRateLabel,
                                        icon: Icons.event_available_rounded,
                                        accent: const Color(0xFF4779B9),
                                        caption: 'از کل دستورکارهای PM',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 25),
                                  const DashboardSectionTitle(
                                    title: 'تحلیل وضعیت و حجم کار',
                                    subtitle: 'توزیع دستورکارها بر اساس وضعیت و نوع فعالیت',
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
                                  const SizedBox(height: 25),
                                  const DashboardSectionTitle(
                                    title: 'قابلیت اطمینان و نگهداری',
                                    subtitle: 'شاخص‌های محاسبه‌پذیر با داده‌های موجود',
                                  ),
                                  GridView.count(
                                    crossAxisCount: isWide ? 3 : 1,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    childAspectRatio: isWide ? 2.45 : (isTablet ? 4.2 : 3.2),
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    children: [
                                      DashboardMetricCard(
                                        title: 'میانگین مدت واقعی تعمیر ثبت‌شده',
                                        value: _mttrLabel,
                                        icon: Icons.timer_rounded,
                                        accent: const Color(0xFF7864A8),
                                        caption: 'از ' + _completedBreakdownOrdersWithDuration.length.toString() + ' دستورکار اصلاحی/اضطراری خاتمه‌یافته با مدت معتبر',
                                      ),
                                      DashboardMetricCard(
                                        title: 'برنامه‌های PM نزدیک موعد',
                                        value: _duePlans.length.toString(),
                                        icon: Icons.calendar_month_rounded,
                                        accent: const Color(0xFF4779B9),
                                        caption: 'نیازمند کنترل و برنامه‌ریزی',
                                      ),
                                      DashboardMetricCard(
                                        title: 'تجهیزات با چند سابقه اصلاحی',
                                        value: _assetsWithMultipleBreakdownOrders.toString(),
                                        icon: Icons.repeat_rounded,
                                        accent: const Color(0xFFB95C52),
                                        caption: 'بیش از یک دستورکار اصلاحی/اضطراری در نمونه',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Container(
                                    padding: const EdgeInsets.all(17),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEAF0F3),
                                      borderRadius: BorderRadius.circular(17),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.info_outline_rounded, color: Color(0xFF47717E)),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'میانگین مدت واقعی فقط از دستورکارهای اصلاحی/اضطراری خاتمه‌یافته با مدت مثبت محاسبه شده است. ' +
                                                _completedBreakdownOrdersWithoutDuration.toString() +
                                                ' دستورکار خرابی تکمیل‌شده فاقد مدت معتبر است. این مقدار فقط با تعریف مصوب زمان تعمیر فعال می‌تواند MTTR تلقی شود؛ MTBF به ساعت کارکرد تجمعی نیاز دارد و Availability به داده توقف/انتظار. بیش از یک دستورکار برای یک تجهیز، به‌تنهایی اثبات خرابی تکراری نیست و باید Failure Mode/علت مقایسه شود. شاخص PM در این صفحه نسبت دستورکارهای پیشگیرانه تکمیل‌شده به کل دستورکارهای PM ثبت‌شده در نمونه است، نه PM Compliance.',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              height: 1.8,
                                              color: Color(0xFF536F7B),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Text(
                                    'داده‌های تحلیل‌شده: ' +
                                        _assets.length.toString() +
                                        ' تجهیز، ' +
                                        _orders.length.toString() +
                                        ' دستورکار، ' +
                                        _duePlans.length.toString() +
                                        ' برنامه سررسیدشده',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF8A9AA2),
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      );

  Widget _reportHero(bool isWide) => Container(
        padding: EdgeInsets.all(isWide ? 27 : 21),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF342F63), Color(0xFF55518C), Color(0xFF477E91)],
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
                    'PERFORMANCE & RELIABILITY',
                    style: TextStyle(
                      color: Color(0xFFC9D2F1),
                      letterSpacing: 1.1,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 13),
                  Text(
                    'مرکز تحلیل عملکرد\nتجهیزات و تعمیرات',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      height: 1.35,
                      fontSize: isWide ? 27 : 22,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'شاخص‌های مدیریتی مبتنی بر داده‌های واقعی عملیات',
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
