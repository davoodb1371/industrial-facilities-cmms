using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using IndustrialFacilities.Api.Features.Forms;
using IndustrialFacilities.Api.Security;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class FormManagementTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);
    private readonly ApiFactory _factory;
    private HttpClient _client = null!;

    public FormManagementTests(ApiFactory factory) => _factory = factory;

    public async Task InitializeAsync()
    {
        await _factory.ResetDatabaseAsync();
        _client = _factory.CreateAuthenticatedClient();
    }

    public Task DisposeAsync()
    {
        _client.Dispose();
        return Task.CompletedTask;
    }

    [Fact]
    public async Task Form_template_versions_are_published_and_previous_version_is_deactivated()
    {
        var first = await CreateTemplateAsync("PM-CHECK");
        Assert.Equal(1, first.Version);
        Assert.True(first.IsActive);

        var second = await CreateTemplateAsync("PM-CHECK");
        Assert.Equal(2, second.Version);
        Assert.True(second.IsActive);

        using var listResponse = await _client.GetAsync("/api/v1/forms/templates");
        Assert.Equal(HttpStatusCode.OK, listResponse.StatusCode);
        var active = await listResponse.Content.ReadFromJsonAsync<List<FormTemplateResponse>>(JsonOptions);
        Assert.NotNull(active);
        var onlyActive = Assert.Single(active);
        Assert.Equal(second.Id, onlyActive.Id);

        using var allResponse = await _client.GetAsync("/api/v1/forms/templates?includeInactive=true");
        var all = await allResponse.Content.ReadFromJsonAsync<List<FormTemplateResponse>>(JsonOptions);
        Assert.NotNull(all);
        Assert.Equal(2, all.Count);
        Assert.Contains(all, x => x.Version == 1 && !x.IsActive);
    }

    [Fact]
    public async Task Form_submission_validates_required_fields_and_is_tenant_scoped()
    {
        var template = await CreateTemplateAsync("INSPECTION");
        using var invalidResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                workOrderId = (Guid?)null,
                values = new { notes = "No inspection result" }
            });
        Assert.Equal(HttpStatusCode.BadRequest, invalidResponse.StatusCode);

        using var response = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                workOrderId = (Guid?)null,
                values = new { result = "pass", notes = "All checks passed" }
            });

        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var created = await response.Content.ReadFromJsonAsync<FormSubmissionResponse>(JsonOptions);
        Assert.NotNull(created);
        Assert.Equal(template.Id, created.TemplateId);
        Assert.Equal(1, created.TemplateVersion);
        Assert.Equal("pass", created.Values.GetProperty("result").GetString());
        Assert.Equal("result", created.SchemaSnapshot.GetProperty("fields")[0].GetProperty("code").GetString());

        using var otherTenant = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var hiddenResponse = await otherTenant.GetAsync($"/api/v1/forms/submissions/{created.Id}");
        Assert.Equal(HttpStatusCode.NotFound, hiddenResponse.StatusCode);

        using var otherListResponse = await otherTenant.GetAsync("/api/v1/forms/submissions");
        var otherSubmissions = await otherListResponse.Content.ReadFromJsonAsync<List<FormSubmissionResponse>>(JsonOptions);
        Assert.NotNull(otherSubmissions);
        Assert.Empty(otherSubmissions);
    }

    [Fact]
    public async Task Inspection_checklist_requires_a_finding_when_a_point_is_nonconforming()
    {
        using var templateResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/templates",
            new
            {
                code = "INSPECTION-CONDITIONAL",
                title = "Inspection checklist with conditional finding",
                category = "inspection",
                description = "Checklist metadata and conditional findings",
                schema = new
                {
                    kind = "inspection-checklist",
                    applicableAssetTypeCodes = Array.Empty<string>(),
                    fields = new object[]
                    {
                        new
                        {
                            code = "guardCondition",
                            label = "Guard condition",
                            dataType = "enum",
                            options = new[] { "مطلوب", "نامطلوب", "قابل اعمال نیست" },
                            required = true,
                            responseStyle = "inspection-state",
                            severity = "critical",
                            instruction = "Inspect the guard visually.",
                            acceptanceCriteria = "Guard is present and secure.",
                            noteField = "guardFinding",
                            noteRequiredFor = new[] { "نامطلوب" }
                        },
                        new
                        {
                            code = "guardFinding",
                            label = "Finding and proposed action",
                            dataType = "text",
                            required = false,
                            conditionalOnField = "guardCondition",
                            conditionalOnValue = "نامطلوب",
                            conditionalRequired = true
                        },
                        new
                        {
                            code = "workingPressure",
                            label = "Working pressure",
                            dataType = "decimal",
                            required = false,
                            responseStyle = "measurement",
                            unit = "bar",
                            instruction = "Record stable outlet pressure.",
                            acceptanceCriteria = "Compare with OEM and site approved operating limits."
                        }
                    }
                }
            });
        Assert.Equal(HttpStatusCode.Created, templateResponse.StatusCode);
        var template = await templateResponse.Content.ReadFromJsonAsync<FormTemplateResponse>(JsonOptions);
        Assert.NotNull(template);

        using var missingFinding = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                workOrderId = (Guid?)null,
                values = new { guardCondition = "نامطلوب" }
            });
        Assert.Equal(HttpStatusCode.BadRequest, missingFinding.StatusCode);

        using var recordedFinding = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                workOrderId = (Guid?)null,
                values = new
                {
                    guardCondition = "نامطلوب",
                    guardFinding = "Guard fasteners are loose; isolate and raise a corrective work order.",
                    workingPressure = 6.5m
                }
            });
        Assert.Equal(HttpStatusCode.Created, recordedFinding.StatusCode);

        using var acceptedPoint = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                workOrderId = (Guid?)null,
                values = new { guardCondition = "مطلوب" }
            });
        Assert.Equal(HttpStatusCode.Created, acceptedPoint.StatusCode);
    }

    [Fact]
    public async Task Equipment_scoped_checklist_rejects_missing_or_mismatched_asset()
    {
        using var familyResponse = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "ROT", name = "Rotating equipment" });
        Assert.Equal(HttpStatusCode.Created, familyResponse.StatusCode);
        using var familyDocument = JsonDocument.Parse(
            await familyResponse.Content.ReadAsStringAsync());
        var familyId = familyDocument.RootElement.GetProperty("id").GetGuid();

        using var typeResponse = await _client.PostAsJsonAsync(
            $"/api/v1/asset-families/{familyId}/types",
            new
            {
                code = "CENTRIFUGAL-PUMP",
                name = "Centrifugal pump",
                specificationSchema = new { fields = Array.Empty<object>() }
            });
        Assert.Equal(HttpStatusCode.Created, typeResponse.StatusCode);
        using var typeDocument = JsonDocument.Parse(
            await typeResponse.Content.ReadAsStringAsync());
        var assetTypeId = typeDocument.RootElement.GetProperty("id").GetGuid();

        using var assetResponse = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "P-INS-001",
                name = "Inspection test pump",
                siteId = ApiFactory.SiteA,
                assetTypeId,
                manufacturer = "Test OEM",
                model = "CP-1",
                status = "inService",
                criticality = "high",
                specifications = new { }
            });
        Assert.Equal(HttpStatusCode.Created, assetResponse.StatusCode);
        using var assetDocument = JsonDocument.Parse(
            await assetResponse.Content.ReadAsStringAsync());
        var assetId = assetDocument.RootElement.GetProperty("id").GetGuid();

        using var templateResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/templates",
            new
            {
                code = "INSPECTION-SCREW-COMPRESSOR",
                title = "Screw compressor inspection",
                category = "inspection",
                schema = new
                {
                    kind = "inspection-checklist",
                    applicableAssetTypeCodes = new[] { "SCREW-COMPRESSOR" },
                    fields = Array.Empty<object>()
                }
            });
        Assert.Equal(HttpStatusCode.Created, templateResponse.StatusCode);
        var template = await templateResponse.Content.ReadFromJsonAsync<FormTemplateResponse>(JsonOptions);
        Assert.NotNull(template);

        using var missingAsset = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                workOrderId = (Guid?)null,
                values = new { }
            });
        Assert.Equal(HttpStatusCode.BadRequest, missingAsset.StatusCode);

        using var mismatchedAsset = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId,
                workOrderId = (Guid?)null,
                values = new { }
            });
        Assert.Equal(HttpStatusCode.BadRequest, mismatchedAsset.StatusCode);

        using var compressorFamilyResponse = await _client.PostAsJsonAsync(
            "/api/v1/asset-families",
            new { code = "AIR", name = "Compressed air equipment" });
        Assert.Equal(HttpStatusCode.Created, compressorFamilyResponse.StatusCode);
        using var compressorFamilyDocument = JsonDocument.Parse(
            await compressorFamilyResponse.Content.ReadAsStringAsync());
        var compressorFamilyId = compressorFamilyDocument.RootElement.GetProperty("id").GetGuid();

        using var compressorTypeResponse = await _client.PostAsJsonAsync(
            $"/api/v1/asset-families/{compressorFamilyId}/types",
            new
            {
                code = "SCREW-COMPRESSOR",
                name = "Screw compressor",
                specificationSchema = new { fields = Array.Empty<object>() }
            });
        Assert.Equal(HttpStatusCode.Created, compressorTypeResponse.StatusCode);
        using var compressorTypeDocument = JsonDocument.Parse(
            await compressorTypeResponse.Content.ReadAsStringAsync());
        var compressorTypeId = compressorTypeDocument.RootElement.GetProperty("id").GetGuid();

        using var compressorAssetResponse = await _client.PostAsJsonAsync(
            "/api/v1/assets",
            new
            {
                code = "C-INS-001",
                name = "Inspection test compressor",
                siteId = ApiFactory.SiteA,
                assetTypeId = compressorTypeId,
                manufacturer = "Test OEM",
                model = "SC-1",
                status = "inService",
                criticality = "high",
                specifications = new { }
            });
        Assert.Equal(HttpStatusCode.Created, compressorAssetResponse.StatusCode);
        using var compressorAssetDocument = JsonDocument.Parse(
            await compressorAssetResponse.Content.ReadAsStringAsync());
        var compressorAssetId = compressorAssetDocument.RootElement.GetProperty("id").GetGuid();

        using var compatibleAsset = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId = compressorAssetId,
                workOrderId = (Guid?)null,
                values = new { }
            });
        Assert.Equal(HttpStatusCode.Created, compatibleAsset.StatusCode);

        var unrelatedTemplate = await CreateTemplateAsync("PM-UNLINKED");
        using var equipmentTemplatesResponse = await _client.GetAsync(
            "/api/v1/forms/templates?assetId=" + compressorAssetId);
        Assert.Equal(HttpStatusCode.OK, equipmentTemplatesResponse.StatusCode);
        var equipmentTemplates = await equipmentTemplatesResponse.Content
            .ReadFromJsonAsync<List<FormTemplateResponse>>(JsonOptions);
        Assert.NotNull(equipmentTemplates);
        var onlyLinkedTemplate = Assert.Single(equipmentTemplates);
        Assert.Equal(template.Id, onlyLinkedTemplate.Id);
        Assert.DoesNotContain(equipmentTemplates, item => item.Id == unrelatedTemplate.Id);

        using var unknownAssetResponse = await _client.GetAsync(
            "/api/v1/forms/templates?assetId=" + Guid.NewGuid());
        Assert.Equal(HttpStatusCode.NotFound, unknownAssetResponse.StatusCode);
    }

    [Fact]
    public async Task Form_submissions_can_be_filtered_by_linked_work_order()
    {
        var template = await CreateTemplateAsync("WO-CHECKLIST");
        using var orderResponse = await _client.PostAsJsonAsync(
            "/api/v1/work-orders",
            new
            {
                workOrderNumber = "WO-FORM-" + Guid.NewGuid().ToString("N")[..8],
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                title = "Pump overhaul inspection",
                description = "Checklist linked to work order",
                workOrderType = "overhaul",
                priority = "high",
                scheduledStartAtUtc = (DateTimeOffset?)null,
                dueAtUtc = (DateTimeOffset?)null
            });
        Assert.Equal(HttpStatusCode.Created, orderResponse.StatusCode);
        using var orderDocument = JsonDocument.Parse(await orderResponse.Content.ReadAsStringAsync());
        var workOrderId = orderDocument.RootElement.GetProperty("id").GetGuid();

        using var submitResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId = template.Id,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                workOrderId,
                values = new { result = "pass", notes = "All overhaul checks recorded" }
            });
        Assert.Equal(HttpStatusCode.Created, submitResponse.StatusCode);

        using var filteredResponse = await _client.GetAsync(
            "/api/v1/forms/submissions?workOrderId=" + workOrderId);
        Assert.Equal(HttpStatusCode.OK, filteredResponse.StatusCode);
        var filtered = await filteredResponse.Content
            .ReadFromJsonAsync<List<FormSubmissionResponse>>(JsonOptions);
        var submission = Assert.Single(filtered!);
        Assert.Equal(workOrderId, submission.WorkOrderId);
    }

    [Fact]
    public async Task Asset_viewer_can_read_forms_but_cannot_publish_templates()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.AssetViewer);

        using var listResponse = await _client.GetAsync("/api/v1/forms/templates");
        Assert.Equal(HttpStatusCode.OK, listResponse.StatusCode);

        using var createResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/templates",
            TemplateBody("VIEW-ONLY"));
        Assert.Equal(HttpStatusCode.Forbidden, createResponse.StatusCode);
    }

    [Fact]
    public async Task Form_schema_rejects_duplicate_or_unsupported_fields()
    {
        using var duplicateResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/templates",
            new
            {
                code = "BAD-FORM",
                title = "Invalid form",
                category = "inspection",
                description = (string?)null,
                schema = new
                {
                    fields = new object[]
                    {
                        new { code = "result", label = "Result", dataType = "text" },
                        new { code = "result", label = "Duplicate", dataType = "text" }
                    }
                }
            });
        Assert.Equal(HttpStatusCode.BadRequest, duplicateResponse.StatusCode);

        using var unsupportedResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/templates",
            new
            {
                code = "BAD-FORM-2",
                title = "Invalid form",
                category = "inspection",
                description = (string?)null,
                schema = new { fields = new[] { new { code = "drawing", label = "Drawing", dataType = "file" } } }
            });
        Assert.Equal(HttpStatusCode.BadRequest, unsupportedResponse.StatusCode);
    }


    [Fact]
    public async Task Repeating_same_form_submission_key_replays_original_submission_without_duplicate()
    {
        var template = await CreateTemplateAsync("IDEMPOTENT-FORM");
        var key = "form-submit-" + Guid.NewGuid().ToString("N");
        using var firstRequest = CreateIdempotentSubmissionRequest(key, template.Id, "pass", ApiFactory.SiteA);
        using var firstResponse = await _client.SendAsync(firstRequest);
        Assert.Equal(HttpStatusCode.Created, firstResponse.StatusCode);
        var first = await firstResponse.Content.ReadFromJsonAsync<FormSubmissionResponse>(JsonOptions);
        Assert.NotNull(first);

        using var retryRequest = CreateIdempotentSubmissionRequest(key, template.Id, "pass", ApiFactory.SiteA);
        using var retryResponse = await _client.SendAsync(retryRequest);
        Assert.Equal(HttpStatusCode.Created, retryResponse.StatusCode);
        Assert.True(retryResponse.Headers.Contains("Idempotency-Replayed"));
        var replayed = await retryResponse.Content.ReadFromJsonAsync<FormSubmissionResponse>(JsonOptions);
        Assert.NotNull(replayed);
        Assert.Equal(first.Id, replayed.Id);

        using var listResponse = await _client.GetAsync("/api/v1/forms/submissions");
        Assert.Equal(HttpStatusCode.OK, listResponse.StatusCode);
        var submissions = await listResponse.Content.ReadFromJsonAsync<List<FormSubmissionResponse>>(JsonOptions);
        Assert.NotNull(submissions);
        Assert.Single(submissions, item => item.Id == first.Id);
    }

    [Fact]
    public async Task Idempotency_keys_are_scoped_to_the_authenticated_tenant()
    {
        var tenantATemplate = await CreateTemplateAsync("TENANT-A-IDEM");
        var tenantB = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using (tenantB)
        {
            using var tenantBTemplateResponse = await tenantB.PostAsJsonAsync(
                "/api/v1/forms/templates",
                TemplateBody("TENANT-B-IDEM"));
            Assert.Equal(HttpStatusCode.Created, tenantBTemplateResponse.StatusCode);
            var tenantBTemplate = await tenantBTemplateResponse.Content.ReadFromJsonAsync<FormTemplateResponse>(JsonOptions);
            Assert.NotNull(tenantBTemplate);

            var sharedKey = "tenant-scope-" + Guid.NewGuid().ToString("N");
            using var tenantARequest = CreateIdempotentSubmissionRequest(sharedKey, tenantATemplate.Id, "pass", ApiFactory.SiteA);
            using var tenantAResponse = await _client.SendAsync(tenantARequest);
            Assert.Equal(HttpStatusCode.Created, tenantAResponse.StatusCode);
            var tenantAResult = await tenantAResponse.Content.ReadFromJsonAsync<FormSubmissionResponse>(JsonOptions);
            Assert.NotNull(tenantAResult);

            using var tenantBRequest = CreateIdempotentSubmissionRequest(sharedKey, tenantBTemplate.Id, "pass", ApiFactory.SiteB);
            using var tenantBResponse = await tenantB.SendAsync(tenantBRequest);
            Assert.Equal(HttpStatusCode.Created, tenantBResponse.StatusCode);
            var tenantBResult = await tenantBResponse.Content.ReadFromJsonAsync<FormSubmissionResponse>(JsonOptions);
            Assert.NotNull(tenantBResult);

            Assert.NotEqual(tenantAResult.Id, tenantBResult.Id);

            using var tenantAList = await _client.GetAsync("/api/v1/forms/submissions");
            using var tenantBList = await tenantB.GetAsync("/api/v1/forms/submissions");
            var tenantASubmissions = await tenantAList.Content.ReadFromJsonAsync<List<FormSubmissionResponse>>(JsonOptions);
            var tenantBSubmissions = await tenantBList.Content.ReadFromJsonAsync<List<FormSubmissionResponse>>(JsonOptions);
            Assert.NotNull(tenantASubmissions);
            Assert.NotNull(tenantBSubmissions);
            Assert.Contains(tenantASubmissions, item => item.Id == tenantAResult.Id);
            Assert.DoesNotContain(tenantASubmissions, item => item.Id == tenantBResult.Id);
            Assert.Contains(tenantBSubmissions, item => item.Id == tenantBResult.Id);
            Assert.DoesNotContain(tenantBSubmissions, item => item.Id == tenantAResult.Id);
        }
    }

    private static HttpRequestMessage CreateIdempotentSubmissionRequest(
        string key,
        Guid templateId,
        string result,
        Guid siteId)
    {
        var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/forms/submissions")
        {
            Content = JsonContent.Create(new
            {
                templateId,
                siteId,
                assetId = (Guid?)null,
                workOrderId = (Guid?)null,
                values = new { result, notes = "Submitted once through the technician offline outbox" }
            })
        };
        request.Headers.Add("Idempotency-Key", key);
        return request;
    }

    private static object TemplateBody(string code) => new
    {
        code,
        title = "Pump inspection checklist",
        category = "inspection",
        description = "Controlled inspection form",
        schema = new
        {
            fields = new object[]
            {
                new
                {
                    code = "result",
                    label = "Inspection result",
                    dataType = "enum",
                    options = new[] { "pass", "fail" },
                    required = true
                },
                new
                {
                    code = "notes",
                    label = "Notes",
                    dataType = "text",
                    required = false
                }
            }
        }
    };

    private async Task<FormTemplateResponse> CreateTemplateAsync(string code)
    {
        using var response = await _client.PostAsJsonAsync(
            "/api/v1/forms/templates",
            TemplateBody(code));
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var created = await response.Content.ReadFromJsonAsync<FormTemplateResponse>(JsonOptions);
        Assert.NotNull(created);
        return created;
    }
}
