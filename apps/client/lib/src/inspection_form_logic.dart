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
}
