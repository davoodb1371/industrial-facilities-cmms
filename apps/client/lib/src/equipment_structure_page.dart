import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'asset_registry_page.dart';

class EquipmentStructurePage extends StatefulWidget {
  const EquipmentStructurePage({super.key, this.initialAssetId});
  final String? initialAssetId;

  @override
  State<EquipmentStructurePage> createState() => _EquipmentStructurePageState();
}

class _EquipmentStructurePageState extends State<EquipmentStructurePage> {
  final _pageStorage = PageStorageBucket();
  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _bom = [];
  String? _selectedAssetId;
  bool _loading = false;
  bool _bomLoading = false;
  String? _error;

  Map<String, dynamic>? get _selectedAsset {
    for (final item in _assets) {
      if (item['id'].toString() == _selectedAssetId) return item;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _api = DemoApiSession.client;
    _selectedAssetId = widget.initialAssetId;
    _load();
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    setState(() { _loading = true; _error = null; });
    try {
      final result = await api.listAssetRegistry();
      if (!mounted) return;
      setState(() {
        _assets = result;
        if (_selectedAssetId == null ||
            !result.any((x) => x['id'].toString() == _selectedAssetId)) {
          _selectedAssetId = result.isEmpty ? null : result.first['id'].toString();
        }
      });
      await _loadBom();
    } catch (error) {
      if (mounted) setState(() => _error = _errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadBom() async {
    final api = _api;
    final id = _selectedAssetId;
    if (api == null || id == null) {
      if (mounted) setState(() => _bom = []);
      return;
    }
    setState(() => _bomLoading = true);
    try {
      final result = await api.listAssetBomItems(id);
      if (mounted) setState(() => _bom = result);
    } catch (error) {
      _message('دریافت BOM انجام نشد: ' + _errorText(error));
    } finally {
      if (mounted) setState(() => _bomLoading = false);
    }
  }

  String _errorText(Object error) => error is ApiException ? error.message : error.toString();

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  List<Map<String, dynamic>> _childrenOf(Map<String, dynamic> parent) {
    final id = parent['id'].toString();
    final list = _assets.where((x) => x['parentAssetId']?.toString() == id).toList();
    list.sort((a, b) => a['code'].toString().compareTo(b['code'].toString()));
    return list;
  }

  List<Map<String, dynamic>> _roots() {
    final ids = _assets.map((x) => x['id'].toString()).toSet();
    final roots = _assets.where((x) {
      final parent = x['parentAssetId']?.toString();
      return parent == null || parent.isEmpty || !ids.contains(parent);
    }).toList();
    roots.sort((a, b) => a['code'].toString().compareTo(b['code'].toString()));
    return roots;
  }

  int _descendantCount(Map<String, dynamic> asset, [Set<String>? seen]) {
    final visited = seen ?? <String>{};
    final id = asset['id'].toString();
    if (!visited.add(id)) return 0;
    var total = 0;
    for (final child in _childrenOf(asset)) {
      total += 1 + _descendantCount(child, visited);
    }
    return total;
  }

  Future<void> _select(Map<String, dynamic> asset) async {
    final id = asset['id'].toString();
    if (_selectedAssetId == id) return;
    setState(() => _selectedAssetId = id);
    await _loadBom();
  }

  Widget _nodeLabel(Map<String, dynamic> asset) {
    final selected = asset['id'].toString() == _selectedAssetId;
    return InkWell(
      onTap: () => _select(asset),
      child: Row(children: [
        Icon(Icons.precision_manufacturing_outlined,
            color: selected ? const Color(0xFF0D7778) : const Color(0xFF607D8B)),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(asset['name']?.toString() ?? 'بدون نام',
              style: TextStyle(fontWeight: FontWeight.w800,
                  color: selected ? const Color(0xFF0D7778) : const Color(0xFF294B57))),
          Text('کد: ${asset['code']}  •  تگ: ${asset['tagNumber'] ?? '-'}',
              style: const TextStyle(fontSize: 10, color: Color(0xFF82949B))),
        ])),
        if (selected) const Icon(Icons.check_circle, color: Color(0xFF0D7778)),
      ]),
    );
  }

  Widget _treeNode(Map<String, dynamic> asset, int depth, Set<String> ancestors) {
    final id = asset['id'].toString();
    if (ancestors.contains(id)) {
      return const ListTile(
        dense: true,
        leading: Icon(Icons.warning_amber_rounded, color: Colors.orange),
        title: Text('رابطه حلقوی در ساختار تجهیز'),
      );
    }
    final children = _childrenOf(asset);
    final selected = id == _selectedAssetId;
    final next = {...ancestors, id};
    final box = BoxDecoration(
      color: selected ? const Color(0xFFEAF5F2) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: selected ? const Color(0xFF99C9BC) : const Color(0xFFE5ECF0)),
    );
    return Container(
      margin: EdgeInsetsDirectional.only(start: depth * 14.0, bottom: 5),
      decoration: box,
      child: children.isEmpty
          ? ListTile(dense: true, onTap: () => _select(asset), title: _nodeLabel(asset))
          : ExpansionTile(
              key: PageStorageKey<String>('asset-$id'),
              initiallyExpanded: depth == 0 || selected,
              tilePadding: const EdgeInsets.symmetric(horizontal: 10),
              childrenPadding: const EdgeInsetsDirectional.only(start: 10, end: 8, bottom: 6),
              title: _nodeLabel(asset),
              trailing: Chip(
                visualDensity: VisualDensity.compact,
                label: Text('${children.length} زیرتجهیز'),
              ),
              onExpansionChanged: (_) => _select(asset),
              children: children.map((child) => _treeNode(child, depth + 1, next)).toList(),
            ),
    );
  }

