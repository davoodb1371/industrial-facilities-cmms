import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'session_required_panel.dart';

class ReferencePlantPage extends StatefulWidget {
  const ReferencePlantPage({super.key});

  @override
  State<ReferencePlantPage> createState() => _ReferencePlantPageState();
}

class _ReferencePlantPageState extends State<ReferencePlantPage> {
  PreventiveMaintenanceApiClient? _api;
  List<Map<String, dynamic>> _sites = [];
  String? _siteId;
  final Set<String> _selectedFamilies =
      _familyCatalog.map((item) => item.code).toSet();
  bool _includePlans = true;
  bool _includeForms = true;
  bool _loading = false;
  bool _connected = false;
  Map<String, dynamic>? _lastResult;
  String? _error;

  static const _familyCatalog = <_FamilyChoice>[
    _FamilyChoice('ELEC', 'برق و توزیع انرژی', 'ترانس، MV/LV، MCC، UPS، باتری و بانک خازنی', Icons.electrical_services_rounded),
    _FamilyChoice('GEN', 'تولید برق اضطراری', 'دیزل‌ژنراتور، ATS و مخزن سوخت', Icons.bolt_rounded),
    _FamilyChoice('ROT', 'تجهیزات دوار', 'پمپ، موتور، گیربکس، فن و بلوئر', Icons.settings_rounded),
    _FamilyChoice('AIR', 'هوای فشرده', 'کمپرسور، درایر، رسیور و فیلتر', Icons.air_rounded),
    _FamilyChoice('BOI', 'بخار و حرارت', 'دیگ، مشعل، پمپ تغذیه، سختی‌گیر و کندانس', Icons.water_drop_rounded),
    _FamilyChoice('HVAC', 'سرمایش و تهویه', 'چیلر، برج خنک‌کن، هواساز، فن‌کویل و اگزاست', Icons.ac_unit_rounded),
    _FamilyChoice('FLU', 'تجهیزات سیالات و تحت فشار', 'مبدل، مخزن، شیر اطمینان، شیر کنترلی و لوله', Icons.opacity_rounded),
    _FamilyChoice('WTR', 'آب و فاضلاب', 'RO، مخازن، تزریق شیمیایی و تصفیه پساب', Icons.water_rounded),
    _FamilyChoice('INS', 'ابزار دقیق و کنترل', 'PLC، ترانسمیتر، فلومتر، لوپ و دتکتور گاز', Icons.sensors_rounded),
    _FamilyChoice('FIR', 'آتش‌نشانی و حفاظت', 'پمپ آتش، اعلام حریق، اسپرینکلر و خاموش‌کننده', Icons.local_fire_department_rounded),
    _FamilyChoice('LFT', 'بالابری و جابه‌جایی', 'جرثقیل سقفی، بالابر و آسانسور صنعتی', Icons.precision_manufacturing_rounded),
    _FamilyChoice('CIV', 'ابنیه و زیرساخت', 'درب صنعتی، روشنایی، زهکشی و شبکه ارت', Icons.foundation_rounded),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
  }

