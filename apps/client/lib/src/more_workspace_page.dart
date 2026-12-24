import 'package:material_ui/material_ui.dart';

import 'access_management_page.dart';
import 'forms_documents_page.dart';
import 'maintenance_copilot_page.dart';
import 'onboarding_settings_page.dart';
import 'preventive_maintenance_page.dart';
import 'reference_plant_page.dart';
import 'reports_page.dart';

/// Groups secondary product modules without duplicating the primary workflow
/// navigation. Daily work remains one tap away in the persistent app shell.
class MoreWorkspacePage extends StatelessWidget {
  const MoreWorkspacePage({
    super.key,
    required this.canManageOnboarding,
    required this.assets,
    required this.orders,
    required this.duePlans,
    required this.onDataChanged,
    required this.onOpen,
    required this.onOpenSetupChecklist,
    required this.onSignOut,
  });

  final bool canManageOnboarding;
  final List<Map<String, dynamic>> assets;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> duePlans;
  final Future<void> Function() onDataChanged;
  final ValueChanged<Widget> onOpen;
  final VoidCallback onOpenSetupChecklist;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0B141B),
          appBar: AppBar(
            title: const Text('بخش‌های تکمیلی'),
            backgroundColor: const Color(0xFF172A34),
            surfaceTintColor: Colors.transparent,
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
              children: [
                const Text(
                  'راه‌اندازی و تکمیل اطلاعات',
                  style: TextStyle(
                    color: Color(0xFF173E4A),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'فهرست ۱۱ گام اولیه سازمان؛ وضعیت مراحل اجباری و اختیاری را ببینید و هر زمان لازم شد ادامه دهید.',
                  style: TextStyle(
                    color: Color(0xFFA8BBC3),
                    fontSize: 11,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 14),
                _MoreActionTile(
                  icon: Icons.checklist_rounded,
                  title: 'مراحل اولیه سازمان (۱۱ گام)',
                  subtitle: 'شروع، بازبینی و تأیید وضعیت هر مرحله',
                  onTap: onOpenSetupChecklist,
                ),
                const SizedBox(height: 26),
                const Text(
                  'برنامه‌ریزی و مستندات',
                  style: TextStyle(
                    color: Color(0xFF173E4A),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'ماژول‌های تخصصی در این بخش هستند؛ مسیرهای پرتکرار در نوار اصلی باقی می‌مانند.',
                  style: TextStyle(
                    color: Color(0xFFA8BBC3),
                    fontSize: 11,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 14),
                _MoreActionTile(
                  icon: Icons.event_repeat_rounded,
                  title: 'برنامه PM و بازرسی',
                  subtitle: 'برنامه‌ها و اقلام سررسیدشده برای تجهیزات سازمان',
                  onTap: () => onOpen(const PreventiveMaintenancePage()),
                ),
                const SizedBox(height: 9),
                _MoreActionTile(
                  icon: Icons.fact_check_rounded,
                  title: 'فرم‌ها و سوابق اجرایی',
                  subtitle: 'چک‌لیست، فرم تکمیل‌شده و مدارک متصل به دستورکار',
                  onTap: () => onOpen(const FormsDocumentsPage()),
                ),
                const SizedBox(height: 9),
                _MoreActionTile(
                  icon: Icons.factory_rounded,
                  title: 'پیکربندی کارخانه و مرجع فنی',
                  subtitle: 'ساختار سایت و افزودن انتخابی داده مرجع به تجهیزات',
                  onTap: () => onOpen(const ReferencePlantPage()),
                ),
                const SizedBox(height: 26),
                const Text(
                  'تحلیل و مدیریت سازمان',
                  style: TextStyle(
                    color: Color(0xFF173E4A),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'گزارش‌ها و تنظیمات مدیریتی از عملیات روزانه جدا شده‌اند.',
                  style: TextStyle(
                    color: Color(0xFFA8BBC3),
                    fontSize: 11,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 14),
                _MoreActionTile(
                  icon: Icons.analytics_rounded,
                  title: 'گزارش‌های مدیریتی',
                  subtitle: 'عملکرد دستورکارها، تجهیزات و برنامه‌های سررسیدشده',
                  onTap: () => onOpen(const ReportsPage()),
                ),
                const SizedBox(height: 9),
                _MoreActionTile(
                  icon: Icons.auto_awesome_rounded,
                  title: 'دستیار مهندسی نگهداری',
                  subtitle: 'تحلیل داده ثبت‌شده و پیشنهاد برای بازبینی کارشناس',
                  onTap: () => onOpen(
                    MaintenanceCopilotPage(
                      assets: assets,
                      orders: orders,
                      duePlans: duePlans,
                      onDataChanged: onDataChanged,
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                _MoreActionTile(
                  icon: Icons.admin_panel_settings_rounded,
                  title: 'کاربران و سطح دسترسی',
                  subtitle: 'اعضا، نقش‌ها و مجوزهای سازمان',
                  onTap: () => onOpen(const AccessManagementPage()),
                ),
                if (canManageOnboarding) ...[
                  const SizedBox(height: 9),
                  _MoreActionTile(
                    icon: Icons.tune_rounded,
                    title: 'تنظیم مراحل راه‌اندازی',
                    subtitle: 'تعیین مراحل اجباری تکمیل اطلاعات سازمان',
                    onTap: () => onOpen(const OnboardingSettingsPage()),
                  ),
                ],
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: onSignOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('خروج امن از حساب'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF9B4943),
                    side: const BorderSide(color: Color(0xFFE2C9C6)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _MoreActionTile extends StatelessWidget {
  const _MoreActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFF172A34),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF344A55)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF203B43),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: const Color(0xFF176D70)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Color(0xFF214653),
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Color(0xFFA8BBC3),
                          fontSize: 10,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left_rounded, color: Color(0xFF9AABB1)),
              ],
            ),
          ),
        ),
      );
}
