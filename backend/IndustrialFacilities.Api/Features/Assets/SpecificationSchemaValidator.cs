using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace IndustrialFacilities.Api.Features.Assets;

public static partial class SpecificationSchemaValidator
{
    private static readonly HashSet<string> SupportedTypes =
        ["text", "decimal", "integer", "boolean", "date", "enum"];

    private static readonly HashSet<string> SupportedSeverities =
        ["minor", "major", "critical"];

    public static bool TryValidateSchema(JsonElement schema, out string? error)
    {
        error = null;

        if (schema.ValueKind != JsonValueKind.Object ||
            !schema.TryGetProperty("fields", out var fields) ||
            fields.ValueKind != JsonValueKind.Array)
        {
            error = "Specification schema must be an object containing a fields array.";
            return false;
        }

        if (schema.TryGetProperty("applicableAssetTypeCodes", out var applicableTypes))
        {
            if (applicableTypes.ValueKind != JsonValueKind.Array ||
                applicableTypes.EnumerateArray().Any(item =>
                    item.ValueKind != JsonValueKind.String ||
                    string.IsNullOrWhiteSpace(item.GetString()) ||
                    item.GetString()!.Length > 40) ||
                applicableTypes.EnumerateArray()
                    .Select(item => item.GetString()!.Trim())
                    .Distinct(StringComparer.OrdinalIgnoreCase)
                    .Count() != applicableTypes.GetArrayLength())
            {
                error = "applicableAssetTypeCodes must be an array of unique equipment type codes; an empty array means all equipment types.";
                return false;
            }
        }

        var codes = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var field in fields.EnumerateArray())
        {
            if (field.ValueKind != JsonValueKind.Object ||
                !TryGetString(field, "code", out var code) ||
                !CodeRegex().IsMatch(code) ||
                !TryGetString(field, "label", out _) ||
                !TryGetString(field, "dataType", out var dataType))
            {
                error = "Each specification field requires a valid code, label and dataType.";
                return false;
            }

            if (!codes.Add(code))
            {
                error = $"Specification field code '{code}' is duplicated.";
                return false;
            }

            if (!SupportedTypes.Contains(dataType))
            {
                error = $"Specification field '{code}' uses unsupported dataType '{dataType}'.";
                return false;
            }

            if (dataType == "enum" &&
                (!field.TryGetProperty("options", out var options) ||
                 options.ValueKind != JsonValueKind.Array ||
                 options.GetArrayLength() == 0 ||
                 options.EnumerateArray().Any(option => option.ValueKind != JsonValueKind.String)))
            {
                error = $"Enum field '{code}' must define at least one string option.";
                return false;
            }

            if (!ValidateOptionalText(field, "section", 100, out error) ||
                !ValidateOptionalText(field, "instruction", 800, out error) ||
                !ValidateOptionalText(field, "unit", 24, out error) ||
                !ValidateOptionalText(field, "placeholder", 600, out error) ||
                !ValidateOptionalText(field, "acceptanceCriteria", 500, out error) ||
                !ValidateExecutionGuide(field, out error))
            {
                return false;
            }

            if (field.TryGetProperty("severity", out var severity) &&
                (severity.ValueKind != JsonValueKind.String ||
                 !SupportedSeverities.Contains(severity.GetString() ?? string.Empty)))
            {
                error = $"Field '{code}' has an unsupported severity. Use minor, major or critical.";
                return false;
            }

            if (field.TryGetProperty("conditionalRequired", out var conditionalRequired) &&
                conditionalRequired.ValueKind is not (JsonValueKind.True or JsonValueKind.False))
            {
                error = $"Field '{code}' conditionalRequired must be a boolean.";
                return false;
            }

            if (field.TryGetProperty("responseStyle", out var responseStyle))
            {
                if (responseStyle.ValueKind != JsonValueKind.String)
                {
                    error = $"Field '{code}' uses an invalid responseStyle.";
                    return false;
                }

                var style = responseStyle.GetString();
                if (style == "inspection-state")
                {
                    if (dataType != "enum" ||
                        !field.TryGetProperty("options", out var responseOptions) ||
                        responseOptions.ValueKind != JsonValueKind.Array ||
                        !responseOptions.EnumerateArray().Any(option => option.GetString() == "مطلوب") ||
                        !responseOptions.EnumerateArray().Any(option => option.GetString() == "نامطلوب") ||
                        !responseOptions.EnumerateArray().Any(option => option.GetString() == "قابل اعمال نیست") ||
                        !field.TryGetProperty("required", out var requiredPoint) ||
                        requiredPoint.ValueKind != JsonValueKind.True ||
                        !field.TryGetProperty("severity", out var pointSeverity) ||
                        pointSeverity.ValueKind != JsonValueKind.String ||
                        !SupportedSeverities.Contains(pointSeverity.GetString() ?? string.Empty) ||
                        !TryGetString(field, "instruction", out _) ||
                        !TryGetString(field, "acceptanceCriteria", out _))
                    {
                        error = $"Inspection point '{code}' must be mandatory, define all three outcomes, severity, instructions and acceptance criteria.";
                        return false;
                    }
                }
                else if (style == "measurement")
                {
                    if (dataType is not ("decimal" or "integer") ||
                        !TryGetString(field, "unit", out _) ||
                        !TryGetString(field, "instruction", out _) ||
                        !TryGetString(field, "acceptanceCriteria", out _))
                    {
                        error = $"Measurement field '{code}' must be numeric and define a unit, instruction and acceptance criteria.";
                        return false;
                    }
                }
                else
                {
                    error = $"Field '{code}' uses unsupported responseStyle '{style}'.";
                    return false;
                }
            }

            if (field.TryGetProperty("noteRequiredFor", out var noteRequiredFor) &&
                (noteRequiredFor.ValueKind != JsonValueKind.Array ||
                 noteRequiredFor.GetArrayLength() == 0 ||
                 noteRequiredFor.EnumerateArray().Any(option => option.ValueKind != JsonValueKind.String)))
            {
                error = $"Field '{code}' noteRequiredFor must be a non-empty array of strings.";
                return false;
            }

            if (field.TryGetProperty("conditionalOnValues", out var configuredValues) &&
                (configuredValues.ValueKind != JsonValueKind.Array ||
                 configuredValues.GetArrayLength() == 0 ||
                 configuredValues.EnumerateArray().Any(value =>
                     value.ValueKind != JsonValueKind.String ||
                     string.IsNullOrWhiteSpace(value.GetString())) ||
                 configuredValues.EnumerateArray()
                     .Select(value => value.GetString()!)
                     .Distinct(StringComparer.Ordinal)
                     .Count() != configuredValues.GetArrayLength()))
            {
                error = $"Field '{code}' conditionalOnValues must be a non-empty array of unique strings.";
                return false;
            }

            var hasConditionalParent = field.TryGetProperty("conditionalOnField", out var conditionalOnField);
            var isConditionallyRequired = field.TryGetProperty("conditionalRequired", out var conditionalRequiredValue) &&
                                          conditionalRequiredValue.ValueKind == JsonValueKind.True;
            var expectedConditionalValues = ConditionalValues(field);
            if ((hasConditionalParent &&
                 (conditionalOnField.ValueKind != JsonValueKind.String ||
                  expectedConditionalValues.Length == 0)) ||
                (isConditionallyRequired && !hasConditionalParent))
            {
                error = $"Field '{code}' must define a valid conditional parent and at least one conditional value when conditionalRequired is enabled.";
                return false;
            }
        }

