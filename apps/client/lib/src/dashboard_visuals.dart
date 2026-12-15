import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class DashboardMetricCard extends StatelessWidget {
  const DashboardMetricCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.accent,
    this.caption,
    this.onTap,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color accent;
  final String? caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE7EDF2)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x080D3142),
                  blurRadius: 18,
                  offset: Offset(0, 7),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: accent.withOpacity(.11),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: accent, size: 23),
                    ),
                    const Spacer(),
                    if (onTap != null)
                      Icon(
                        Icons.north_west_rounded,
                        size: 16,
                        color: Colors.blueGrey.shade300,
                      ),
                  ],
                ),
                const SizedBox(height: 17),
                Text(
                  value,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF183746),
                        height: 1,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: const Color(0xFF526B78),
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (caption != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    caption!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF8799A2),
                        ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}

class DashboardSectionTitle extends StatelessWidget {
  const DashboardSectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: const Color(0xFF183746),
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: const Color(0xFF80929B),
                          ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}

class DashboardChartPanel extends StatelessWidget {
  const DashboardChartPanel({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFE7EDF2)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x070D3142),
              blurRadius: 18,
              offset: Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF183746),
                  ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF81939C),
                    ),
              ),
            ],
            const SizedBox(height: 18),
            child,
          ],
        ),
      );
}

class DonutDatum {
  const DonutDatum(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

class DashboardDonutChart extends StatelessWidget {
  const DashboardDonutChart({
    super.key,
    required this.values,
    this.centerLabel = 'دستورکار',
  });

  final List<DonutDatum> values;
  final String centerLabel;

  int get total => values.fold(0, (sum, item) => sum + item.value);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 310;
          final size = compact ? 148.0 : 164.0;
          return Flex(
            direction: compact ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: size,
                height: size,
                child: CustomPaint(
                  painter: _DonutPainter(values),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          total.toString(),
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                color: const Color(0xFF183746),
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        Text(
                          centerLabel,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: const Color(0xFF81939C),
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: compact ? 0 : 22,
                height: compact ? 16 : 0,
              ),
              Expanded(
                flex: compact ? 0 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final item in values)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: item.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF526B78),
                                ),
                              ),
                            ),
                            Text(
                              item.value.toString(),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF183746),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values);

  final List<DonutDatum> values;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = math.min(size.width, size.height) * .105;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final background = Paint()
      ..color = const Color(0xFFEAF0F3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, background);

    final total = values.fold<int>(0, (sum, item) => sum + item.value);
    if (total == 0) return;

    var start = -math.pi / 2;
    for (final item in values) {
      if (item.value <= 0) continue;
      final sweep = (item.value / total) * math.pi * 2;
      final paint = Paint()
        ..color = item.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, start, math.max(0, sweep - .025), false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.values != values;
}

class StatusBarDatum {
  const StatusBarDatum(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

class DashboardBarChart extends StatelessWidget {
  const DashboardBarChart({
    super.key,
    required this.values,
  });

  final List<StatusBarDatum> values;

  @override
  Widget build(BuildContext context) {
    final maximum = values.fold<int>(0, (largest, item) => math.max(largest, item.value));
    return Column(
      children: [
        for (final item in values)
          Padding(
            padding: const EdgeInsets.only(bottom: 15),
            child: Row(
              children: [
                SizedBox(
                  width: 85,
                  child: Text(
                    item.label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF526B78),
                    ),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: LayoutBuilder(
                      builder: (context, constraints) => Stack(
                        children: [
                          Container(
                            height: 11,
                            color: const Color(0xFFF0F4F6),
                          ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 650),
                            curve: Curves.easeOutCubic,
                            width: maximum == 0
                                ? 0
                                : constraints.maxWidth * item.value / maximum,
                            height: 11,
                            decoration: BoxDecoration(
                              color: item.color,
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 38,
                  child: Text(
                    item.value.toString(),
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF183746),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