  Future<void> _restore() async {
    if (mounted) setState(() => _loading = true);
    try {
      await DemoApiSession.restoreSession();
      if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
      final api = DemoApiSession.client;
      setState(() => _api = api);
      await _loadSites();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSites() async {
    final api = _api;
    if (api == null) return;
    final sites = await api.listSites();
    if (!mounted) return;
    setState(() {
      _sites = sites;
      _connected = true;
      _siteId = sites.isEmpty ? null : sites.first['id'].toString();
      _error = null;
    });
  }

  Future<void> _install() async {
    final api = _api;
    final siteId = _siteId;
    if (api == null || siteId == null) return;
    if (_selectedFamilies.isEmpty) {
      setState(() => _error = 'حداقل یک خانواده تجهیز را انتخاب کن.');
      return;
    }

    final summary =
        'برای سایت انتخاب‌شده، تجهیزات خانواده‌های انتخابی به همراه ' +
        (_includePlans ? 'برنامه‌های نگهداری' : 'بدون برنامه نگهداری') +
        ' و ' +
        (_includeForms ? 'فرم‌های آماده' : 'بدون فرم آماده') +
        ' ثبت می‌شوند. اطلاعات موجود حذف یا بازنویسی نمی‌شود. برنامه‌های جدید تا زمان تأیید فنی، دستورکار را خودکار تولید نمی‌کنند.';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('نصب بسته کارخانه مرجع'),
          content: Text(summary),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('تأیید و نصب'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _loading = true;
      _error = null;
      _lastResult = null;
    });
    try {
      final result = await api.installReferencePlant(
        siteId: siteId,
        familyCodes: _selectedFamilies.toList()..sort(),
        includeMaintenancePlans: _includePlans,
        includeForms: _includeForms,
      );
      if (!mounted) return;
      setState(() => _lastResult = result);
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _friendlyError(Object error) {
    if (error is ApiException && error.statusCode == 401) {
      return 'نشست سازمانی معتبر نیست؛ از صفحه اصلی برنامه دوباره وارد حساب سازمانی شوید.';
    }
    if (error is ApiException && error.statusCode == 403) {
      return 'برای نصب کارخانه مرجع، نقش مدیر مستأجر یا مدیر دارایی لازم است.';
    }
    return error.toString();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF111722),
          appBar: AppBar(
            title: const Text('راه‌اندازی کارخانه مرجع'),
            backgroundColor: const Color(0xFF1B2533),
            actions: [
              IconButton(
                tooltip: 'بازخوانی سایت‌ها',
                onPressed: _loading || !_connected ? null : _loadSites,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1050),
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    _hero(),
                    const SizedBox(height: 16),
                    if (!_connected) _connectionCard(),
                    if (_connected) ...[
                      _siteCard(),
                      const SizedBox(height: 14),
                      _familyCard(),
                      const SizedBox(height: 14),
                      _optionsCard(),
                      const SizedBox(height: 14),
                      _warningCard(),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        _messageCard(_error!, isError: true),
                      ],
                      if (_sites.isEmpty) ...[
                        const SizedBox(height: 12),
                        _messageCard('در این حساب سایتی ثبت نشده است؛ ابتدا یک سایت بساز.', isError: true),
                      ],
                      if (_lastResult != null) ...[
                        const SizedBox(height: 14),
                        _resultCard(_lastResult!),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: _loading || _sites.isEmpty ? null : _install,
                          icon: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.factory_rounded),
                          label: Text(_loading ? 'در حال ثبت اطلاعات...' : 'نصب تجهیزات و برنامه‌های کارخانه مرجع'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF4AD6C8),
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _hero() => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF344A7D), Color(0xFF4AD6C8)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.factory_rounded, color: Colors.white, size: 28),
                SizedBox(width: 10),
                Text(
                  'بسته مرجع تأسیسات یک کارخانه صنعتی',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17),
                ),
              ],
            ),
            SizedBox(height: 10),
            Text(
              'بانک اولیه تجهیزات، مکان‌های عملکردی، دوره‌های بازرسی و نگهداری، فرم‌های فارسی و پرونده اورهال را به سایت اضافه می‌کند. هر خانواده را می‌توان جداگانه انتخاب کرد.',
              style: TextStyle(color: Color(0xFFDCEEEF), height: 1.8, fontSize: 12),
            ),
          ],
        ),
      );

  Widget _connectionCard() => SessionRequiredPanel(
        loading: _loading,
        onRetry: _restore,
        title: 'نشست سازمانی برای نصب بسته مرجع در دسترس نیست',
      );

  Widget _siteCard() => Card(
        color: const Color(0xFF202B3B),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('۱. انتخاب کارخانه/سایت مقصد', style: TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              if (_sites.isEmpty)
                const Text('هنوز سایتی در این حساب ثبت نشده است.')
              else
                DropdownButtonFormField<String>(
                  initialValue: _siteId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'سایت مقصد'),
                  items: _sites.map((site) => DropdownMenuItem<String>(
                    value: site['id'].toString(),
                    child: Text(site['code'].toString() + ' — ' + site['name'].toString()),
                  )).toList(),
                  onChanged: _loading ? null : (value) => setState(() => _siteId = value),
                ),
            ],
          ),
        ),
      );

  Widget _familyCard() => Card(
        color: const Color(0xFF202B3B),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('۲. انتخاب خانواده‌های تجهیز', style: TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              const Text('هر کدام از بخش‌های کارخانه را جداگانه می‌توانی اضافه کنی.', style: TextStyle(color: Color(0xFFAAB8CB), fontSize: 11)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _loading ? null : () => setState(() => _selectedFamilies.addAll(_familyCatalog.map((x) => x.code))),
                    child: const Text('انتخاب همه'),
                  ),
                  OutlinedButton(
                    onPressed: _loading ? null : () => setState(() => _selectedFamilies.clear()),
                    child: const Text('پاک‌کردن انتخاب‌ها'),
                  ),
                ],
              ),
              const Divider(height: 22),
              ..._familyCatalog.map((family) {
                final selected = _selectedFamilies.contains(family.code);
                return CheckboxListTile(
                  value: selected,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: _loading
                      ? null
                      : (value) => setState(() {
                            if (value == true) {
                              _selectedFamilies.add(family.code);
                            } else {
                              _selectedFamilies.remove(family.code);
                            }
                          }),
                  secondary: CircleAvatar(
                    backgroundColor: const Color(0xFF2D3C55),
                    child: Icon(family.icon, color: const Color(0xFF6F91FF), size: 20),
                  ),
                  title: Text(family.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(family.description),
                );
              }),
            ],
          ),
        ),
      );

  Widget _optionsCard() => Card(
        color: const Color(0xFF202B3B),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('۳. محتوای همراه', style: TextStyle(fontWeight: FontWeight.w900)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _includePlans,
                onChanged: _loading ? null : (value) => setState(() => _includePlans = value),
                title: const Text('برنامه‌های نگهداری و بازرسی'),
                subtitle: const Text('روزانه برای تجهیزات منتخب، ماهانه، فصلی، شش‌ماهه، سالانه و بازنگری اورهال'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _includeForms,
                onChanged: _loading ? null : (value) => setState(() => _includeForms = value),
                title: const Text('فرم‌ها و چک‌لیست‌های آماده'),
                subtitle: const Text('بازدید اپراتوری، PM، بازرسی قانونی، کالیبراسیون، LOTO، خرابی و اورهال'),
              ),
            ],
          ),
        ),
      );

  Widget _warningCard() => const Card(
        color: const Color(0xFF3B321F),
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: Color(0xFFE6A34A)),
                  SizedBox(width: 8),
                  Text('نکته مهم قبل از نصب', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF77551E))),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'این‌ها دارایی‌های نمونه هستند، نه شناسنامه تجهیزات واقعی شما. شماره پلاک، مدل، سازنده، سریال، ظرفیت و حدود مجاز باید از روی تجهیز و مدارک اصلی تکمیل شود. برنامه‌ها با تولید خودکار دستورکار خاموش ثبت می‌شوند؛ تناوب هر تجهیز باید با OEM، ریسک، ساعت کارکرد و مقررات جاری تطبیق و توسط مسئول فنی تأیید شود. بازرسی قانونی دیگ، مخزن، برق و بالابر از PM داخلی جداست.',
                style: TextStyle(color: Color(0xFFE6CFA6), fontSize: 11, height: 1.8),
              ),
            ],
          ),
        ),
      );

  Widget _resultCard(Map<String, dynamic> result) => Card(
        color: const Color(0xFF202B3B),
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF26845E)),
                  SizedBox(width: 8),
                  Text('نتیجه نصب بسته مرجع', style: TextStyle(fontWeight: FontWeight.w900)),
                ],
              ),
              const SizedBox(height: 12),
              _countRow('خانواده جدید', result['familiesCreated']),
              _countRow('نوع تجهیز جدید', result['typesCreated']),
              _countRow('مکان عملکردی جدید', result['locationsCreated']),
              _countRow('تجهیز ثبت‌شده', result['assetsCreated']),
              _countRow('برنامه نگهداری ساخته‌شده', result['plansCreated']),
              _countRow('فرم آماده منتشرشده', result['formsCreated']),
              _countRow('موارد از قبل موجود/ردشده', result['skippedExisting']),
              const SizedBox(height: 8),
              Text(
                result['activationNote']?.toString() ?? '',
                style: const TextStyle(color: Color(0xFF657D86), fontSize: 11, height: 1.7),
              ),
            ],
          ),
        ),
      );

  Widget _countRow(String label, Object? value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(color: Color(0xFFB8C2D3), fontSize: 12))),
            Text((value ?? 0).toString(), style: const TextStyle(fontWeight: FontWeight.w900)),
          ],
        ),
      );

  Widget _messageCard(String message, {required bool isError}) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isError ? const Color(0xFF422B2B) : const Color(0xFF203B33),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(message, style: TextStyle(color: isError ? const Color(0xFFF07870) : const Color(0xFF72C9A6))),
      );
}

class _FamilyChoice {
  const _FamilyChoice(this.code, this.title, this.description, this.icon);
  final String code;
  final String title;
  final String description;
  final IconData icon;
}
