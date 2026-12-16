import 'dart:math' as math;

class AssetRiskAssessment {
  const AssetRiskAssessment({
    required this.asset,
    required this.score,
    required this.level,
    required this.factors,
    required this.openOrderCount,
    required this.overduePlanCount,
    required this.missingIdentityFields,
  });

  final Map<String, dynamic> asset;
  final int score;
  final String level;
  final List<String> factors;
  final int openOrderCount;
  final int overduePlanCount;
  final int missingIdentityFields;

  String get assetName => (asset['name'] ?? asset['code'] ?? 'تجهیز').toString();
  String get assetCode => (asset['code'] ?? '').toString();
}

class MaintenanceInsightSnapshot {
  const MaintenanceInsightSnapshot({
    required this.generatedAt,
    required this.activeAssets,
    required this.openOrders,
    required this.duePlans,
    required this.autoGenerationEligiblePlans,
    required this.risks,
    required this.criticalOpenOrders,
    required this.unassignedOrders,
    required this.overduePlans,
    required this.highRiskAssets,
    required this.mediumRiskAssets,
    required this.lowRiskAssets,
    required this.incompleteAssets,
    required this.completedBreakdownOrders,
    required this.completedBreakdownOrdersWithDuration,
    required this.completedBreakdownOrdersWithoutDuration,
  });

  final DateTime generatedAt;
  final List<Map<String, dynamic>> activeAssets;
  final List<Map<String, dynamic>> openOrders;
  final List<Map<String, dynamic>> duePlans;
  final List<Map<String, dynamic>> autoGenerationEligiblePlans;
  final List<AssetRiskAssessment> risks;
  final List<Map<String, dynamic>> criticalOpenOrders;
  final List<Map<String, dynamic>> unassignedOrders;
  final List<Map<String, dynamic>> overduePlans;
  final List<AssetRiskAssessment> highRiskAssets;
  final List<AssetRiskAssessment> mediumRiskAssets;
  final List<AssetRiskAssessment> lowRiskAssets;
  final List<AssetRiskAssessment> incompleteAssets;
  final List<Map<String, dynamic>> completedBreakdownOrders;
  final List<Map<String, dynamic>> completedBreakdownOrdersWithDuration;
  final int completedBreakdownOrdersWithoutDuration;

  int get totalAssets => activeAssets.length;
  int get totalOpenOrders => openOrders.length;
  int get criticalRiskCount => risks.where((item) => item.level == 'بحرانی').length;
  int get highRiskCount => highRiskAssets.length + criticalRiskCount;
  int get duePlanCount => duePlans.length;
  int get autoGenerationEligibleCount => autoGenerationEligiblePlans.length;
  double? get averageRecordedRepairMinutes =>
      completedBreakdownOrdersWithDuration.isEmpty
          ? null
          : completedBreakdownOrdersWithDuration
                  .map((order) => (order['actualDurationMinutes'] as num).toDouble())
                  .reduce((a, b) => a + b) /
              completedBreakdownOrdersWithDuration.length;
  int get generatedInsightCount => math.min(
        99,
        criticalOpenOrders.length +
            unassignedOrders.length +
            overduePlans.length +
            highRiskAssets.length +
            criticalRiskCount,
      ).toInt();

