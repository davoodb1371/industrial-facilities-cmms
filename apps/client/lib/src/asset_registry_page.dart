import 'package:material_ui/material_ui.dart';

import 'api_client.dart';

class AssetRegistryPage extends StatefulWidget {
  const AssetRegistryPage({super.key});

  @override
  State<AssetRegistryPage> createState() => _AssetRegistryPageState();
}

class _AssetRegistryPageState extends State<AssetRegistryPage> {
  final _baseUrlController = TextEditingController(text: DemoApiSession.baseUrl);
  final _tokenController = TextEditingController(text: DemoApiSession.bearerToken);
  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _sites = [];
  List<Map<String, dynamic>> _families = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (DemoApiSession.bearerToken.isNotEmpty) {
      _api = DemoApiSession.client;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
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
      DemoApiSession.configure(url: _baseUrlController.text, token: token);
      _api = DemoApiSession.client;
      _tokenController.text = token;
      await _load();
      _message('اتصال به بانک تجهیزات برقرار شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    if (mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        api.listAssetRegistry(),
        api.listSites(),
        api.listAssetFamilies(),
      ]);
      if (!mounted) return;
      setState(() {
        _assets = results[0];
        _sites = results[1];
        _families = results[2];
      });
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createAsset() async {
    final api = _api;
    if (api == null) {
      _message('ابتدا به سرویس متصل شوید.');
      return;
    }
    if (_sites.isEmpty || _families.isEmpty) {
      _message('برای ثبت تجهیز، ابتدا باید سایت و خانواده تجهیز تعریف شود.');
      return;
    }

    final types = await api.listAssetTypes(_families.first['id'].toString());
    if (!mounted) return;
    if (types.isEmpty) {
      _message('برای این خانواده هنوز نوع تجهیز تعریف نشده است.');
      return;
    }

    final code = TextEditingController();
    final name = TextEditingController();
    final manufacturer = TextEditingController();
    final model = TextEditingController();
    final serial = TextEditingController();
    var siteId = _sites.first['id'].toString();
    var typeId = types.first['id'].toString();

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('ثبت تجهیز جدید'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: code,
                    decoration: const InputDecoration(labelText: 'کد تجهیز'),
                  ),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'نام تجهیز'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: siteId,
                    decoration: const InputDecoration(labelText: 'سایت'),
                    items: _sites
                        .map((item) => DropdownMenuItem<String>(
                              value: item['id'].toString(),
                              child: Text(item['name'].toString()),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => siteId = value);
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: typeId,
                    decoration: const InputDecoration(labelText: 'نوع تجهیز'),
                    items: types
                        .map((item) => DropdownMenuItem<String>(
                              value: item['id'].toString(),
                              child: Text(item['name'].toString()),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => typeId = value);
                    },
                  ),
                  TextField(
                    controller: manufacturer,
                    decoration: const InputDecoration(labelText: 'سازنده'),
                  ),
                  TextField(
                    controller: model,
                    decoration: const InputDecoration(labelText: 'مدل'),
                  ),
                  TextField(
                    controller: serial,
                    decoration: const InputDecoration(labelText: 'شماره سریال'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () {
                if (code.text.trim().isEmpty || name.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(dialogContext, {
                  'code': code.text.trim(),
                  'name': name.text.trim(),
                  'siteId': siteId,
                  'assetTypeId': typeId,
                  'tagNumber': code.text.trim(),
                  'manufacturer': manufacturer.text.trim().isEmpty
                      ? null
                      : manufacturer.text.trim(),
                  'model': model.text.trim().isEmpty ? null : model.text.trim(),
                  'serialNumber':
                      serial.text.trim().isEmpty ? null : serial.text.trim(),
                  'status': 'inService',
                  'criticality': 'medium',
                  'specifications': <String, dynamic>{},
                });
              },
              child: const Text('ثبت تجهیز'),
            ),
          ],
        ),
      ),
    );

    code.dispose();
    name.dispose();
    manufacturer.dispose();
    model.dispose();
    serial.dispose();
    if (body == null || !mounted) return;

    setState(() => _loading = true);
    try {
      await api.createAsset(body);
      await _load();
      _message('تجهیز با موفقیت ثبت شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _statusLabel(Object? value) {
    switch (value?.toString()) {
      case 'inService':
        return 'در سرویس';
      case 'standby':
        return 'آماده‌به‌کار';
      case 'underMaintenance':
        return 'در تعمیر';
      case 'outOfService':
        return 'خارج از سرویس';
      case 'retired':
        return 'اسقاط‌شده';
      default:
        return value?.toString() ?? 'نامشخص';
    }
  }

  String _criticalityLabel(Object? value) {
    switch (value?.toString()) {
      case 'low':
        return 'کم';
      case 'medium':
        return 'متوسط';
      case 'high':
        return 'زیاد';
      case 'critical':
        return 'بحرانی';
      default:
        return value?.toString() ?? 'نامشخص';
    }
  }

  String _errorText(Object error) =>
      error is ApiException ? error.message : error.toString();

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final apiConnected = _api != null;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('بانک تجهیزات و شناسنامه دارایی'),
          actions: [
            IconButton(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
              tooltip: 'بازخوانی',
            ),
          ],
        ),
        floatingActionButton: apiConnected
            ? FloatingActionButton.extended(
                onPressed: _loading ? null : _createAsset,
                icon: const Icon(Icons.add),
                label: const Text('ثبت تجهیز'),
              )
            : null,
        body: SafeArea(
          child: Column(
            children: [
              if (!apiConnected) _connectionPanel(),
              if (_loading) const LinearProgressIndicator(),
              if (apiConnected)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'تجهیزات ثبت‌شده: ' + _assets.length.toString(),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        'سایت‌ها: ' + _sites.length.toString(),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: apiConnected
                    ? _assets.isEmpty
                        ? const Center(child: Text('هنوز تجهیزی ثبت نشده است.'))
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                              itemCount: _assets.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final asset = _assets[index];
                                return Card(
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                      child: Icon(Icons.precision_manufacturing),
                                    ),
                                    title: Text(
                                      (asset['name'] ?? '').toString(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      'کد: ' +
                                          (asset['code'] ?? '-').toString() +
                                          '  |  وضعیت: ' +
                                          _statusLabel(asset['status']) +
                                          '\nاهمیت: ' +
                                          _criticalityLabel(asset['criticality']) +
                                          '  |  مدل: ' +
                                          (asset['model'] ?? '-').toString(),
                                    ),
                                    isThreeLine: true,
                                  ),
                                );
                              },
                            ),
                          )
                    : const Center(
                        child: Text('برای مشاهده و ثبت تجهیزات، به API متصل شوید.'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _connectionPanel() => Card(
        margin: const EdgeInsets.all(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('اتصال به سرور دمو'),
              const SizedBox(height: 8),
              TextField(
                controller: _baseUrlController,
                decoration: const InputDecoration(labelText: 'آدرس سرویس API'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _tokenController,
                decoration: const InputDecoration(
                  labelText: 'توکن (برای ورود خودکار خالی بگذارید)',
                ),
                obscureText: true,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loading ? null : _connect,
                child: const Text('ورود دمو و دریافت تجهیزات'),
              ),
            ],
          ),
        ),
      );
}