        var definitions = fields.EnumerateArray().ToDictionary(
            field => field.GetProperty("code").GetString()!,
            field => field,
            StringComparer.OrdinalIgnoreCase);

        foreach (var field in definitions.Values)
        {
            var code = field.GetProperty("code").GetString()!;
            if (field.TryGetProperty("noteField", out var noteField))
            {
                if (noteField.ValueKind != JsonValueKind.String ||
                    !definitions.TryGetValue(noteField.GetString() ?? string.Empty, out var noteDefinition) ||
                    noteDefinition.GetProperty("dataType").GetString() != "text" ||
                    !noteDefinition.TryGetProperty("conditionalOnField", out var noteParent) ||
                    noteParent.ValueKind != JsonValueKind.String ||
                    !string.Equals(noteParent.GetString(), code, StringComparison.OrdinalIgnoreCase) ||
                    !field.TryGetProperty("noteRequiredFor", out var requiredFor) ||
                    requiredFor.ValueKind != JsonValueKind.Array ||
                    !field.TryGetProperty("options", out var parentOptions) ||
                    requiredFor.EnumerateArray().Any(requiredValue =>
                        requiredValue.ValueKind != JsonValueKind.String ||
                        !parentOptions.EnumerateArray().Any(option =>
                            option.GetString() == requiredValue.GetString())) ||
                    !ConditionalValues(noteDefinition).ToHashSet(StringComparer.Ordinal)
                        .SetEquals(requiredFor.EnumerateArray().Select(value => value.GetString() ?? string.Empty)))
                {
                    error = $"Inspection field '{code}' references an invalid note field or noteRequiredFor option.";
                    return false;
                }
            }

            if (field.TryGetProperty("conditionalOnField", out var parentCode))
            {
                var parentName = parentCode.GetString() ?? string.Empty;
                var expectedValues = ConditionalValues(field);
                if (!definitions.TryGetValue(parentName, out var parentDefinition) ||
                    parentDefinition.GetProperty("dataType").GetString() != "enum" ||
                    !parentDefinition.GetProperty("options").EnumerateArray().Select(option => option.GetString() ?? string.Empty)
                        .ToHashSet(StringComparer.Ordinal).IsSupersetOf(expectedValues))
                {
                    error = $"Conditional field '{code}' references an unknown parent field or option.";
                    return false;
                }
            }
        }

