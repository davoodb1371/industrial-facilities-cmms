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
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF103C4A),
                        Color(0xFF0A6268),
                        Color(0xFF13847B),
                      ],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .13),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: const Text(
                          'راه‌اندازی سازمان',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 17),
                      const Text(
                        'هر ۱۱ مرحله را ببینید و قدم‌به‌قدم پیش بروید',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          height: 1.4,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'همه مراحل در همین فهرست نمایش داده می‌شوند. مدیر سازمان تعیین می‌کند کدام مرحله پیش‌نیاز ورود به داشبورد باشد؛ مراحل انتخاب‌نشده اختیاری‌اند و می‌توان آن‌ها را به بعد موکول کرد.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .84),
                          fontSize: 12,
                          height: 1.9,
                        ),
                      ),
                      const SizedBox(height: 20),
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
                    color: const Color(0xFFEAF2F3),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFD8E5E8)),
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
                    color: const Color(0xFFEAF4EF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFC9E2D6)),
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
    required this.number,
    required this.title,
    required this.description,
    required this.complete,
    required this.requiredStep,
    required this.current,
    required this.locked,
    required this.actionLabel,
    required this.onPressed,
    required this.onVerify,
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
    if (complete) return const Color(0xFF267A58);
    if (locked) return const Color(0xFF788B92);
    if (current) return const Color(0xFF0C7775);
    return const Color(0xFF9A6A20);
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: complete
                ? const Color(0xFFB9DCCF)
                : current
                    ? const Color(0xFF83C7BE)
                    : const Color(0xFFE2EAED),
            width: current ? 1.5 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x060D3142),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: complete
                    ? const Color(0xFFE3F3EB)
                    : locked
                        ? const Color(0xFFF0F3F4)
                        : const Color(0xFFEAF2F4),
                borderRadius: BorderRadius.circular(13),
              ),
              child: complete
                  ? const Icon(Icons.check_rounded, color: Color(0xFF2C8A62))
                  : locked
                      ? const Icon(Icons.lock_outline_rounded, color: Color(0xFF87989E))
                      : Text(
                          number.toString(),
                          style: const TextStyle(
                            color: Color(0xFF176D70),
                            fontWeight: FontWeight.w900,
                          ),
                        ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 5,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Color(0xFF214653),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _statusColor.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _statusLabel,
                          style: TextStyle(
                            color: _statusColor,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: const TextStyle(
                      color: Color(0xFF718790),
                      fontSize: 11,
                      height: 1.8,
                    ),
                  ),
                  if (locked) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'پس از تکمیل گام اجباری قبلی، این مرحله فعال می‌شود.',
                      style: TextStyle(
                        color: Color(0xFF788B92),
                        fontSize: 10,
                        height: 1.6,
                      ),
                    ),
                  ],
                  const SizedBox(height: 11),
                  Wrap(
                    spacing: 8,
                    runSpacing: 7,
                    children: [
                      OutlinedButton.icon(
                        onPressed: onPressed,
                        icon: Icon(
                          complete
                              ? Icons.visibility_outlined
                              : locked
                                  ? Icons.lock_outline_rounded
                                  : Icons.play_arrow_rounded,
                        ),
                        label: Text(actionLabel),
                      ),
                      if (onVerify != null)
                        TextButton.icon(
                          onPressed: onVerify,
                          icon: const Icon(Icons.verified_outlined, size: 18),
                          label: const Text('ثبت شد؛ بررسی و تأیید'),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF176D70),
                          ),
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
