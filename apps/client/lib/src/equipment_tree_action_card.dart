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
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xFFDCE4E7)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F4F5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.account_tree_outlined,
                    color: Color(0xFF245965),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'تجهیز والد انتخاب‌شده',
                        style: TextStyle(
                          color: Color(0xFFAAB8CB),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$parentCode — $parentName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFF2F5FB),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F5F6),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: const Color(0xFFE0E7E9)),
                  ),
                  child: Text(
                    _directChildrenLabel,
                    style: const TextStyle(
                      color: Color(0xFF245965),
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            Text(
              directChildrenCount == 0
                  ? 'هنوز زیرتجهیزی برای این تجهیز ثبت نشده است.'
                  : '$_directChildrenLabel زیرتجهیز مستقیم برای این تجهیز ثبت شده است.',
              style: const TextStyle(
                color: Color(0xFF526D78),
                fontSize: 11,
                height: 1.6,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'برای نمونه، زیر یک کمپرسور می‌توانید الکتروموتور، فیلتر و خشک‌کن را ثبت کنید. با زدن دکمه، فرم ثبت باز می‌شود و سایت و تجهیز والد از قبل انتخاب شده‌اند.',
              style: TextStyle(
                color: Color(0xFFAAB8CB),
                fontSize: 10,
                height: 1.7,
              ),
            ),
            const SizedBox(height: 11),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onAddChild,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                label: const Text('افزودن زیرتجهیز به این تجهیز'),
              ),
            ),
          ],
        ),
      );
}