  static MaintenanceInsightSnapshot build({
    required List<Map<String, dynamic>> assets,
    required List<Map<String, dynamic>> orders,
    required List<Map<String, dynamic>> duePlans,
    DateTime? asOf,
  }) {
    final now = asOf ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final activeAssets = assets
        .where((asset) => _value(asset['status']) != 'retired')
        .toList(growable: false);
    final openOrders = orders
        .where((order) => !{'completed', 'cancelled'}.contains(_value(order['status'])))
        .toList(growable: false);
    final criticalOpenOrders = openOrders.where((order) =>
        _value(order['priority']) == 'critical' ||
        _value(order['workOrderType']) == 'emergency').toList(growable: false);
    final unassignedOrders = openOrders
        .where((order) => order['assignedToUserId'] == null)
        .toList(growable: false);
    final autoGenerationEligiblePlans = duePlans
        .where((plan) => plan['autoGenerateWorkOrder'] == true)
        .toList(growable: false);
    final overduePlans = duePlans.where((plan) {
      final due = _date(plan['nextDueOn']);
      return due != null && DateTime(due.year, due.month, due.day).isBefore(today);
    }).toList(growable: false);
    final completedBreakdownOrders = orders.where((order) =>
        _value(order['status']) == 'completed' &&
        {'corrective', 'emergency'}.contains(_value(order['workOrderType']))).toList(growable: false);
    final completedBreakdownOrdersWithDuration = completedBreakdownOrders.where((order) {
      final duration = order['actualDurationMinutes'];
      return duration is num && duration > 0;
    }).toList(growable: false);
    final completedBreakdownOrdersWithoutDuration =
        completedBreakdownOrders.length - completedBreakdownOrdersWithDuration.length;

    final assessments = <AssetRiskAssessment>[];
    for (final asset in activeAssets) {
      final assetId = _value(asset['id']);
      final relatedOrders = openOrders
          .where((order) => _value(order['assetId']) == assetId)
          .toList(growable: false);
      final relatedPlans = duePlans
          .where((plan) => _value(plan['assetId']) == assetId)
          .toList(growable: false);
      var score = 0;
      final factors = <String>[];
      switch (_value(asset['criticality'])) {
        case 'critical':
          score += 34;
          factors.add('بحرانیّت ذاتی تجهیز: بحرانی (+۳۴)');
          break;
        case 'high':
          score += 24;
          factors.add('بحرانیّت ذاتی تجهیز: زیاد (+۲۴)');
          break;
        case 'medium':
          score += 13;
          factors.add('بحرانیّت ذاتی تجهیز: متوسط (+۱۳)');
          break;
        default:
          score += 5;
          factors.add('بحرانیّت ذاتی تجهیز: کم یا تعیین‌نشده (+۵)');
      }

      for (final order in relatedOrders) {
        final priority = _value(order['priority']);
        final type = _value(order['workOrderType']);
        if (type == 'emergency') {
          score += 24;
          factors.add('دستورکار اضطراری باز: ' + _value(order['workOrderNumber']) + ' (+۲۴)');
        } else if (priority == 'critical') {
          score += 21;
          factors.add('دستورکار با اولویت بحرانی: ' + _value(order['workOrderNumber']) + ' (+۲۱)');
        } else if (priority == 'high') {
          score += 13;
          factors.add('دستورکار با اولویت زیاد: ' + _value(order['workOrderNumber']) + ' (+۱۳)');
        } else {
          score += 6;
          factors.add('دستورکار باز مرتبط: ' + _value(order['workOrderNumber']) + ' (+۶)');
        }
        final due = _date(order['dueAtUtc']);
        if (due != null && due.isBefore(now)) {
          score += 10;
          factors.add('دستورکار از موعد خود عبور کرده است (+۱۰)');
        }
      }

      var overdueCount = 0;
      for (final plan in relatedPlans) {
        final due = _date(plan['nextDueOn']);
        if (due == null) continue;
        final day = DateTime(due.year, due.month, due.day);
        final days = day.difference(today).inDays;
        if (days < 0) {
          score += 18;
          overdueCount++;
          factors.add('برنامه نگهداری ' + (plan['title'] ?? '').toString() +
              ' به‌مدت ' + days.abs().toString() + ' روز عقب افتاده (+۱۸)');
        } else if (days <= 7) {
          score += 9;
          factors.add('موعد برنامه ' + (plan['title'] ?? '').toString() +
              ' در ' + days.toString() + ' روز آینده است (+۹)');
        }
      }

      final missing = <String>[
        if (_isBlank(asset['manufacturer'])) 'سازنده',
        if (_isBlank(asset['model'])) 'مدل',
        if (_isBlank(asset['serialNumber'])) 'شماره سریال',
        if (_isBlank(asset['tagNumber'])) 'تگ تجهیز',
      ];
      final bounded = score.clamp(0, 100).toInt();
      final level = bounded >= 70
          ? 'بحرانی'
          : bounded >= 48
              ? 'بالا'
              : bounded >= 25
                  ? 'متوسط'
                  : 'پایین';
      assessments.add(AssetRiskAssessment(
        asset: asset,
        score: bounded,
        level: level,
        factors: factors,
        openOrderCount: relatedOrders.length,
        overduePlanCount: overdueCount,
        missingIdentityFields: missing.length,
      ));
    }
    assessments.sort((a, b) => b.score.compareTo(a.score));
    return MaintenanceInsightSnapshot(
      generatedAt: now,
      activeAssets: activeAssets,
      openOrders: openOrders,
      duePlans: duePlans,
      autoGenerationEligiblePlans: autoGenerationEligiblePlans,
      risks: assessments,
      criticalOpenOrders: criticalOpenOrders,
      unassignedOrders: unassignedOrders,
      overduePlans: overduePlans,
      highRiskAssets: assessments.where((item) => item.level == 'بالا').toList(growable: false),
      mediumRiskAssets: assessments.where((item) => item.level == 'متوسط').toList(growable: false),
      lowRiskAssets: assessments.where((item) => item.level == 'پایین').toList(growable: false),
      incompleteAssets: assessments.where((item) => item.missingIdentityFields > 0).toList(growable: false),
      completedBreakdownOrders: completedBreakdownOrders,
      completedBreakdownOrdersWithDuration: completedBreakdownOrdersWithDuration,
      completedBreakdownOrdersWithoutDuration: completedBreakdownOrdersWithoutDuration,
    );
  }

