import 'package:material_ui/material_ui.dart';

import 'access_management_page.dart';
import 'api_client.dart';
import 'asset_registry_page.dart';
import 'equipment_structure_page.dart';
import 'work_orders_page.dart';

class OnboardingGuidePage extends StatefulWidget {
  const OnboardingGuidePage({super.key});

  @override
  State<OnboardingGuidePage> createState() => _OnboardingGuidePageState();
}

class _OnboardingGuidePageState extends State<OnboardingGuidePage> {
  static const _steps = <String, _StepInfo>{
    'welcome': _StepInfo('آشنایی با DABERIA', 'مسیر کار از ثبت کارخانه و تجهیزات واقعی شروع می‌شود. سپس برای هر تجهیز، برنامه‌های پیشنهادی همان نوع را بررسی و انتخاب می‌کنید.', Icons.waving_hand_outlined),
    'site': _StepInfo('تعریف سایت و کارخانه', 'سایت و مکان‌های عملکردی را مطابق ساختار واقعی محل خود ثبت کنید.', Icons.factory_outlined),
    'assets': _StepInfo('ثبت تجهیزات واقعی', 'شناسنامه تجهیز را با کد، تگ، سازنده، مدل و شماره سریال بسازید.', Icons.precision_manufacturing_outlined),
    'structure': _StepInfo('درخت تجهیزات و BOM', 'زیرتجهیزات را به تجهیز مادر وصل کنید و قطعات یدکی را در BOM مستقل همان تجهیز وارد کنید.', Icons.account_tree_outlined),
    'maintenance': _StepInfo('برنامه نگهداری تجهیز', 'از پرونده یک تجهیز، PMهای مرجع را ببینید؛ همه یا فقط موارد انتخابی را بارگذاری و بعد ویرایش کنید.', Icons.event_repeat_outlined),
    'inspection': _StepInfo('بازرسی و ثبت نتایج', 'قالب بازرسی مرتبط با همان تجهیز را انتخاب و بعد از اجرای واقعی، نتیجه را ثبت کنید.', Icons.fact_check_outlined),
    'overhaul': _StepInfo('گردش‌کار اورهال', 'اورهال یک کار روی تجهیز مشخص است؛ دامنه، قطعات و منابع همان پروژه را تعریف کنید.', Icons.handyman_outlined),
    'work-orders': _StepInfo('صدور و ارجاع دستورکار', 'دستورکار را به مسئول اجرا ارجاع دهید و برگه میدانی را چاپ کنید.', Icons.assignment_outlined),
    'access': _StepInfo('کاربران و دسترسی', 'اعضا را دعوت و نقش‌های متناسب با مسئولیتشان را تعیین کنید.', Icons.admin_panel_settings_outlined),
  };

  PreventiveMaintenanceApiClient? _api;
  Set<String> _required = {'welcome'};
  Set<String> _completed = {};
  Map<String, dynamic> _counts = {};
  bool _canManagePolicy = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _incomplete => _required.any((step) => !_completed.contains(step));

