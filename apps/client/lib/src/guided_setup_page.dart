import 'package:material_ui/material_ui.dart';

/// Mandatory first-run path. Progress is derived from real tenant records,
/// so the same setup state is visible on Android and Windows.
class GuidedSetupPage extends StatelessWidget {
  const GuidedSetupPage({
    super.key,
    required this.hasAssets,
    required this.hasMaintenancePlans,
    required this.hasWorkOrders,
    required this.onOpenAssets,
    required this.onOpenWorkOrders,
    required this.onRefresh,
  });

  final bool hasAssets;
  final bool hasMaintenancePlans;
  final bool hasWorkOrders;
  final VoidCallback onOpenAssets;
  final VoidCallback onOpenWorkOrders;
  final VoidCallback onRefresh;

  int get _completed =>
      [hasAssets, hasMaintenancePlans, hasWorkOrders].where((done) => done).length;

  String get _completedFa => _completed
      .toString()
      .split('')
      .map((digit) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(digit)])
      .join();

  @override
  Widget build(BuildContext context) => Directionality(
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
                        colors: [Color(0xFF103C4A), Color(0xFF0A6268), Color(0xFF13847B)],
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
                            'راهنمای اجباری شروع کار',
                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(height: 17),
                        const Text(
                          'کارخانه را برای اجرای واقعی آماده کنید',
                          style: TextStyle(color: Colors.white, fontSize: 23, height: 1.4, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'به‌جای نمایش فهرست کامل برنامه‌های PM، بازرسی، تعمیرات و اورهال، دابریا شما را از روی تجهیز واقعی و نیاز همان کارخانه مرحله‌به‌مرحله جلو می‌برد.',
                          style: TextStyle(color: Colors.white.withValues(alpha: .84), fontSize: 12, height: 1.9),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: LinearProgressIndicator(
                                  value: _completed / 3,
                                  minHeight: 8,
                                  backgroundColor: Colors.white.withValues(alpha: .22),
                                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFB4E7D7)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '$_completedFa از ۳ مرحله',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'سه گام ضروری پیش از ورود به داشبورد',
                    style: TextStyle(color: Color(0xFF173F4B), fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'هر مرحله پس از ثبت واقعی اطلاعات در سامانه تکمیل می‌شود؛ علامت‌زدن دستی، داده آزمایشی یا رد کردن راه‌اندازی وجود ندارد.',
                    style: TextStyle(color: Color(0xFF718790), fontSize: 11, height: 1.8),
                  ),
                  const SizedBox(height: 14),
                  _SetupStepCard(
                    number: 1,
                    title: 'ثبت یا انتخاب اولین تجهیز',
                    description: 'شناسنامه تجهیز واقعی را ثبت کنید؛ مثلاً کمپرسور هوای فشرده، پمپ یا الکتروموتور.',
                    complete: hasAssets,
                    actionLabel: hasAssets ? 'مشاهده بانک تجهیزات' : 'ثبت تجهیز',
                    onPressed: onOpenAssets,
                  ),
                  const SizedBox(height: 10),
                  _SetupStepCard(
                    number: 2,
                    title: 'تعریف برنامه برای همان تجهیز',
                    description: 'از داخل شناسنامه تجهیز، برنامه نگهداری و فرم موردنیاز را انتخاب و برای سایت خود بازبینی کنید؛ فهرست عمومی و کامل به کاربر تازه‌وارد تحمیل نمی‌شود.',
                    complete: hasMaintenancePlans,
                    actionLabel: hasMaintenancePlans ? 'بازبینی برنامه‌ها' : 'تنظیم برنامه تجهیز',
                    onPressed: onOpenAssets,
                  ),
                  const SizedBox(height: 10),
                  _SetupStepCard(
                    number: 3,
                    title: 'صدور اولین دستورکار اجرایی',
                    description: 'یک دستورکار واقعی ایجاد کنید تا مسیر ارجاع، اجرای میدانی، چاپ برگه کار و ثبت نتیجه را بشناسید.',
                    complete: hasWorkOrders,
                    actionLabel: hasWorkOrders ? 'مشاهده دستورکارها' : 'ایجاد دستورکار',
                    onPressed: onOpenWorkOrders,
                  ),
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
                        const Icon(Icons.lock_outline_rounded, color: Color(0xFF176D70)),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'تا تکمیل سه گام پایه، داشبورد و فهرست‌های عملیاتی باز نمی‌شوند. وضعیت هر گام از اطلاعات واقعی سازمان خوانده می‌شود و با ورود بعدی یا دستگاه دیگر دوباره از ابتدا شروع نخواهد شد.',
                            style: TextStyle(color: Color(0xFF47636D), fontSize: 11, height: 1.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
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
          border: Border.all(color: complete ? const Color(0xFFB9DCCF) : const Color(0xFFE2EAED)),
          boxShadow: const [
            BoxShadow(color: Color(0x060D3142), blurRadius: 14, offset: Offset(0, 4)),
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
                color: complete ? const Color(0xFFE3F3EB) : const Color(0xFFEAF2F4),
                borderRadius: BorderRadius.circular(13),
              ),
              child: complete
                  ? const Icon(Icons.check_rounded, color: Color(0xFF2C8A62))
                  : Text(number.toString(), style: const TextStyle(color: Color(0xFF176D70), fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(title, style: const TextStyle(color: Color(0xFF214653), fontSize: 13, fontWeight: FontWeight.w900)),
                      ),
                      if (complete)
                        const Text('تکمیل شد', style: TextStyle(color: Color(0xFF2C8A62), fontSize: 10, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(description, style: const TextStyle(color: Color(0xFF718790), fontSize: 11, height: 1.8)),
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