  String answerLocally(String question) {
    final q = question.toLowerCase();
    final top = risks.take(3).toList(growable: false);
    if (q.contains('mttr') ||
        q.contains('mtbf') ||
        q.contains('availability') ||
        q.contains('دسترس‌پذیری') ||
        q.contains('میانگین زمان تعمیر') ||
        q.contains('زمان تعمیر') ||
        q.contains('قابلیت اطمینان')) {
      final average = averageRecordedRepairMinutes;
      final durationSummary = average == null
          ? 'میانگین مدت واقعی تعمیر قابل محاسبه نیست؛ در داده‌های فعلی دستورکار اصلاحی/اضطراری خاتمه‌یافته با مدت واقعی مثبت وجود ندارد.'
          : 'میانگین مدت واقعی ثبت‌شده در ' +
              completedBreakdownOrdersWithDuration.length.toString() +
              ' دستورکار اصلاحی/اضطراری تکمیل‌شده: ' +
              (average / 60).toStringAsFixed(1) +
              ' ساعت (' +
              average.toStringAsFixed(0) +
              ' دقیقه).';
      return durationSummary +
          '\n• ' +
          completedBreakdownOrdersWithoutDuration.toString() +
          ' دستورکار تکمیل‌شده فاقد مدت واقعی معتبر است.' +
          '\n• این مقدار فقط در صورت انطباق ActualDurationMinutes با تعریف مصوب زمان تعمیر فعال، می‌تواند MTTR تلقی شود.' +
          '\n• MTBF و Availability فعلاً قابل محاسبه معتبر نیستند؛ ساعت کارکرد تجمعی، تعریف خرابی و زمان‌های توقف/انتظار در داده موجود نیست.';
    }
    if (q.contains('ریسک') || q.contains('خطر') || q.contains('بحرانی') || q.contains('سلامت')) {
      if (top.isEmpty) return 'هنوز دارایی فعالی در بانک تجهیزات ثبت نشده است؛ بعد از ورود تجهیزات می‌توانم ریسک آن‌ها را با توجه به داده‌های موجود ارزیابی کنم.';
      final lines = top.map((item) =>
          '• ' + item.assetName + ' (' + item.assetCode + ') — امتیاز ریسک ' +
          item.score.toString() + ' از ۱۰۰، سطح ' + item.level +
          '. دلیل اصلی: ' + item.factors.take(2).join('؛ ')).join('\n');
      return 'اولویت ارزیابی تجهیزات بر اساس داده‌های فعلی:\n' + lines +
          '\n\nاین امتیاز یک غربالگری قابل‌توضیح بر پایه بحرانیّت، دستورکارهای باز و موعدهای PM است؛ جایگزین FMEA، RBI یا اندازه‌گیری وضعیت واقعی تجهیز نیست.';
    }
    if (q.contains('سررسید') || q.contains('pm') || q.contains('نگهداری') || q.contains('هفته') || q.contains('برنامه')) {
      final late = overduePlans.length;
      final due = duePlans.length;
      return 'در فهرست دریافت‌شده ' + due.toString() +
          ' برنامه در محدوده سررسید/Lead Time وجود دارد؛ از این تعداد ' +
          late.toString() +
          ' برنامه از تاریخ موعد عبور کرده‌اند و ' +
          autoGenerationEligibleCount.toString() +
          ' برنامه گزینه تولید خودکار دارند. پیش از اجرا، تناوب‌های قانونی و دستورالعمل سازنده باید تأیید شده باشند.';
    }
    if (q.contains('تعمیر') || q.contains('دستورکار') || q.contains('تکنسین') || q.contains('مسئول')) {
      return 'وضعیت صف تعمیرات: ' + openOrders.length.toString() +
          ' دستورکار باز، ' + criticalOpenOrders.length.toString() +
          ' دستورکار با اولویت بحرانی یا اضطراری، و ' +
          unassignedOrders.length.toString() +
          ' دستورکار بدون مسئول ثبت‌شده. پیشنهاد من: ابتدا موارد اضطراری و بحرانی را بازبینی و سپس کارهای بدون مسئول را تعیین تکلیف کنید.';
    }
    if (q.contains('اطلاعات') || q.contains('شناسنامه') || q.contains('ناقص')) {
      return incompleteAssets.length.toString() +
          ' تجهیز حداقل یکی از فیلدهای سازنده، مدل، شماره سریال یا تگ را ندارد. تکمیل این موارد برای قابلیت ردیابی قطعه، سوابق تعمیر و کنترل اصالت تجهیز مهم است.';
    }
    return 'خلاصه فعلی: ' + totalAssets.toString() + ' تجهیز فعال، ' +
        openOrders.length.toString() + ' دستورکار باز، ' +
        duePlans.length.toString() + ' برنامه در محدوده سررسید و ' +
        highRiskCount.toString() +
        ' تجهیز با سطح ریسک بالا یا بحرانی. می‌توانی درباره ریسک تجهیزات، دستورکارها، سررسید PM یا کیفیت شناسنامه سؤال کنی.';
  }
}

String _value(Object? value) => (value ?? '').toString().trim().toLowerCase();

bool _isBlank(Object? value) => value == null || value.toString().trim().isEmpty;

DateTime? _date(Object? value) {
  if (value is DateTime) return value;
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
