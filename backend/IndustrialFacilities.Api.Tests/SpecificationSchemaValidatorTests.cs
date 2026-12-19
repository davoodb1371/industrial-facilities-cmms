using System.Text.Json;
using IndustrialFacilities.Api.Features.Assets;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

public sealed class SpecificationSchemaValidatorTests
{
    [Fact]
    public void AcceptsMultiValueConditionalFindingAndGuideMetadata()
    {
        using var schema = JsonDocument.Parse("""
        {
          "fields": [
            {
              "code": "gaugeCondition",
              "label": "وضعیت فشارسنج",
              "dataType": "enum",
              "options": ["مطلوب", "نامطلوب", "قابل اعمال نیست"],
              "required": true,
              "responseStyle": "inspection-state",
              "severity": "critical",
              "instruction": "صفحه و قرائت را بررسی کنید.",
              "acceptanceCriteria": "با مرجع تجهیز مقایسه شود.",
              "noteField": "gaugeFinding",
              "noteRequiredFor": ["نامطلوب", "قابل اعمال نیست"],
              "executionGuide": {
                "steps": ["قرائت را از روبه‌رو انجام دهید."],
                "record": ["تگ، مقدار، واحد و زمان را ثبت کنید."],
                "safety": ["اتصال تحت فشار را باز نکنید."]
              }
            },
            {
              "code": "gaugeFinding",
              "label": "شرح یافته",
              "dataType": "text",
              "required": false,
              "conditionalOnField": "gaugeCondition",
              "conditionalOnValues": ["نامطلوب", "قابل اعمال نیست"],
              "conditionalRequired": true
            }
          ]
        }
        """);

        Assert.True(
            SpecificationSchemaValidator.TryValidateSchema(schema.RootElement, out var error),
            error);
    }

    [Fact]
    public void RequiresFindingForEitherConfiguredConditionalOutcome()
    {
        using var schema = JsonDocument.Parse("""
        {
          "fields": [
            {
              "code": "condition",
              "label": "وضعیت",
              "dataType": "enum",
              "options": ["مطلوب", "نامطلوب", "قابل اعمال نیست"],
              "required": true,
              "responseStyle": "inspection-state",
              "severity": "major",
              "instruction": "بررسی کنید.",
              "acceptanceCriteria": "طبق مرجع.",
              "noteField": "finding",
              "noteRequiredFor": ["نامطلوب", "قابل اعمال نیست"]
            },
            {
              "code": "finding",
              "label": "شرح یافته",
              "dataType": "text",
              "required": false,
              "conditionalOnField": "condition",
              "conditionalOnValues": ["نامطلوب", "قابل اعمال نیست"],
              "conditionalRequired": true
            }
          ]
        }
        """);

        using var failedValues = JsonDocument.Parse("""{"condition":"نامطلوب"}""");
        Assert.False(
            SpecificationSchemaValidator.TryValidateValues(
                schema.RootElement,
                failedValues.RootElement,
                out _));

        using var nonApplicableValues = JsonDocument.Parse("""{"condition":"قابل اعمال نیست"}""");
        Assert.False(
            SpecificationSchemaValidator.TryValidateValues(
                schema.RootElement,
                nonApplicableValues.RootElement,
                out _));

        using var completedValues = JsonDocument.Parse(
            """{"condition":"قابل اعمال نیست","finding":"این مورد برای این تجهیز کاربرد ندارد."}""");
        Assert.True(
            SpecificationSchemaValidator.TryValidateValues(
                schema.RootElement,
                completedValues.RootElement,
                out var error),
            error);
    }
}
