import 'package:material_ui/material_ui.dart';

import 'api_client.dart';

class OnboardingSettingsPage extends StatefulWidget {
  const OnboardingSettingsPage({super.key});

  @override
  State<OnboardingSettingsPage> createState() => _OnboardingSettingsPageState();
}

class _OnboardingSettingsPageState extends State<OnboardingSettingsPage> {
  List<Map<String, dynamic>> _steps = [];
  Set<String> _required = {};
  bool _loading = false;
  bool _saving = false;
  String? _error;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (DemoApiSession.bearerToken.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await DemoApiSession.client.getOnboardingSetup();
      final steps = (result['supportedSteps'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      final required = (result['requiredSteps'] as List? ?? const [])
          .map((item) => item.toString())
          .toSet()
        ..add('workflowGuide');
      if (!mounted) return;
      setState(() {
        _steps = steps;
        _required = required;
        _loaded = true;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _friendlyError(Object error) {
    if (error is ApiException && error.statusCode == 403) {
      return 'تنظیم مراحل اجباری فقط برای مدیر سازمان مجاز است.';
    }
    if (error is ApiException && error.statusCode == 401) {
      return 'نشست ورود منقضی شده است؛ دوباره وارد شوید.';
    }
    return error.toString();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      _required.add('workflowGuide');
      final orderedRequired = _steps
          .map((step) => step['id'].toString())
          .where(_required.contains)
          .toList(growable: false);
      final result = await DemoApiSession.client.saveOnboardingSettings(
        orderedRequired,
      );
      if (!mounted) return;
      setState(() {
        _steps = (result['supportedSteps'] as List? ?? const [])
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        _required = (result['requiredSteps'] as List? ?? const [])
            .map((item) => item.toString())
            .toSet();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مراحل اجباری سازمان ذخیره شد.')),
      );
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF111722),
          appBar: AppBar(
            title: const Text('تنظیم مراحل اجباری ورود اولیه'),
            backgroundColor: const Color(0xFF1B2533),
            actions: [
              IconButton(
                tooltip: 'بازخوانی تنظیمات',
                onPressed: _loading || _saving ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 850),
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(19),
                      decoration: BoxDecoration(
                        color: const Color(0xFF202B3B),
                        border: Border.all(color: const Color(0xFF3D4B62)),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'شما تعیین می‌کنید کاربر قبل از ورود به داشبورد چه کارهایی را انجام دهد.',
                            style: TextStyle(
                              color: Color(0xFFF2F5FB),
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              height: 1.6,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'دابریا ۱۱ گام راه‌اندازی دارد. راهنمای آشنایی همیشه اجباری و اولین گام است؛ از ۱۰ گام عملیاتی دیگر فقط مواردی را که واقعاً برای کارخانه لازم‌اند اجباری کنید. موارد بدون تیک در فهرست مراحل به‌صورت اختیاری باقی می‌مانند و بعداً هم قابل انجام‌اند.',
                            style: TextStyle(
                              color: Color(0xFFB8C2D3),
                              fontSize: 11,
                              height: 1.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_loading && !_loaded) const LinearProgressIndicator(),
                    if (_error != null)
                      Card(
                        color: const Color(0xFF422B2B),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: Color(0xFF9D3F37)),
                          ),
                        ),
                      ),
                    if (_loaded) ...[
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'مراحل قابل اجباری‌کردن',
                              style: TextStyle(
                                color: Color(0xFF35445D),
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Text(
                            '${_required.length} انتخاب',
                            style: const TextStyle(
                              color: Color(0xFF6F91FF),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ..._steps.map((step) {
                        final id = step['id'].toString();
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: CheckboxListTile(
                            value: _required.contains(id),
                            onChanged: _saving || id == 'workflowGuide'
                                ? null
                                : (checked) => setState(() {
                                      if (checked == true) {
                                        _required.add(id);
                                      } else {
                                        _required.remove(id);
                                      }
                                    }),
                            title: Text(
                              step['title'].toString(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF35445D),
                              ),
                            ),
                            subtitle: Text(
                              id == 'workflowGuide'
                                  ? 'همیشه اجباری است و پیش از سایر مراحل اجرا می‌شود.'
                                  : step['description'].toString(),
                              style: const TextStyle(
                                color: Color(0xFFB8C2D3),
                                fontSize: 11,
                                height: 1.6,
                              ),
                            ),
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: const Color(0xFF16836D),
                          ),
                        );
                      }),
                      const SizedBox(height: 8),
                      const Card(
                        color: Color(0xFF2D3C55),
                        child: const Padding(
                          padding: EdgeInsets.all(13),
                          child: Text(
                            'نکته: این تنظیمات مراحل را حذف نمی‌کند؛ فقط مشخص می‌کند کدام‌یک پیش‌نیاز ورود به داشبورد باشند. مراحل بدون تیک در فهرست ۱۱گانه با وضعیت «اختیاری • بعداً» دیده می‌شوند. تکمیل مراحل عملیاتی فقط پس از ثبت واقعی اطلاعات تأیید می‌شود و هیچ PM یا چک‌لیست مرجعی خودکار نصب نمی‌شود.',
                            style: TextStyle(
                              color: Color(0xFF47636D),
                              fontSize: 11,
                              height: 1.8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.save_outlined),
                        label: Text(
                          _saving ? 'در حال ذخیره...' : 'ذخیره مراحل اجباری',
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 15),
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
}
