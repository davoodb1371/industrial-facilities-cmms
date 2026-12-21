import 'package:material_ui/material_ui.dart';

/// Clear action and explanation for adding a real child asset to the selected
/// equipment. The parent is selected from the current asset workbench, not
/// guessed again in the registration dialog.
class EquipmentTreeActionCard extends StatelessWidget {
  const EquipmentTreeActionCard({
    super.key,
    required this.parentCode,
    required this.parentName,
    required this.directChildrenCount,
    required this.onAddChild,
  });

  final String parentCode;
  final String parentName;
  final int directChildrenCount;
  final VoidCallback? onAddChild;

  String get _directChildrenLabel => directChildrenCount
      .toString()
      .split('')
      .map((digit) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(digit)])
      .join();

  @override
  Widget build(BuildContext context) => Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2F3),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.account_tree_rounded,
                      color: Color(0xFF176D70),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'تجهیز والد انتخاب‌شده',
                          style: TextStyle(
                            color: Color(0xFF718790),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$parentCode — $parentName',
                          style: const TextStyle(
                            color: Color(0xFF214653),
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                directChildrenCount == 0
                    ? 'هنوز زیرتجهیزی برای این تجهیز ثبت نشده است.'
                    : '$_directChildrenLabel زیرتجهیز مستقیم برای این تجهیز ثبت شده است.',
                style: const TextStyle(
                  color: Color(0xFF47636D),
                  fontSize: 11,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'برای نمونه، زیر یک کمپرسور می‌توانید الکتروموتور، فیلتر و خشک‌کن را ثبت کنید. با زدن دکمه، فرم ثبت باز می‌شود و سایت و تجهیز والد از قبل انتخاب شده‌اند.',
                style: TextStyle(
                  color: Color(0xFF718790),
                  fontSize: 10,
                  height: 1.7,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onAddChild,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                label: const Text('افزودن زیرتجهیز به این تجهیز'),
              ),
            ],
          ),
        ),
      );
}
