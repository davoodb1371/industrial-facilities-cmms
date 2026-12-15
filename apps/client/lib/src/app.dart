import 'package:material_ui/material_ui.dart';

import 'asset_registry_page.dart';
import 'forms_documents_page.dart';
import 'preventive_maintenance_page.dart';
import 'reports_page.dart';
import 'work_orders_page.dart';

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
                          'مدیریت دارایی، درخواست تعمیر، نگهداری پیشگیرانه و گزارش‌ها',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'ماژول‌های عملیاتی',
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
                            _ModuleCard(
                              icon: Icons.precision_manufacturing_outlined,
                              title: 'شناسنامه و بانک تجهیزات',
                              description: 'فهرست دارایی‌ها، سایت‌ها و ثبت تجهیز',
                              onTap: () => _open(
                                context,
                                const AssetRegistryPage(),
                              ),
                            ),
                            _ModuleCard(
                              icon: Icons.calendar_month_outlined,
                              title: 'برنامه نگهداری',
                              description: 'تقویم سررسید، تناوب و تولید دستورکار',
                              onTap: () => _open(
                                context,
                                const PreventiveMaintenancePage(),
                              ),
                            ),
                            _ModuleCard(
                              icon: Icons.assignment_outlined,
                              title: 'درخواست و دستورکار',
                              description: 'ثبت درخواست، ارجاع، شروع و تکمیل',
                              onTap: () => _open(
                                context,
                                const WorkOrdersPage(),
                              ),
                            ),
                            _ModuleCard(
                              icon: Icons.handyman_outlined,
                              title: 'تعمیرات و اورهال',
                              description: 'دستورکار اصلاحی و اضطراری',
                              onTap: () => _open(
                                context,
                                const WorkOrdersPage(typeFilter: 'emergency'),
                              ),
                            ),
                            _ModuleCard(
                              icon: Icons.analytics_outlined,
                              title: 'گزارش‌های مدیریتی',
                              description: 'شاخص‌های زنده از داده‌های ثبت‌شده',
                              onTap: () => _open(
                                context,
                                const ReportsPage(),
                              ),
                            ),
                            _ModuleCard(
                              icon: Icons.description_outlined,
                              title: 'فرم‌ها و مستندات',
                              description: 'قالب‌های نسخه‌دار، ثبت فرم و سوابق',
                              onTap: () => _open(
                                context,
                                const FormsDocumentsPage(),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'نسخه دمو عملیاتی — داده‌ها در پایگاه داده محلی ذخیره می‌شوند.',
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

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.icon,
    required this.title,
    required this.description,
    this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.62,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 28,
                  color: colors.primary,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (enabled)
                  const Icon(Icons.chevron_left)
                else
                  const Icon(Icons.lock_outline, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
