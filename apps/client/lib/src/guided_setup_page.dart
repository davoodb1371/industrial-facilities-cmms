import 'package:material_ui/material_ui.dart';

class GuidedSetupPage extends StatelessWidget {
  const GuidedSetupPage({
    super.key,
    required this.requiredSteps,
    required this.completion,
    required this.onOpenStep,
    required this.onRefresh,
    required this.canManageSettings,
    required this.onOpenSettings,
    this.hasContinuedToWorkspace = false,
    this.onContinueToWorkspace,
  });

  final List<String> requiredSteps;
  final Map<String, bool> completion;
  final ValueChanged<String> onOpenStep;
  final VoidCallback onRefresh;
  final bool canManageSettings;
  final VoidCallback onOpenSettings;
  final bool hasContinuedToWorkspace;
  final VoidCallback? onContinueToWorkspace;

  static const _stepOrder = <String>[
    'workflowGuide',
    'site',
    'functionalLocation',
    'asset',
    'assetTree',
    'bom',
    'maintenancePlan',
    'inspectionForm',
    'overhaulPlan',
    'workOrder',
    'teamAccess',
  ];

  static const _definitions = <String, (String, String, String)>{
    'workflowGuide': (
      'آشنایی با گردش‌کار دابریا',
      'مسیر ساخت سایت و تجهیز، پیشنهادهای مرجع، دستورکار، چاپ برگه میدانی و ثبت نتیجه را مرور کنید.',
      'خواندن راهنما',
    ),
    'site': (
      'تعریف سایت کارخانه',
      'سایت واقعی کارخانه و منطقه زمانی آن را ثبت کنید.',
      'تعریف سایت',
    ),
    'functionalLocation': (
      'تعریف مکان عملکردی',
      'ناحیه، خط تولید یا موقعیت عملکردی موردنیاز سازمان را بسازید.',
      'تعریف مکان',
    ),
    'asset': (
      'ثبت شناسنامه اولین تجهیز',
      'تجهیز واقعی را با نوع فنی، پلاک، مدل و مشخصات سازنده ثبت کنید.',
      'ثبت تجهیز',
    ),
    'assetTree': (
      'ساخت درخت تجهیزات',
      'یک تجهیز اصلی مثل کمپرسور را باز کنید؛ در تب «درخت تجهیز» زیرتجهیزهای واقعی را به والد متصل کنید.',
      'تکمیل درخت',
    ),
    'bom': (
      'تکمیل BOM تجهیز',
      'فهرست قطعات و مجموعه‌ها را برای تجهیز ثبت و شماره فنی و تعدادهای نامعلوم را نیازمند بررسی نگه دارید.',
      'ثبت BOM',
    ),
    'maintenancePlan': (
      'تعریف برنامه نگهداری تجهیز',
      'پیشنهادهای مرجع همان تجهیز را بررسی کنید؛ فقط موارد سازگار با مدل و شرایط سایت را انتخاب و تأیید کنید.',
      'بررسی پیشنهاد تجهیز',
    ),
    'inspectionForm': (
      'ثبت قالب بازرسی',
      'قالب بازرسی متناسب با تجهیز و شرایط سایت را انتخاب یا سفارشی کنید.',
      'تعریف قالب بازرسی',
    ),
    'overhaulPlan': (
      'تعریف برنامه اورهال',
      'دامنه اورهال را برای تجهیز واقعی و بر اساس مرجع فنی و تصمیم مسئول مجاز ثبت کنید.',
      'تعریف برنامه اورهال',
    ),
    'workOrder': (
      'صدور اولین دستورکار',
      'یک دستورکار واقعی صادر کنید تا مسیر ارجاع، چاپ برگه میدانی و ثبت نتیجه را تجربه کنید.',
      'ایجاد دستورکار',
    ),
    'teamAccess': (
      'دعوت عضو و تعیین دسترسی',
      'در صورت نیاز، عضو دیگری را دعوت و نقش سازمانی متناسب با مسئولیت او تعیین کنید.',
      'مدیریت دسترسی',
    ),
  };

  int get _completedRequired =>
      _stepOrder.where((step) => requiredSteps.contains(step) && completion[step] == true).length;

