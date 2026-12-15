import 'package:material_ui/material_ui.dart';

import 'preventive_maintenance_page.dart';

class AppHomePage extends StatelessWidget {
  const AppHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('مدیریت نگهداری تأسیسات'),
          centerTitle: false,
          actions: const [
            Padding(
              padding: EdgeInsetsDirectional.only(end: 16),
              child: Icon(Icons.settings_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 900;
              final horizontalPadding = isWide ? 32.0 : 16.0;

              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'داشبورد مدیریت نگهداری و تعمیرات',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'زیرساخت اولیه محصول مستقل CMMS برای Android و Windows',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 24),
                        const _PrototypeNotice(),
                        const SizedBox(height: 24),
                        Text(
                          'ماژول‌های اصلی محصول',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        GridView.count(
                          crossAxisCount: isWide ? 3 : 1,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: isWide ? 3.2 : 4.2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            const _ModuleCard(
                              icon: Icons.precision_manufacturing_outlined,
                              title: 'شناسنامه و بانک تجهیزات',
                              description: 'خانواده‌ها، دارایی‌ها و تاریخچه',
                            ),
                            _ModuleCard(
                              icon: Icons.calendar_month_outlined,
                              title: 'برنامه نگهداری',
                              description:
                                  'تقویم سررسید، تناوب و تولید دستورکار',
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const PreventiveMaintenancePage(),
                                  ),
                                );
                              },
                            ),
                            const _ModuleCard(
                              icon: Icons.assignment_outlined,
                              title: 'درخواست و دستورکار',
                              description: 'برنامه‌ریزی، اجرا و تأیید',
                            ),
                            const _ModuleCard(
                              icon: Icons.handyman_outlined,
                              title: 'تعمیرات و اورهال',
                              description: 'توقف، تعمیر اساسی و راه‌اندازی',
                            ),
                            const _ModuleCard(
                              icon: Icons.description_outlined,
                              title: 'فرم‌ها و مستندات',
                              description: 'فرم نسخه‌دار و PDF قابل چاپ',
                            ),
                            const _ModuleCard(
                              icon: Icons.analytics_outlined,
                              title: 'گزارش‌های مدیریتی',
                              description: 'شاخص‌ها، هزینه و قابلیت اطمینان',
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'نسخه زیرساختی ۰.۱.۰',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PrototypeNotice extends StatelessWidget {
  const _PrototypeNotice();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'ماژول نگهداری پیشگیرانه به سرویس API متصل شده است. '
                'سایر ماژول‌ها در مراحل بعدی بر اساس نقشه راه پیاده‌سازی می‌شوند.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.icon,
    required this.title,
    required this.description,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                icon,
                size: 28,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (onTap != null) const Icon(Icons.chevron_left),
            ],
          ),
        ),
      ),
    );
  }
}