  Future<void> _openRegistry({String? parentAssetId}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AssetRegistryPage(initialParentAssetId: parentAssetId),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _generateEngineeringProposal() async {
    final api = _api;
    final asset = _selectedAsset;
    if (api == null || asset == null) return;
    try {
      final proposal = await api.getAssetEngineeringProposal(asset['id'].toString());
      if (proposal['supported'] != true) {
        _message((proposal['message'] ?? 'برای این نوع تجهیز الگوی مهندسی تعریف نشده است.').toString());
        return;
      }
      final subs = (proposal['subassemblies'] as List? ?? const [])
          .map((x) => Map<String, dynamic>.from(x as Map)).toList();
      final bom = (proposal['bomItems'] as List? ?? const [])
          .map((x) => Map<String, dynamic>.from(x as Map)).toList();
      final selectedSubs = <String>{};
      final selectedBom = bom.map((x) => x['key'].toString()).toSet();
      final selection = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text('پیشنهاد خودکار ساختار و BOM'),
              content: SizedBox(
                width: 680,
                height: 620,
                child: ListView(children: [
                  const Text('این پیشنهاد از الگوی عمومی دابریا ساخته شده است؛ تطبیق OEM با سازنده و مدل این تجهیز انجام نشده است.',
                    style: TextStyle(height: 1.6, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  const Chip(avatar: Icon(Icons.verified_user_outlined, size: 17),
                    label: Text('شماره فنی و مقدار نصب‌شده حدس زده نمی‌شود')),
                  const SizedBox(height: 10),
                  const Text('۱) زیرتجهیزات قابل نگهداری', style: TextStyle(fontWeight: FontWeight.w900)),
                  const Text('فقط مواردی را علامت بزنید که واقعاً روی همین دستگاه نصب هستند؛ دابریا برای آن‌ها کد و شناسه مستقل می‌سازد.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF738791), height: 1.5)),
                  for (final item in subs)
                    CheckboxListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      value: selectedSubs.contains(item['key'].toString()),
                      onChanged: (value) => setDialogState(() {
                        final key = item['key'].toString();
                        if (value == true) { selectedSubs.add(key); } else { selectedSubs.remove(key); }
                      }),
                      title: Text(item['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([
                         item['englishName'].toString(),
                         'کد نوع: ${item['assetTypeCode']}',
                         item['maintenancePackageAvailable'] == true
                             ? 'بسته PM و بازرسی مرجع موجود است'
                             : 'بسته PM اختصاصی هنوز تعریف نشده',
                       ].join(' • ')),
                    ),
                  const Divider(),
                  const Text('۲) قطعات و مواد BOM', style: TextStyle(fontWeight: FontWeight.w900)),
                  const Text('قلم‌ها گروهی ثبت می‌شوند. مقدار نصب‌شده، شماره OEM و دوره تعویض نامعلوم خالی و «نیازمند تأیید» می‌مانند؛ مقدار نصب‌شده با حداقل موجودی انبار متفاوت است.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF738791), height: 1.5)),
                  for (final item in bom)
                    CheckboxListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      value: selectedBom.contains(item['key'].toString()),
                      onChanged: (value) => setDialogState(() {
                        final key = item['key'].toString();
                        if (value == true) { selectedBom.add(key); } else { selectedBom.remove(key); }
                      }),
                      title: Text(item['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${item['englishName']} • واحد: ${item['unit']} • مقدار نصب‌شده: نامشخص'),
                    ),
                ]),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
                FilledButton.icon(
                  onPressed: selectedSubs.isEmpty && selectedBom.isEmpty ? null : () => Navigator.pop(dialogContext, {
                    'subassemblyKeys': selectedSubs.toList(), 'bomItemCodes': selectedBom.toList(),
                  }),
                  icon: const Icon(Icons.playlist_add_check), label: const Text('تأیید و ثبت گروهی'),
                ),
              ],
            ),
          ),
        ),
      );
      if (selection == null || !mounted) return;
      final result = await api.applyAssetEngineeringProposal(
        asset['id'].toString(),
        expectedParentVersion: (proposal['parentVersion'] as num).toInt(),
        confirmedSubassemblyKeys: (selection['subassemblyKeys'] as List).cast<String>(),
        bomItemCodes: (selection['bomItemCodes'] as List).cast<String>(),
      );
      var motorPlansCreated = 0;
      var motorFormsCreated = 0;
      final maintenanceWarnings = <String>[];
      final selectedChildren =
          (result['selectedSubassemblies'] as List? ?? const [])
              .map((x) => Map<String, dynamic>.from(x as Map));
      for (final child in selectedChildren) {
        if (child['assetTypeCode'] != 'ELECTRIC-MOTOR') continue;
        try {
          final package = await api.installStandardMaintenanceForAsset(
            child['id'].toString(),
          );
          motorPlansCreated += (package['plansCreated'] as num?)?.toInt() ?? 0;
          motorFormsCreated += (package['formsCreated'] as num?)?.toInt() ?? 0;
        } catch (error) {
          maintenanceWarnings.add(_errorText(error));
        }
      }
      await _load();
      if (!mounted) return;
      final childCount = (result['createdSubassemblies'] as List? ?? const []).length;
      final bomCount = (result['createdBomItems'] as List? ?? const []).length;
      final skipped = (result['skippedExisting'] as num?)?.toInt() ?? 0;
      var message = '$childCount زیرتجهیز و $bomCount قلم BOM ثبت شد؛ $skipped مورد تکراری ایجاد نشد.';
      if (motorPlansCreated > 0 || motorFormsCreated > 0) {
        message += ' برای الکتروموتور $motorPlansCreated برنامه PM و $motorFormsCreated فرم بازرسی مرجع متصل شد؛ تولید خودکار دستورکار خاموش است و تناوب نیازمند تأیید مسئول فنی است.';
      }
      if (maintenanceWarnings.isNotEmpty) {
        message += ' نصب بسته PM الکتروموتور کامل نشد: ${maintenanceWarnings.join('؛ ')}';
      }
      _message(message);
    } catch (error) {
      _message('تولید/ثبت ساختار مهندسی انجام نشد: ' + _errorText(error));
    }
  }

