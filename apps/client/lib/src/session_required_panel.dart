import 'package:material_ui/material_ui.dart';

/// Shown inside an authenticated workspace when its shared organization
/// session cannot be restored. It deliberately offers no local demo login
/// or raw bearer-token entry point.
class SessionRequiredPanel extends StatelessWidget {
  const SessionRequiredPanel({
    super.key,
    required this.onRetry,
    this.loading = false,
    this.title = 'نشست سازمانی در دسترس نیست',
    this.message = 'برای ادامه، نشست امن سازمانی را بازیابی کنید. ورود آزمایشی یا واردکردن توکن در این صفحه پشتیبانی نمی‌شود.',
  });

  final Future<void> Function() onRetry;
  final bool loading;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            margin: const EdgeInsets.all(18),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2EAED)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.lock_clock_rounded,
                  color: Color(0xFF176D70),
                  size: 38,
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF214653),
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF718790),
                    fontSize: 11,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: loading ? null : onRetry,
                  icon: loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('بازیابی نشست سازمانی'),
                ),
              ],
            ),
          ),
        ),
      );
}
