import 'package:material_ui/material_ui.dart';

import 'access_management_page.dart';
import 'onboarding_settings_page.dart';
import 'reports_page.dart';
import 'workflow_guide_page.dart';

/// A deliberately small home for secondary administration and reference tasks.
/// The primary daily work stays in the persistent navigation destinations.
class MoreWorkspacePage extends StatelessWidget {
  const MoreWorkspacePage({
    super.key,
    required this.canManageOnboarding,
    required this.onOpen,
    required this.onSignOut,
  });

  final bool canManageOnboarding;
  final ValueChanged<Widget> onOpen;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            title: const Text('مدیریت و راهنما'),
            backgroundColor: const Color(0xFFF3F6F8),
            surfaceTintColor: Colors.transparent,
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
              children: [
                const Text(
                  'بخش‌های مدیریتی',
                  style: TextStyle(
                    color: Color(0xFF173E4A),
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'گزارش‌ها و تنظیمات سازمان در این بخش قرار دارند؛ کارهای روزانه در نوار اصلی باقی می‌مانند.',
                  style: TextStyle(
                    color: Color(0xFF718790),
                    fontSize: 12,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 18),
                _MoreActionTile(
                  icon: Icons.analytics_rounded,
                  title: 'گزارش‌های مدیریتی',
                  subtitle: 'عملکرد دستورکارها، تجهیزات و برنامه‌های سررسیدشده',
                  onTap: () => onOpen(const ReportsPage()),
                ),
                const SizedBox(height: 10),
                _MoreActionTile(
                  icon: Icons.admin_panel_settings_rounded,
                  title: 'کاربران و سطح دسترسی',
                  subtitle: 'دعوت اعضا، نقش‌ها و مجوزهای سازمان',
                  onTap: () => onOpen(const AccessManagementPage()),
                ),
                const SizedBox(height: 10),
                _MoreActionTile(
                  icon: Icons.route_rounded,
                  title: 'راهنمای گردش‌کار',
                  subtitle: 'آشنایی با مسیر تجهیز، برنامه‌ریزی و اجرای دستورکار',
                  onTap: () => onOpen(WorkflowGuidePage(onComplete: () async {})),
                ),
                if (canManageOnboarding) ...[
                  const SizedBox(height: 10),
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: const Color(0xFFE3EAED)),
            ),
            child: Row(
              children: [
                Container(
                  width: 43,
                  height: 43,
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
                        title,
                        style: const TextStyle(
                          color: Color(0xFF214653),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Color(0xFF718790),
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
