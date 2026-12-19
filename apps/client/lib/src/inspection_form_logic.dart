/// Shared rules for conditional inspection and execution-form fields.
class InspectionFormLogic {
  static bool isVisible(
    Map<String, dynamic> field,
    Map<String, dynamic> values,
  ) {
    final parent = field['conditionalOnField']?.toString();
    if (parent == null || parent.isEmpty) return true;
    if (!values.containsKey(parent) || values[parent] == null) return false;

    final configuredValues = field['conditionalOnValues'];
    final expected = configuredValues is List
        ? configuredValues.map((value) => value.toString()).toList()
        : <String>[
            if (field['conditionalOnValue'] != null)
              field['conditionalOnValue'].toString(),
          ];
    if (expected.isEmpty) return false;
    return expected.contains(values[parent].toString());
  }

  static bool isRequired(
    Map<String, dynamic> field,
    Map<String, dynamic> values,
  ) =>
      field['required'] == true ||
      (field['conditionalRequired'] == true && isVisible(field, values));

  /// Human-readable labels for legacy inspection values.
  /// Persisted values remain unchanged for compatibility with existing forms.
  static String inspectionStateLabel(Object? value) {
    switch (value?.toString()) {
      case 'مطلوب':
        return 'قبول';
      case 'نامطلوب':
        return 'مردود';
      case 'قابل اعمال نیست':
        return 'نامرتبط';
      default:
        return value?.toString() ?? 'ثبت نشده';
    }
  }

  static bool isInspectionFailure(Object? value) =>
      value?.toString() == 'نامطلوب';

  static bool isInspectionPass(Object? value) =>
      value?.toString() == 'مطلوب';

  static bool hasAnswer(Object? value) {
    if (value == null) return false;
    if (value is String) return value.trim().isNotEmpty;
    // Explicit false is a valid, user-selected answer for a boolean field.
    return true;
  }

  static List<Map<String, dynamic>> visibleFields(
    List<Map<String, dynamic>> fields,
    Map<String, dynamic> values,
  ) =>
      fields.where((field) => isVisible(field, values)).toList(growable: false);

  static int requiredFieldCount(
    List<Map<String, dynamic>> fields,
    Map<String, dynamic> values,
  ) =>
      fields
          .where((field) => isVisible(field, values) && isRequired(field, values))
          .length;

  static int completedRequiredCount(
    List<Map<String, dynamic>> fields,
    Map<String, dynamic> values,
  ) =>
      fields
          .where((field) =>
              isVisible(field, values) &&
              isRequired(field, values) &&
              hasAnswer(values[field['code'].toString()]))
          .length;
  /// Backward-compatible technician guidance for older and custom templates.
  /// New catalog items should provide a richer executionGuide in their schema.
  static Map<String, dynamic> executionGuideFor(
    Map<String, dynamic> field,
  ) {
    final raw = field['executionGuide'];
    if (raw is Map) return Map<String, dynamic>.from(raw);

    final label = field['label']?.toString() ?? 'این فعالیت';
    final instruction = field['instruction']?.toString().trim() ?? '';
    final criteria = field['acceptanceCriteria']?.toString().trim() ?? '';
    final unit = field['unit']?.toString().trim() ?? '';
    final isMeasurement = field['responseStyle'] == 'measurement' ||
        field['dataType'] == 'decimal' ||
        field['dataType'] == 'integer';

    return {
      'purpose': 'اجرای قابل تکرار فعالیت و ثبت نتیجه قابل ردیابی: $label',
      'steps': [
        if (instruction.isNotEmpty) instruction,
        'تگ تجهیز و محل دقیق انجام فعالیت را با شناسنامه/نقشه تطبیق دهید.',
        'فعالیت را فقط در شرایط ایمن و با صلاحیت/مجوز لازم انجام دهید؛ سپس نتیجه را با مرجع فنی همان تجهیز مقایسه کنید.',
      ],
      'record': [
        'تگ تجهیز، محل دقیق، تاریخ/زمان و شرایط بهره‌برداری را ثبت کنید.',
        if (isMeasurement)
          'مقدار واقعی، واحد${unit.isEmpty ? '' : ' ($unit)'}، شناسه ابزار و وضعیت کالیبراسیون را ثبت کنید.'
        else
          'نتیجه، شرح مشاهده و وضعیت قبول/مردود/نامرتبط را ثبت کنید.',
        if (criteria.isNotEmpty) 'معیار مقایسه: $criteria',
      ],
      'tools': [
        'دستورالعمل/نقشه تجهیز و ابزار مناسب فعالیت؛ ابزار اندازه‌گیری باید کالیبراسیون معتبر داشته باشد.',
      ],
      'safety': [
        'PPE، مجوز کار، LOTO و کنترل انرژی‌های ذخیره‌شده را طبق روش مصوب سایت بررسی کنید.',
        'هیچ قطعه، حفاظ یا اتصال را در وضعیت ناایمن باز یا دستکاری نکنید.',
      ],
      'evidence': [
        'در صورت مشاهده عیب یا انجام تعمیر، عکس واضح از محل/قطعه و مدارک مربوط را پیوست کنید.',
      ],
      'stop': [
        'در صورت خطر فوری، نبود مجوز/صلاحیت، ابهام روش یا نبود معیار فنی معتبر، کار را متوقف و به سرپرست/مهندس مسئول ارجاع دهید.',
      ],
      'reference':
          'مرجع اصلی: دستورالعمل OEM همان مدل/سریال، دیتاشیت تجهیز و روش کنترل‌شده سایت؛ حد عددی عمومی اعمال نکنید.',
    };
  }

}
