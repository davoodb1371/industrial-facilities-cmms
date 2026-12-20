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
  });

  final List<String> requiredSteps;
  final Map<String, bool> completion;
  final ValueChanged<String> onOpenStep;
  final VoidCallback onRefresh;
  final bool canManageSettings;
  final VoidCallback onOpenSettings;

  static const _definitions = <String, (String, String, String)>{
    'workflowGuide': (
      'آشنایی با گردش‌کار دابریا',
      'راهنمای کوتاه نحوه ساخت سایت و تجهیز، پیشنهادهای مرجع، دستورکار، چاپ برگه میدانی و ثبت نتیجه.',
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
      'تجهیزات اصلی و زیرتجهیزات واقعی را به‌صورت والد و فرزند متصل کنید.',
      'تکمیل درخت',
    ),
    'bom': (
      'تکمیل BOM تجهیز',
      'فهرست قطعات، مجموعه‌ها، شماره فنی، تعداد و واحد مصرف را برای تجهیز ثبت کنید.',
      'ثبت BOM',
    ),
    'maintenancePlan': (
      'تعریف برنامه نگهداری تجهیز',
      'فقط پیشنهادهای مرجع همان تجهیز را بررسی کنید؛ همه را بارگذاری کنید یا موارد دلخواه را ویرایش و انتخاب کنید.',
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
      'حداقل یک عضو دیگر سازمان را دعوت و نقش مناسب او را تعیین کنید.',
      'مدیریت دسترسی',
    ),
  };

  int get _completed =>
      requiredSteps.where((step) => completion[step] == true).length;

  String _fa(int value) => value
      .toString()
      .split('')
      .map((digit) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(digit)])
      .join();

  @override
  Widget build(BuildContext context) {
    final steps = requiredSteps
        .where(_definitions.containsKey)
        .toList(growable: false);
    final total = steps.length;
    final progress = total == 0 ? 1.0 : _completed / total;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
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
                        'ابتدا جریان کار کارخانه را آماده کنید',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          height: 1.4,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'این مراحل را مدیر سازمان تعیین کرده است. دابریا فقط کارهای ضروری همین کارخانه را نشان می‌دهد؛ کتابخانه کامل PM، بازرسی و اورهال در این صفحه نمایش داده نمی‌شود.',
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
                                backgroundColor:
                                    Colors.white.withValues(alpha: .22),
                                valueColor:
                                    const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFB4E7D7),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${_fa(_completed)} از ${_fa(total)} مرحله',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'مراحل الزامی سازمان',
                  style: TextStyle(
                    color: Color(0xFF173F4B),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'هر مرحله با ثبت واقعی اطلاعات تکمیل می‌شود؛ امکان رد کردن یا علامت‌زدن دستی وجود ندارد.',
                  style: TextStyle(
                    color: Color(0xFF718790),
                    fontSize: 11,
                    height: 1.8,
                  ),
                ),
                const SizedBox(height: 14),
                if (steps.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'مدیر سازمان در حال حاضر مرحله اجباری‌ای تعیین نکرده است.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                for (var index = 0; index < steps.length; index++) ...[
                  _SetupStepCard(
                    number: index + 1,
                    title: _definitions[steps[index]]!.$1,
                    description: _definitions[steps[index]]!.$2,
                    complete: completion[steps[index]] == true,
                    actionLabel: _definitions[steps[index]]!.$3,
                    onPressed: () => onOpenStep(steps[index]),
                  ),
                  if (index != steps.length - 1) const SizedBox(height: 10),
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
                      Icon(
                        Icons.lock_outline_rounded,
                        color: Color(0xFF176D70),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'تا تکمیل مراحل انتخاب‌شده توسط مدیر، داشبورد عملیاتی باز نمی‌شود. وضعیت مراحل از داده‌های واقعی سازمان خوانده می‌شود و بین ویندوز و موبایل یکسان است.',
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
                OutlinedButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('بررسی دوباره وضعیت راه‌اندازی'),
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
    required this.actionLabel,
    required this.onPressed,
  });

  final int number;
  final String title;
  final String description;
  final bool complete;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: complete
                ? const Color(0xFFB9DCCF)
                : const Color(0xFFE2EAED),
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
                    : const Color(0xFFEAF2F4),
                borderRadius: BorderRadius.circular(13),
              ),
              child: complete
                  ? const Icon(
                      Icons.check_rounded,
                      color: Color(0xFF2C8A62),
                    )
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: Color(0xFF214653),
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (complete)
                        const Text(
                          'تکمیل شد',
                          style: TextStyle(
                            color: Color(0xFF2C8A62),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    description,
                    style: const TextStyle(
                      color: Color(0xFF718790),
                      fontSize: 11,
                      height: 1.8,
                    ),
                  ),
                  const SizedBox(height: 11),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton(
                      onPressed: onPressed,
                      child: Text(actionLabel),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