  String _fa(int value) => value
      .toString()
      .split('')
      .map((digit) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(digit)])
      .join();

  Widget _setupLegend(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Color(0xFF73858D), fontSize: 9, fontWeight: FontWeight.w700)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final steps = _stepOrder.where(_definitions.containsKey).toList(growable: false);
    final required = requiredSteps.toSet();
    final requiredTotal = steps.where(required.contains).length;
    final completedRequired = _completedRequired;
    final currentStep = steps.cast<String?>().firstWhere(
          (step) => step != null && required.contains(step) && completion[step] != true,
          orElse: () => null,
        );
    final progress = requiredTotal == 0 ? 1.0 : completedRequired / requiredTotal;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: const Color(0xFFDCE4E7)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(width: 4, height: 34, decoration: BoxDecoration(color: const Color(0xFF176B72), borderRadius: BorderRadius.circular(2))),
                          const SizedBox(width: 11),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('راه‌اندازی سازمان', style: TextStyle(color: Color(0xFF73858D), fontSize: 10, fontWeight: FontWeight.w800)),
                                SizedBox(height: 3),
                                Text('۱۱ گام تا آماده‌سازی محیط کاری', style: TextStyle(color: Color(0xFF172F3A), fontSize: 19, fontWeight: FontWeight.w900)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(color: const Color(0xFFF2F5F6), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE0E7E9))),
                            child: Text('${_fa(steps.length)} مرحله', style: const TextStyle(color: Color(0xFF526D78), fontSize: 10, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 13),
                      const Text(
                        'مدیر سازمان مشخص می‌کند کدام مراحل پیش‌نیاز باشند. مراحل اختیاری را می‌توان بعداً انجام داد؛ ورود به داشبورد هم از دکمهٔ پایین صفحه امکان‌پذیر است.',
                        style: TextStyle(color: Color(0xFF687C84), fontSize: 11, height: 1.8),
                      ),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: progress, minHeight: 6,
                                backgroundColor: const Color(0xFFE8EEF0),
                                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF176B72)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text('${_fa(completedRequired)} / ${_fa(requiredTotal)}', style: const TextStyle(color: Color(0xFF172F3A), fontSize: 13, fontWeight: FontWeight.w900)),
                          const SizedBox(width: 5),
                          const Text('اجباری', style: TextStyle(color: Color(0xFF73858D), fontSize: 10)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _setupLegend(const Color(0xFF287A5A), 'تکمیل‌شده'),
                          const SizedBox(width: 14),
                          _setupLegend(const Color(0xFF176B72), 'گام بعدی'),
                          const SizedBox(width: 14),
                          _setupLegend(const Color(0xFFB97822), 'اختیاری'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),                const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 8,
                                backgroundColor: Colors.white.withValues(alpha: .22),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFB4E7D7),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${_fa(completedRequired)} از ${_fa(requiredTotal)} اجباری',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${_fa(steps.length)} مرحله در کل • ${_fa(requiredTotal)} مرحله اجباری',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .78),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'فهرست کامل مراحل راه‌اندازی',
                  style: TextStyle(
                    color: Color(0xFF173F4B),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'برای هر مرحله، «شروع» را بزنید. پس از ثبت اطلاعات، «بررسی و تأیید» را انتخاب کنید تا دابریا وضعیت واقعی را دوباره از سرور بخواند.',
                  style: TextStyle(
                    color: Color(0xFF718790),
                    fontSize: 11,
                    height: 1.8,
                  ),
                ),
                const SizedBox(height: 14),
                if (currentStep == null)
                  Card(
                    color: const Color(0xFFEAF4EF),
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Text(
                        requiredTotal == 0
                            ? 'هیچ مرحله عملیاتی اجباری تعیین نشده است. می‌توانید مراحل اختیاری را هر زمان لازم شد انجام دهید.'
                            : 'همه مراحل اجباری تکمیل شده‌اند؛ مراحل اختیاری را می‌توانید بعداً انجام دهید.',
                        style: const TextStyle(
                          color: Color(0xFF27694E),
                          fontWeight: FontWeight.w700,
                          height: 1.7,
                        ),
                      ),
                    ),
                  ),
                for (var index = 0; index < steps.length; index++) ...[
                  _SetupStepCard(
                    number: index + 1,
                    title: _definitions[steps[index]]!.$1,
                    description: _definitions[steps[index]]!.$2,
                    complete: completion[steps[index]] == true,
                    requiredStep: required.contains(steps[index]),
                    current: steps[index] == currentStep,
                    locked: required.contains(steps[index]) &&
                        completion[steps[index]] != true &&
                        steps[index] != currentStep,
                    actionLabel: completion[steps[index]] == true
                        ? 'بازبینی مرحله'
                        : required.contains(steps[index]) &&
                                steps[index] != currentStep
                            ? 'پس از گام قبلی'
                            : _definitions[steps[index]]!.$3,
                    onPressed: required.contains(steps[index]) &&
                            completion[steps[index]] != true &&
                            steps[index] != currentStep
                        ? null
                        : () => onOpenStep(steps[index]),
                    onVerify: completion[steps[index]] == true ||
                            (required.contains(steps[index]) && steps[index] != currentStep)
                        ? null
                        : onRefresh,
                  ),
                  if (index != steps.length - 1) const SizedBox(height: 9),
                ],
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F7F8),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFDCE4E7)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.verified_user_outlined, color: Color(0xFF176D70)),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'تأیید مراحل عملیاتی با ثبت واقعی اطلاعات انجام می‌شود؛ دکمه «بررسی و تأیید» فقط وضعیت سرور را بازخوانی می‌کند و مرحله انجام‌نشده را دستی تکمیل‌شده نشان نمی‌دهد. مراحل اجباری به‌ترتیب باز می‌شوند؛ مراحل اختیاری مانع ورود به داشبورد نیستند.',
                          style: TextStyle(
                            color: Color(0xFF47636D),
                            fontSize: 11,
                            height: 1.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (canManageSettings) ...[
                  OutlinedButton.icon(
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('تنظیم مراحل اجباری توسط مدیر'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF176D70),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: const Color(0xFFB7CFD2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        hasContinuedToWorkspace
                            ? 'ورود به محیط عملیاتی برای حساب شما ثبت شده است. مراحل باقی‌مانده همچنان از بخش «بیشتر» قابل بازبینی و تکمیل‌اند.'
                            : 'وقتی مراحل موردنیاز را بررسی کردی، از این دکمه وارد محیط عملیاتی شو. این انتخاب وضعیت فنی مراحل را تغییر نمی‌دهد؛ مراحل باقی‌مانده بعداً از بخش «بیشتر» در دسترس‌اند.',
                        style: const TextStyle(
                          color: Color(0xFF356552),
                          fontSize: 11,
                          height: 1.8,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: onContinueToWorkspace,
                          icon: Icon(
                            hasContinuedToWorkspace
                                ? Icons.arrow_forward_rounded
                                : Icons.task_alt_rounded,
                          ),
                          label: Text(
                            hasContinuedToWorkspace
                                ? 'بازگشت به داشبورد'
                                : 'پایان راه‌اندازی و ورود به داشبورد',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF176D70),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('بازخوانی وضعیت همه مراحل'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF176D70),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetupStepCard extends StatelessWidget {
  const _SetupStepCard({
    required this.number, required this.title, required this.description,
    required this.complete, required this.requiredStep, required this.current,
    required this.locked, required this.actionLabel, required this.onPressed, required this.onVerify,
  });

  final int number;
  final String title;
  final String description;
  final bool complete;
  final bool requiredStep;
  final bool current;
  final bool locked;
  final String actionLabel;
  final VoidCallback? onPressed;
  final VoidCallback? onVerify;

  String get _statusLabel {
    if (complete) return 'تکمیل و تأیید شد';
    if (locked) return 'در انتظار گام قبلی';
    if (current) return 'گام اجباری بعدی';
    if (requiredStep) return 'الزامی';
    return 'اختیاری • بعداً';
  }

  Color get _statusColor {
    if (complete) return const Color(0xFF287A5A);
    if (locked) return const Color(0xFF87969C);
    if (current) return const Color(0xFF176B72);
    return const Color(0xFFB97822);
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: current ? const Color(0xFF79B6B7) : complete ? const Color(0xFFB9D7C8) : const Color(0xFFDCE4E7),
            width: current ? 1.4 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34, height: 34, alignment: Alignment.center,
              decoration: BoxDecoration(
                color: complete ? const Color(0xFFE9F3ED) : locked ? const Color(0xFFF1F4F5) : const Color(0xFFEAF2F3),
                borderRadius: BorderRadius.circular(8),
              ),
              child: complete
                  ? const Icon(Icons.check_rounded, color: Color(0xFF287A5A), size: 19)
                  : locked
                      ? const Icon(Icons.lock_outline_rounded, color: Color(0xFF87969C), size: 17)
                      : Text(number.toString(), style: const TextStyle(color: Color(0xFF176B72), fontWeight: FontWeight.w900, fontSize: 12)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 7, runSpacing: 5,
                    children: [
                      Text(title, style: const TextStyle(color: Color(0xFF172F3A), fontSize: 12, fontWeight: FontWeight.w900)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: _statusColor.withValues(alpha: .08),
                          border: Border.all(color: _statusColor.withValues(alpha: .18)),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(_statusLabel, style: TextStyle(color: _statusColor, fontSize: 9, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(description, style: const TextStyle(color: Color(0xFF687C84), fontSize: 10, height: 1.65)),
                  if (locked) ...[
                    const SizedBox(height: 5),
                    const Text('پس از تکمیل گام اجباری قبلی فعال می‌شود.', style: TextStyle(color: Color(0xFF87969C), fontSize: 9)),
                  ],
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 7, runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: onPressed,
                        icon: Icon(complete ? Icons.visibility_outlined : locked ? Icons.lock_outline_rounded : Icons.play_arrow_rounded, size: 16),
                        label: Text(actionLabel),
                      ),
                      if (onVerify != null)
                        TextButton.icon(
                          onPressed: onVerify,
                          icon: const Icon(Icons.verified_outlined, size: 16),
                          label: const Text('ثبت شد؛ بررسی و تأیید'),
                          style: TextButton.styleFrom(foregroundColor: const Color(0xFF176B72), visualDensity: VisualDensity.compact),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
