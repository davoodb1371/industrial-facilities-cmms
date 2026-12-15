import 'package:material_ui/material_ui.dart';

import 'api_client.dart';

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

  Widget _metric(String label, int value, IconData icon) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(icon, size: 30, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 14),
              Expanded(child: Text(label)),
              Text(
                value.toString(),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
        ),
      );

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('گزارش‌های مدیریتی و شاخص‌ها'),
            actions: [
              IconButton(
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: SafeArea(
            child: _api == null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        TextField(
                          controller: _baseUrlController,
                          decoration:
                              const InputDecoration(labelText: 'آدرس سرویس API'),
                        ),
                        TextField(
                          controller: _tokenController,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'توکن (برای ورود خودکار خالی بگذارید)',
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _loading ? null : _connect,
                          child: const Text('ورود دمو و محاسبه شاخص‌ها'),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          'شاخص‌ها از اطلاعات واقعی دیتابیس محاسبه می‌شوند.',
                          style: Theme.of(context).textTheme.bodyMedium,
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
                        const SizedBox(height: 12),
                        _metric('کل تجهیزات', _assets.length,
                            Icons.precision_manufacturing_outlined),
                        _metric('دستورکارهای باز', _count('open'),
                            Icons.assignment_outlined),
                        _metric('در حال انجام', _count('inProgress'),
                            Icons.build_outlined),
                        _metric('تکمیل‌شده', _count('completed'),
                            Icons.task_alt),
                        _metric('برنامه‌های PM سررسیدشده', _duePlans.length,
                            Icons.calendar_month_outlined),
                        _metric('کل دستورکارها', _orders.length,
                            Icons.summarize_outlined),
                        if (_loading) const LinearProgressIndicator(),
                      ],
                    ),
                  ),
          ),
        ),
      );
}
