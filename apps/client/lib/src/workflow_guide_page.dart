import 'package:material_ui/material_ui.dart';

class WorkflowGuidePage extends StatefulWidget {
  const WorkflowGuidePage({super.key, required this.onComplete});

  final Future<void> Function() onComplete;

  @override
  State<WorkflowGuidePage> createState() => _WorkflowGuidePageState();
}

class _WorkflowGuidePageState extends State<WorkflowGuidePage> {
  bool _saving = false;

  Future<void> _complete() async {
    setState(() => _saving = true);
    try {
      await widget.onComplete();
      if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ثبت آشنایی با گردش‌کار انجام نشد: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            title: const Text('آشنایی با گردش‌کار دابریا'),
            backgroundColor: const Color(0xFFF3F6F8),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF103C4A), Color(0xFF0A6268), Color(0xFF13847B)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.route_rounded, color: Colors.white, size: 31),
                          SizedBox(height: 12),
                          Text(
                            'دابریا از شناسنامه تجهیز شروع می‌شود، نه از یک فهرست طولانی PM.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              height: 1.6,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'این راهنما مسیر معمول کار را توضیح می‌دهد. مدیر سازمان مشخص می‌کند کدام اقدام‌ها پیش از ورود به داشبورد اجباری باشند.',
                            style: TextStyle(color: Color(0xFFD8E8E9), fontSize: 12, height: 1.8),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const _GuideCard(
                      number: '۱',
                      icon: Icons.factory_outlined,
                      title: 'سایت و ساختار کارخانه',
                      description: 'سایت، مکان عملکردی، خطوط و نواحی را ثبت کنید تا تمام تجهیزات، دستورکارها و سوابق به محل واقعی خود متصل باشند.',
                    ),
                    const _GuideCard(
                      number: '۲',
                      icon: Icons.precision_manufacturing_outlined,
                      title: 'شناسنامه تجهیز و پیشنهادهای اختصاصی',
                      description: 'تجهیز را با نوع فنی، سازنده، مدل و شماره سریال بسازید. پس از ثبت، دابریا فقط پیشنهادهای مرجع همان نوع تجهیز را نشان می‌دهد؛ می‌توانید بسته را کامل وارد کنید، اجزا را انتخاب و ویرایش کنید یا فعلاً رد کنید.',
                    ),
                    const _GuideCard(
                      number: '۳',
                      icon: Icons.account_tree_outlined,
                      title: 'درخت تجهیز و BOM',
                      description: 'تجهیز اصلی و زیرتجهیزها را در ساختار والد/فرزند قرار دهید. در BOM، مجموعه‌ها و قطعات نصب‌شده، شماره فنی، مقدار، واحد و مرجع نقشه را ثبت کنید. BOM با موجودی انبار یکی نیست.',
                    ),
                    const _GuideCard(
                      number: '۴',
                      icon: Icons.event_note_outlined,
                      title: 'برنامه PM، بازرسی و اورهال',
                      description: 'برنامه‌ها به تجهیز تعلق دارند. فقط برنامه‌های انتخاب‌شده سازمان در پرونده همان تجهیز فعال می‌شوند؛ هیچ کتابخانه کامل و سراسری به کاربر تحمیل نمی‌شود. تناوب و محدوده کار را با مدارک OEM و شرایط سایت تأیید کنید.',
                    ),
                    const _GuideCard(
                      number: '۵',
                      icon: Icons.assignment_outlined,
                      title: 'دستورکار، اجرا و چاپ میدانی',
                      description: 'از برنامه سررسیدشده یا اقدام اصلاحی، دستورکار صادر و به نیروی مسئول ارجاع کنید. برگه کار را چاپ کنید؛ نیروی اجراکننده نتیجه و اندازه‌گیری را ثبت می‌کند و پس از بازگشت برگه، نتیجه در سامانه وارد و سوابق نگهداری می‌شود.',
                    ),
                    const _GuideCard(
                      number: '۶',
                      icon: Icons.verified_user_outlined,
                      title: 'دسترسی و سوابق',
                      description: 'برای هر عضو نقش و دسترسی متناسب تعیین کنید. تغییرات، نتایج بازرسی، دستورکارها و سوابق تجهیز باید قابل ردیابی باشند.',
                    ),
                    const SizedBox(height: 8),
                    Card(
                      color: const Color(0xFFFFF5E5),
                      child: const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'یادآوری مهندسی: پیشنهادهای مرجع و کدهای REF، دستورالعمل تأییدشده OEM یا شماره فنی قطعه نیستند. پیش از اجرا، آن‌ها را با مدارک سازنده، مشخصات واقعی تجهیز و الزامات سایت تطبیق دهید.',
                          style: TextStyle(color: Color(0xFF785B2D), fontSize: 11, height: 1.8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _saving ? null : _complete,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_circle_outline_rounded),
                      label: Text(_saving ? 'در حال ثبت...' : 'راهنما را مطالعه کردم؛ ادامه'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({
    required this.number,
    required this.icon,
    required this.title,
    required this.description,
  });

  final String number;
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 9),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2F3),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: const Color(0xFF176D70)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$number. $title',
                      style: const TextStyle(
                        color: Color(0xFF214653),
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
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
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
