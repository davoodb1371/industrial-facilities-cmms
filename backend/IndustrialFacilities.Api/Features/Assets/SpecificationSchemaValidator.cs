using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace IndustrialFacilities.Api.Features.Assets;

public static partial class SpecificationSchemaValidator
{
    private static readonly HashSet<string> SupportedTypes =
        ["text", "decimal", "integer", "boolean", "date", "enum"];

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
            if (required && !values.TryGetProperty(code, out _))
            {
                error = $"Required specification '{code}' is missing.";
                return false;
            }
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