        return true;
    }

    public static bool TryValidateValues(
        JsonElement schema,
        JsonElement values,
        out string? error)
    {
        error = null;
        if (values.ValueKind != JsonValueKind.Object)
        {
            error = "Specifications must be a JSON object.";
            return false;
        }

        if (!TryValidateSchema(schema, out error))
        {
            return false;
        }

        var definitions = schema.GetProperty("fields")
            .EnumerateArray()
            .ToDictionary(
                field => field.GetProperty("code").GetString()!,
                field => field,
                StringComparer.OrdinalIgnoreCase);

        foreach (var value in values.EnumerateObject())
        {
            if (!definitions.TryGetValue(value.Name, out var definition))
            {
                error = $"Specification '{value.Name}' is not defined for this equipment type.";
                return false;
            }

            if (!MatchesType(definition, value.Value))
            {
                error = $"Specification '{value.Name}' does not match its declared dataType.";
                return false;
            }
        }

        foreach (var definition in definitions.Values)
        {
            var code = definition.GetProperty("code").GetString()!;
            var required = definition.TryGetProperty("required", out var requiredElement) &&
                           requiredElement.ValueKind == JsonValueKind.True;
            var conditionMatches = IsConditionSatisfied(definition, values);
            var conditionalRequired = definition.TryGetProperty("conditionalRequired", out var conditionalElement) &&
                                      conditionalElement.ValueKind == JsonValueKind.True &&
                                      conditionMatches;
            if ((required || conditionalRequired) && !values.TryGetProperty(code, out _))
            {
                error = $"Required specification '{code}' is missing.";
                return false;
            }

            if (definition.TryGetProperty("noteField", out var noteField) &&
                values.TryGetProperty(code, out var response) &&
                response.ValueKind == JsonValueKind.String &&
                definition.TryGetProperty("noteRequiredFor", out var noteRequiredFor) &&
                noteRequiredFor.EnumerateArray().Any(option => option.GetString() == response.GetString()))
            {
                var noteCode = noteField.GetString()!;
                if (!values.TryGetProperty(noteCode, out var note) ||
                    note.ValueKind != JsonValueKind.String ||
                    string.IsNullOrWhiteSpace(note.GetString()))
                {
                    error = $"A finding or action note is required for inspection point '{code}'.";
                    return false;
                }
            }
        }

        return true;
    }

    private static bool IsConditionSatisfied(JsonElement definition, JsonElement values)
    {
        if (!definition.TryGetProperty("conditionalOnField", out var parentCode) ||
            parentCode.ValueKind != JsonValueKind.String)
        {
            return false;
        }

        var expectedValues = ConditionalValues(definition);
        return expectedValues.Length > 0 &&
               values.TryGetProperty(parentCode.GetString()!, out var parentValue) &&
               parentValue.ValueKind == JsonValueKind.String &&
               expectedValues.Contains(parentValue.GetString() ?? string.Empty, StringComparer.Ordinal);
    }

    private static string[] ConditionalValues(JsonElement definition)
    {
        if (definition.TryGetProperty("conditionalOnValues", out var multiple) &&
            multiple.ValueKind == JsonValueKind.Array)
        {
            return multiple.EnumerateArray()
                .Where(value => value.ValueKind == JsonValueKind.String)
                .Select(value => value.GetString() ?? string.Empty)
                .Where(value => !string.IsNullOrWhiteSpace(value))
                .Distinct(StringComparer.Ordinal)
                .ToArray();
        }

        if (TryGetString(definition, "conditionalOnValue", out var single))
        {
            return [single];
        }

        return [];
    }

    private static bool ValidateExecutionGuide(JsonElement field, out string? error)
    {
        error = null;
        if (!field.TryGetProperty("executionGuide", out var guide)) return true;
        if (guide.ValueKind != JsonValueKind.Object)
        {
            error = "executionGuide must be an object.";
            return false;
        }

        foreach (var name in new[] { "purpose", "reference" })
        {
            if (guide.TryGetProperty(name, out var value) &&
                (value.ValueKind != JsonValueKind.String ||
                 (value.GetString()?.Length ?? 0) > 1600))
            {
                error = $"executionGuide.{name} must be a string of at most 1600 characters.";
                return false;
            }
        }

        foreach (var name in new[] { "steps", "tools", "record", "safety", "evidence", "stop" })
        {
            if (!guide.TryGetProperty(name, out var values)) continue;
            if (values.ValueKind != JsonValueKind.Array ||
                values.GetArrayLength() > 30 ||
                values.EnumerateArray().Any(value =>
                    value.ValueKind != JsonValueKind.String ||
                    string.IsNullOrWhiteSpace(value.GetString()) ||
                    (value.GetString()?.Length ?? 0) > 1600))
            {
                error = $"executionGuide.{name} must be an array of up to 30 non-empty strings (maximum 1600 characters each).";
                return false;
            }
        }

        return true;
    }

    private static bool ValidateOptionalText(
        JsonElement field,
        string name,
        int maximumLength,
        out string? error)
    {
        error = null;
        if (!field.TryGetProperty(name, out var value)) return true;
        if (value.ValueKind != JsonValueKind.String ||
            (value.GetString()?.Length ?? 0) > maximumLength)
        {
            error = $"Field metadata '{name}' must be a string of at most {maximumLength} characters.";
            return false;
        }

        return true;
    }

    private static bool MatchesType(JsonElement definition, JsonElement value)
    {
        var dataType = definition.GetProperty("dataType").GetString();
        return dataType switch
        {
            "text" => value.ValueKind == JsonValueKind.String,
            "decimal" => value.ValueKind == JsonValueKind.Number &&
                         value.TryGetDecimal(out _),
            "integer" => value.ValueKind == JsonValueKind.Number &&
                         value.TryGetDecimal(out var number) &&
                         decimal.Truncate(number) == number,
            "boolean" => value.ValueKind is JsonValueKind.True or JsonValueKind.False,
            "date" => value.ValueKind == JsonValueKind.String &&
                      DateOnly.TryParse(value.GetString(), CultureInfo.InvariantCulture, DateTimeStyles.None, out _),
            "enum" => value.ValueKind == JsonValueKind.String &&
                      definition.GetProperty("options")
                          .EnumerateArray()
                          .Any(option => string.Equals(option.GetString(), value.GetString(), StringComparison.Ordinal)),
            _ => false
        };
    }

    private static bool TryGetString(JsonElement element, string propertyName, out string value)
    {
        value = string.Empty;
        if (!element.TryGetProperty(propertyName, out var property) ||
            property.ValueKind != JsonValueKind.String)
        {
            return false;
        }

        value = property.GetString()?.Trim() ?? string.Empty;
        return value.Length > 0;
    }

    [GeneratedRegex("^[A-Za-z][A-Za-z0-9_]{0,63}$", RegexOptions.CultureInvariant)]
    private static partial Regex CodeRegex();
}
