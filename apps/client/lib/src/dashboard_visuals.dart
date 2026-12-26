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
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF28384F), Color(0xFF202B3B)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF40516A)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .18),
                blurRadius: 18,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 52,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: const Color(0xFFB8C2D3),
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              value,
                              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    color: const Color(0xFFF2F5FB),
                                    height: 1,
                                  ),
                            ),
                            if (caption != null) ...[
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  caption!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF9DAAC0),
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withValues(alpha: .28)),
                    ),
                    child: Icon(icon, color: accent, size: 22),
                  ),
                ],
              ),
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
        padding: const EdgeInsets.only(bottom: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 3,
              height: subtitle == null ? 23 : 34,
              decoration: BoxDecoration(
                color: const Color(0xFF6F91FF),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: const Color(0xFFF2F5FB),
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: const Color(0xFFAAB8CB),
                            height: 1.45,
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
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF243349), Color(0xFF1E2938)],
          ),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0xFF3D4B62)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .15),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFFF2F5FB),
                  ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFAAB8CB),
                    ),
              ),
            ],
            const SizedBox(height: 14),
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
          final legend = Column(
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
                            color: Color(0xFFB8C2D3),
                          ),
                        ),
                      ),
                      Text(
                        item.value.toString(),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF2F5FB),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
          final chart = SizedBox(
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
                            color: const Color(0xFFF2F5FB),
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    Text(
                      centerLabel,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: const Color(0xFF9DAAC0),
                          ),
                    ),
                  ],
                ),
              ),
            ),
          );
          if (compact) {
            return Column(
              children: [
                chart,
                const SizedBox(height: 12),
                legend,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              chart,
              const SizedBox(width: 22),
              Expanded(child: legend),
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
    final stroke = (math.min(size.width, size.height) * .105).toDouble();
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final background = Paint()
      ..color = const Color(0xFF344258)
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
      canvas.drawArc(rect, start, math.max(0.0, sweep - .025).toDouble(), false, paint);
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
    final maximum = values.fold<int>(0, (largest, item) => math.max(largest, item.value).toInt());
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
                      color: Color(0xFFB8C2D3),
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
                            color: const Color(0xFF344258),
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
                      color: Color(0xFFF2F5FB),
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