  @override
  void initState() {
    super.initState();
    _api = DemoApiSession.client;
    _load();
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    setState(() { _loading = true; _error = null; });
    try {
      final setup = await api.getOnboardingSetup();
      if (!mounted) return;
      setState(() {
        _required = (setup['requiredSteps'] as List? ?? const ['welcome'])
            .map((value) => value.toString()).where(_steps.containsKey).toSet();
        _completed = (setup['completedSteps'] as List? ?? const [])
            .map((value) => value.toString()).toSet();
        _counts = Map<String, dynamic>.from(setup['counts'] as Map? ?? const {});
        _canManagePolicy = setup['canManagePolicy'] == true;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _errorText(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _errorText(Object error) => error is ApiException ? error.message : error.toString();

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _markWelcome() async {
    final api = _api;
    if (api == null) return;
    setState(() => _saving = true);
    try {
      await api.saveOnboardingProgress({..._completed, 'welcome'}.toList());
      await _load();
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _savePolicy() async {
    final api = _api;
    if (api == null) return;
    setState(() => _saving = true);
    try {
      final result = await api.saveOnboardingPolicy(_required.toList()..sort());
      setState(() => _required = (result['requiredSteps'] as List? ?? const []).map((x) => x.toString()).toSet());
      await _load();
      _message('مراحل اجباری سازمان ذخیره شد.');
    } catch (error) {
      _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openStep(String id) async {
    if (id == 'welcome') {
      await _markWelcome();
      return;
    }
    final Widget? page = switch (id) {
      'site' || 'assets' || 'maintenance' || 'inspection' => const AssetRegistryPage(),
      'structure' => const EquipmentStructurePage(),
      'overhaul' => const WorkOrdersPage(typeFilter: 'overhaul'),
      'work-orders' => const WorkOrdersPage(),
      'access' => const AccessManagementPage(),
      _ => null,
    };
    if (page == null) return;
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _load();
  }

  String? _countLabel(String id) {
    final value = switch (id) {
      'site' => _counts['siteCount'],
      'assets' => _counts['assetCount'],
      'structure' => _counts['childAssetCount'] ?? _counts['bomItemCount'],
      'maintenance' => _counts['planCount'],
      'inspection' => _counts['inspectionCount'],
      'overhaul' => _counts['overhaulCount'],
      'work-orders' => _counts['workOrderCount'],
      'access' => _counts['memberCount'],
      _ => null,
    };
    return value == null ? null : 'ثبت‌شده در سازمان: $value';
  }

  Widget _stepCard(String id) {
    final info = _steps[id]!;
    final complete = _completed.contains(id);
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: complete ? const Color(0xFFE6F4ED) : const Color(0xFFEAF1F5),
              child: Icon(complete ? Icons.check_rounded : info.icon,
                  color: complete ? const Color(0xFF2C805B) : const Color(0xFF176D70)),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    Text(info.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (_required.contains(id)) const Chip(label: Text('اجباری'), visualDensity: VisualDensity.compact),
                    if (complete) const Chip(label: Text('تکمیل شد'), visualDensity: VisualDensity.compact),
                  ]),
                  const SizedBox(height: 5),
                  Text(info.description, style: const TextStyle(fontSize: 11, height: 1.65, color: Color(0xFF637983))),
                  if (_countLabel(id) != null) Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(_countLabel(id)!, style: const TextStyle(fontSize: 10, color: Color(0xFF39736D))),
                  ),
                  const SizedBox(height: 7),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : () => _openStep(id),
                    icon: Icon(id == 'welcome' ? Icons.play_arrow_rounded : Icons.arrow_forward_rounded),
                    label: Text(id == 'welcome' ? (complete ? 'مرور دوباره' : 'شروع آموزش') : (complete ? 'مشاهده بخش' : 'رفتن به این مرحله')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _policyPanel() => Card(
    color: const Color(0xFFF7FAFB),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('مراحل اجباری برای اعضای سازمان', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          const Text('مدیر سازمان تعیین می‌کند کدام بخش‌ها پیش از ورود به داشبورد باید تکمیل شوند. پیشرفت هر مرحله برای هر کاربر جداگانه ذخیره می‌شود.', style: TextStyle(fontSize: 11, height: 1.6)),
          for (final entry in _steps.entries)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: _required.contains(entry.key),
              title: Text(entry.value.title, style: const TextStyle(fontSize: 12)),
              onChanged: _saving ? null : (value) => setState(() {
                if (value == true) { _required.add(entry.key); } else { _required.remove(entry.key); }
              }),
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(onPressed: _saving ? null : _savePolicy, child: const Text('ذخیره الزامات سازمان')),
          ),
        ],
      ),
    ),
  );

  void _finish() {
    if (_incomplete) {
      _message('ابتدا تمام مراحل اجباری سازمان را تکمیل کنید.');
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_incomplete,
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F6F8),
        appBar: AppBar(
          title: const Text('راهنمای شروع و راه‌اندازی'),
          automaticallyImplyLeading: !_incomplete,
          actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))],
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF0B5961), Color(0xFF16877F)], begin: Alignment.topRight, end: Alignment.bottomLeft),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('به DABERIA خوش آمدید', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        const Text('برنامه را مرحله‌به‌مرحله راه‌اندازی کنید. کتابخانه‌های PM و بازرسی در شروع به شما تحمیل نمی‌شوند؛ فقط هنگام تعریف تجهیز واقعی، پیشنهادهای مرتبط همان تجهیز نمایش داده می‌شوند.', style: TextStyle(color: Colors.white, height: 1.7)),
                        const SizedBox(height: 14),
                        Text('${_completed.intersection(_required).length} از ${_required.length} مرحله اجباری تکمیل شده', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: _required.isEmpty ? 1 : _completed.intersection(_required).length / _required.length,
                            backgroundColor: Colors.white24,
                            valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        ),
                      ]),
                    ),
                    if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: Colors.red))),
                    const SizedBox(height: 16),
                    const Text('مراحل راه‌اندازی', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 9),
                    for (final id in _steps.keys)
                      if (_required.contains(id) || id == 'welcome') _stepCard(id),
                    if (_canManagePolicy) ...[
                      const SizedBox(height: 16),
                      _policyPanel(),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(height: 50, child: FilledButton.icon(
                      onPressed: _saving || _loading ? null : _finish,
                      icon: const Icon(Icons.dashboard_outlined),
                      label: Text(_incomplete ? 'ابتدا مراحل اجباری را تکمیل کنید' : 'ورود به داشبورد'),
                    )),
                  ],
                ),
        ),
      ),
    ),
  );
}

class _StepInfo {
  const _StepInfo(this.title, this.description, this.icon);
  final String title;
  final String description;
  final IconData icon;
}
