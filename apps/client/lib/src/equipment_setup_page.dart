import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'asset_registry_page.dart';
import 'asset_workbench_page.dart';

/// Routes an onboarding task to one concrete equipment record.
/// It intentionally does not expose a tenant-wide PM or inspection catalogue.
class EquipmentSetupPage extends StatefulWidget {
  const EquipmentSetupPage({
    super.key,
    required this.assets,
    required this.title,
    required this.description,
    required this.initialTabIndex,
    this.referenceMode,
  });

  final List<Map<String, dynamic>> assets;
  final String title;
  final String description;
  final int initialTabIndex;
  final String? referenceMode;

  @override
  State<EquipmentSetupPage> createState() => _EquipmentSetupPageState();
}

class _EquipmentSetupPageState extends State<EquipmentSetupPage> {
  late List<Map<String, dynamic>> _assets = List.of(widget.assets);
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reload();
    });
  }

  Future<void> _reload() async {
    if (DemoApiSession.bearerToken.isEmpty) return;
    setState(() => _loading = true);
    try {
      final assets = await DemoApiSession.client.listAssetRegistry();
      if (mounted) setState(() => _assets = assets);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('دریافت تجهیزات انجام نشد: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addEquipment() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const AssetRegistryPage(initialAction: 'assistant'),
      ),
    );
    if (mounted) await _reload();
  }

  Future<void> _openAsset(Map<String, dynamic> asset) async {
    final treeStepCompleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AssetWorkbenchPage(
          asset: asset,
          initialTabIndex: widget.initialTabIndex,
          referenceMode: widget.referenceMode,
          returnToSetupOnTreeCreated: widget.initialTabIndex == 1,
        ),
      ),
    );
    if (!mounted) return;
    await _reload();
    if (mounted && treeStepCompleted == true && widget.initialTabIndex == 1) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            title: Text(widget.title),
            backgroundColor: const Color(0xFFF3F6F8),
            actions: [
              IconButton(
                tooltip: 'بازخوانی تجهیزات',
                onPressed: _loading ? null : _reload,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2F3),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFD8E5E8)),
                    ),
                    child: Text(
                      widget.description,
                      style: const TextStyle(
                        color: Color(0xFF47636D),
                        fontSize: 12,
                        height: 1.8,
                      ),
                    ),
                  ),
                ),
                if (_loading) const LinearProgressIndicator(),
                Expanded(
                  child: _assets.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.precision_manufacturing_outlined,
                                  size: 48,
                                  color: Color(0xFF78909C),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'هنوز تجهیزی ثبت نشده است.',
                                  style: TextStyle(
                                    color: Color(0xFF214653),
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'ابتدا شناسنامه یک تجهیز واقعی را ثبت کنید؛ سپس همین مرحله را برای همان تجهیز ادامه دهید.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Color(0xFF718790),
                                    height: 1.7,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                FilledButton.icon(
                                  onPressed: _loading ? null : _addEquipment,
                                  icon: const Icon(Icons.add),
                                  label: const Text('ثبت اولین تجهیز'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _reload,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount: _assets.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final asset = _assets[index];
                              final code = asset['code']?.toString() ?? '';
                              final name = asset['name']?.toString() ?? '';
                              final assetId = asset['id']?.toString();
                              final childCount = _assets
                                  .where((item) =>
                                      item['parentAssetId']?.toString() == assetId)
                                  .length;
                              final parentId = asset['parentAssetId']?.toString();
                              Map<String, dynamic>? parent;
                              for (final candidate in _assets) {
                                if (candidate['id'].toString() == parentId) {
                                  parent = candidate;
                                  break;
                                }
                              }
                              return Card(
                                color: Colors.white,
                                child: ListTile(
                                  leading: const CircleAvatar(
                                    backgroundColor: Color(0xFFEAF2F3),
                                    child: Icon(
                                      Icons.precision_manufacturing_rounded,
                                      color: Color(0xFF176D70),
                                    ),
                                  ),
                                  title: Text(
                                    name,
                                    style: const TextStyle(
                                      color: Color(0xFF214653),
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  subtitle: Text(
                                    [
                                      if (code.isNotEmpty) 'کد: $code',
                                      if ((asset['model'] ?? '').toString().isNotEmpty)
                                        'مدل: ${asset['model']}',
                                      if ((asset['serialNumber'] ?? '').toString().isNotEmpty)
                                        'سریال: ${asset['serialNumber']}',
                                      if (parent != null)
                                        'والد: ${parent['code']} — ${parent['name']}',
                                      if (widget.initialTabIndex == 1)
                                        'زیرتجهیز مستقیم: $childCount',
                                    ].join(' • '),
                                  ),
                                  trailing: const Icon(Icons.chevron_left_rounded),
                                  onTap: () => _openAsset(asset),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      );
}
