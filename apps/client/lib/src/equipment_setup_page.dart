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

  IconData get _setupIcon => switch (widget.initialTabIndex) {
        1 => Icons.account_tree_rounded,
        2 => Icons.inventory_2_rounded,
        3 => Icons.assignment_rounded,
        4 => Icons.fact_check_rounded,
        _ => Icons.settings_suggest_rounded,
      };

  Widget _setupHero() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF173946), Color(0xFF0F7778)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(color: Color(0x1C173946), blurRadius: 18, offset: Offset(0, 7)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 49,
              height: 49,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.white.withValues(alpha: .17)),
              ),
              child: Icon(_setupIcon, color: const Color(0xFFFFC46B), size: 25),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(color: const Color(0xFF172A34), fontSize: 15, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    widget.description,
                    style: const TextStyle(color: Color(0xFFD0E2E2), fontSize: 10, height: 1.7),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            Container(
              constraints: const BoxConstraints(minWidth: 46),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Column(
                children: [
                  Text(
                    _assets.length.toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const Text('تجهیز', style: TextStyle(color: Color(0xFFD0E2E2), fontSize: 9)),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0B141B),
          appBar: AppBar(
            title: Text(widget.title),
            backgroundColor: const Color(0xFF0B141B),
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
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                  child: _setupHero(),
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
                                    backgroundColor: Color(0xFF203B43),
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