  Future<void> _editBomItem({Map<String, dynamic>? item}) async {
    final api = _api;
    final assetId = _selectedAssetId;
    if (api == null || assetId == null) return;
    final code = TextEditingController(text: item?['itemCode']?.toString() ?? '');
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final maker = TextEditingController(text: item?['manufacturer']?.toString() ?? '');
    final partNo = TextEditingController(text: item?['manufacturerPartNumber']?.toString() ?? '');
    final quantity = TextEditingController(text: item?['quantity']?.toString() ?? '');
    final unit = TextEditingController(text: item?['unit']?.toString() ?? 'عدد');
    final notes = TextEditingController(text: item?['notes']?.toString() ?? '');
    var critical = item?['isCriticalSpare'] == true;

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text(item == null ? 'افزودن قطعه به BOM' : 'ویرایش قطعه BOM'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(child: Column(children: [
                TextField(controller: code, enabled: item == null,
                    decoration: const InputDecoration(labelText: 'کد قطعه / Part No *')),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'نام قطعه *')),
                TextField(controller: maker, decoration: const InputDecoration(labelText: 'سازنده')),
                TextField(controller: partNo, decoration: const InputDecoration(labelText: 'شماره فنی سازنده')),
                Row(children: [
                  Expanded(child: TextField(controller: quantity,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: item == null ? 'مقدار نصب‌شده *' : 'مقدار نصب‌شده (اختیاری)',
                        helperText: item != null ? 'خالی بماند = هنوز تأیید نشده' : null,
                      ))),
                  const SizedBox(width: 9),
                  Expanded(child: TextField(controller: unit,
                      decoration: const InputDecoration(labelText: 'واحد *'))),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: critical,
                  onChanged: (value) => setDialogState(() => critical = value),
                  title: const Text('قطعه یدکی بحرانی'),
                ),
                TextField(controller: notes, minLines: 2, maxLines: 4,
                    decoration: const InputDecoration(labelText: 'توضیحات / محل نصب')),
              ])),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('انصراف')),
              FilledButton(
                onPressed: () {
                  final quantityText = quantity.text.trim().replaceAll(',', '.');
                  final qty = quantityText.isEmpty ? null : double.tryParse(quantityText);
                  if (code.text.trim().isEmpty || name.text.trim().isEmpty ||
                      (quantityText.isEmpty && item == null) ||
                      (quantityText.isNotEmpty && (qty == null || qty <= 0)) ||
                      unit.text.trim().isEmpty) return;
                  Navigator.pop(dialogContext, {
                    'itemCode': code.text.trim(),
                    'name': name.text.trim(),
                    'manufacturer': maker.text.trim().isEmpty ? null : maker.text.trim(),
                    'manufacturerPartNumber': partNo.text.trim().isEmpty ? null : partNo.text.trim(),
                    'quantity': qty,
                    'unit': unit.text.trim(),
                    'isCriticalSpare': critical,
                    'notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
                  });
                },
                child: const Text('ذخیره'),
              ),
            ],
          ),
        ),
      ),
    );
    for (final controller in [code, name, maker, partNo, quantity, unit, notes]) {
      controller.dispose();
    }
    if (body == null || !mounted) return;
    setState(() => _bomLoading = true);
    try {
      if (item == null) {
        await api.createAssetBomItem(assetId, body);
      } else {
        await api.updateAssetBomItem(assetId, item['id'].toString(),
            {...body, 'expectedVersion': item['version']});
      }
      await _loadBom();
      _message(item == null ? 'قطعه به BOM تجهیز اضافه شد.' : 'قطعه به‌روزرسانی شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _bomLoading = false);
    }
  }

  Future<void> _deleteBomItem(Map<String, dynamic> item) async {
    final api = _api;
    final assetId = _selectedAssetId;
    if (api == null || assetId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف قلم BOM'),
        content: Text('قطعه «${item['name']}» از BOM این تجهیز حذف شود؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await api.deleteAssetBomItem(assetId, item['id'].toString(), (item['version'] as num).toInt());
      await _loadBom();
    } catch (error) {
      _message(_errorText(error));
    }
  }

  Widget _bomRow(Map<String, dynamic> item) {
    final quantity = item['quantity'];
    final quantityLabel = quantity == null
        ? 'مقدار نصب‌شده: نیازمند تأیید'
        : 'مقدار نصب‌شده: ${quantity.toString()} ${item['unit']}';
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(children: [
          Icon(item['isCriticalSpare'] == true ? Icons.warning_amber_rounded : Icons.settings_outlined,
              color: item['isCriticalSpare'] == true ? const Color(0xFFB36B25) : const Color(0xFF607D8B)),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('${item['itemCode']}  •  $quantityLabel',
                style: const TextStyle(fontSize: 10, color: Color(0xFF758A93))),
            if ((item['usageLocation'] ?? '').toString().isNotEmpty)
              Text('محل مصرف: ${item['usageLocation']}', style: const TextStyle(fontSize: 10)),
            if ((item['replacementCondition'] ?? '').toString().isNotEmpty)
              Text('شرط تعویض: ${item['replacementCondition']}', style: const TextStyle(fontSize: 10)),
            Text(
              'وضعیت فنی: ${item['verificationStatus'] == 'NeedsReview' ? 'نیازمند تأیید' : item['verificationStatus']} • اهمیت: ${item['importance']}',
              style: const TextStyle(fontSize: 10, color: Color(0xFF758A93)),
            ),
            if ((item['inventoryItemCode'] ?? '').toString().isEmpty)
              const Text('اتصال به قلم انبار: برقرار نشده', style: TextStyle(fontSize: 10, color: Color(0xFF9A6B31))),
          ])),
          IconButton(onPressed: () => _editBomItem(item: item), icon: const Icon(Icons.edit_outlined)),
          IconButton(onPressed: () => _deleteBomItem(item), icon: const Icon(Icons.delete_outline, color: Colors.redAccent)),
        ]),
      ),
    );
  }

  Widget _detailsPane() {
    final asset = _selectedAsset;
    if (asset == null) return const Center(child: Text('برای مشاهده اطلاعات، یک تجهیز را انتخاب کنید.'));
    final children = _childrenOf(asset);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('تجهیز انتخاب‌شده', style: TextStyle(fontSize: 11, color: Color(0xFF607D8B))),
            const SizedBox(height: 5),
            Text(asset['name']?.toString() ?? '', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            Text('کد: ${asset['code']}  •  تگ: ${asset['tagNumber'] ?? '-'}'),
            const SizedBox(height: 8),
            Wrap(spacing: 7, children: [
              Chip(label: Text('زیرتجهیزات: ${_descendantCount(asset)}')),
              Chip(label: Text('قطعات BOM: ${_bom.length}')),
            ]),
            Wrap(spacing: 8, runSpacing: 7, children: [
              FilledButton.icon(
                onPressed: _generateEngineeringProposal,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('تولید خودکار ساختار و BOM'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openRegistry(parentAssetId: asset['id'].toString()),
                icon: const Icon(Icons.add_box_outlined), label: const Text('افزودن زیرتجهیز دستی')),
              OutlinedButton.icon(
                onPressed: () => _openRegistry(),
                icon: const Icon(Icons.add_circle_outline), label: const Text('تجهیز مستقل'),
              ),
            ]),
          ]),
        )),
        const SizedBox(height: 10),
        Card(child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('زیرتجهیزات واقعی', style: TextStyle(fontWeight: FontWeight.w900)),
            const Text('هر زیرتجهیز یک دارایی مستقل با شناسنامه و تاریخچه خودش است.',
                style: TextStyle(fontSize: 10, color: Color(0xFF738791))),
            if (children.isEmpty) const Padding(
              padding: EdgeInsets.all(10), child: Text('زیرتجهیزی ثبت نشده است.'),
            ) else for (final child in children)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.subdirectory_arrow_left),
                title: Text(child['name'].toString()),
                subtitle: Text('کد: ${child['code']}'),
                onTap: () => _select(child),
              ),
          ]),
        )),
        const SizedBox(height: 10),
        Card(child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('BOM — فهرست قطعات و مواد', style: TextStyle(fontWeight: FontWeight.w900))),
              IconButton(onPressed: _bomLoading ? null : () => _editBomItem(), icon: const Icon(Icons.add_circle_outline)),
            ]),
            const Text('قطعات مصرفی و یدکی از زیرتجهیزات مستقل جدا هستند؛ شماره OEM و مقدار نصب‌شده ممکن است تا بررسی پلاک یا کاتالوگ نامشخص بمانند.',
                style: TextStyle(fontSize: 10, color: Color(0xFF738791), height: 1.5)),
            const SizedBox(height: 7),
            if (_bomLoading) const LinearProgressIndicator()
            else if (_bom.isEmpty) const Padding(
              padding: EdgeInsets.all(10), child: Text('هنوز قطعه‌ای در BOM ثبت نشده است.'),
            ) else for (final item in _bom) _bomRow(item),
            Align(alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(onPressed: _bomLoading ? null : () => _editBomItem(),
                  icon: const Icon(Icons.add), label: const Text('افزودن قطعه یا مصرفی'))),
          ]),
        )),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      appBar: AppBar(
        title: const Text('درخت تجهیزات و BOM'),
        actions: [
          IconButton(onPressed: () => _openRegistry(), icon: const Icon(Icons.add_box_outlined), tooltip: 'افزودن تجهیز'),
          IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded), tooltip: 'بازخوانی'),
        ],
      ),
      body: SafeArea(
        child: _error != null && _assets.isEmpty
            ? Center(child: Text(_error!))
            : _loading && _assets.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : LayoutBuilder(builder: (context, constraints) {
                    final treePane = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Padding(padding: EdgeInsets.fromLTRB(13, 13, 13, 5),
                          child: Text('ساختار Parent / Child', style: TextStyle(fontWeight: FontWeight.w900))),
                      const Padding(padding: EdgeInsets.symmetric(horizontal: 13),
                          child: Text('ساختار واقعی زیرمجموعه‌های کارخانه', style: TextStyle(fontSize: 10, color: Color(0xFF738791)))),
                      if (_loading) const LinearProgressIndicator(),
                      Expanded(child: _assets.isEmpty
                          ? const Center(child: Text('هنوز تجهیزی ثبت نشده است.'))
                          : PageStorage(
                              bucket: _pageStorage,
                              child: ListView(
                                padding: const EdgeInsets.all(10),
                                children: _roots().map((x) => _treeNode(x, 0, <String>{})).toList(),
                              ),
                            )),
                    ]);
                    return constraints.maxWidth >= 900
                        ? Row(children: [
                            SizedBox(width: constraints.maxWidth * .38, child: treePane),
                            const VerticalDivider(width: 1),
                            Expanded(child: _detailsPane()),
                          ])
                        : Column(children: [
                            Expanded(flex: 5, child: treePane),
                            const Divider(height: 1),
                            Expanded(flex: 6, child: _detailsPane()),
                          ]);
                  }),
      ),
    ),
  );
}
