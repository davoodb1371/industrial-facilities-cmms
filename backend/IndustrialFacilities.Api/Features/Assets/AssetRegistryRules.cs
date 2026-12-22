using System.Text.RegularExpressions;

namespace IndustrialFacilities.Api.Features.Assets;

public static partial class AssetRegistryRules
{
    public static string NormalizeCode(string value) => value.Trim().ToUpperInvariant();

    public static bool IsValidCode(string? value) =>
        !string.IsNullOrWhiteSpace(value) && CodeRegex().IsMatch(value.Trim());

    public static string? NormalizeOptional(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return null;
        }

        return value.Trim();
    }

    public static IResult Invalid(string field, string message) =>
        Results.ValidationProblem(new Dictionary<string, string[]>
        {
            [field] = [message]
        });

    public static IResult Conflict(string code, string message) =>
        Results.Conflict(new { code, message });

    [GeneratedRegex("^[A-Za-z0-9][A-Za-z0-9_-]{0,39}$", RegexOptions.CultureInvariant)]
    private static partial Regex CodeRegex();
}
