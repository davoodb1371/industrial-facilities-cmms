using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Domain.Entities;
using Microsoft.Extensions.DependencyInjection;
using IndustrialFacilities.Api.Features.WorkOrders;
using IndustrialFacilities.Api.Security;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class WorkOrderTests : IClassFixture<ApiFactory>, IAsyncLifetime
{
    private static readonly JsonSerializerOptions JsonOptions = CreateJsonOptions();
    private readonly ApiFactory _factory;
    private HttpClient _client = null!;

    public WorkOrderTests(ApiFactory factory) => _factory = factory;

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
    public async Task Work_order_can_be_created_and_listed_within_tenant()
    {
        var created = await CreateOrderAsync();
        Assert.Equal(WorkOrderStatus.Open, created.Status);
        Assert.Equal(ApiFactory.TenantA, created.TenantId);

        using var response = await _client.GetAsync("/api/v1/work-orders");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var items = await response.Content.ReadFromJsonAsync<List<WorkOrderResponse>>(JsonOptions);
        Assert.NotNull(items);
        Assert.Contains(items, item => item.Id == created.Id);
    }

    [Fact]
    public async Task Overhaul_is_a_distinct_work_order_type()
    {
        using var response = await _client.PostAsJsonAsync(
            "/api/v1/work-orders",
            new
            {
                workOrderNumber = "OH-" + Guid.NewGuid().ToString("N")[..10].ToUpperInvariant(),
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                title = "Major annual overhaul",
                description = "Planned shutdown and overhaul",
                workOrderType = "overhaul",
                priority = "critical",
                scheduledStartAtUtc = (DateTimeOffset?)null,
                dueAtUtc = (DateTimeOffset?)null
            });

        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var created = await response.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
        Assert.NotNull(created);
        Assert.Equal(WorkOrderType.Overhaul, created.WorkOrderType);
    }

    [Fact]
    public async Task Work_order_is_not_visible_from_another_tenant()
    {
        var created = await CreateOrderAsync();
        using var otherTenantClient = _factory.CreateAuthenticatedClient(ApiFactory.TenantB);
        using var response = await otherTenantClient.GetAsync($"/api/v1/work-orders/{created.Id}");
        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
        using var historyResponse = await otherTenantClient.GetAsync($"/api/v1/work-orders/{created.Id}/history");
        Assert.Equal(HttpStatusCode.NotFound, historyResponse.StatusCode);
    }

    [Fact]
    public async Task Work_order_requires_active_same_tenant_membership_for_assignee()
    {
        var created = await CreateOrderAsync();
        using var response = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/assign",
            new { assignedToUserId = Guid.NewGuid(), expectedVersion = created.Version, comment = "Invalid assignee" });
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Fact]
    public async Task Work_order_lifecycle_requires_assignment_then_start_then_completion()
    {
        var created = await CreateOrderAsync();
        using (var assign = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/assign",
            new { assignedToUserId = ApiFactory.TestUser, expectedVersion = created.Version, comment = "Assigned for test" }))
        {
            Assert.Equal(HttpStatusCode.OK, assign.StatusCode);
        }

        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.Technician);
        using (var start = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/start",
            new { expectedVersion = 2, comment = "Started for test" }))
        {
            Assert.Equal(HttpStatusCode.OK, start.StatusCode);
        }

        using var complete = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/complete",
            new { expectedVersion = 3, workPerformed = "Inspection and repair completed", actualDurationMinutes = 75, comment = "Completed for test" });
        Assert.Equal(HttpStatusCode.OK, complete.StatusCode);
        var result = await complete.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
        Assert.NotNull(result);
        Assert.Equal(WorkOrderStatus.Completed, result.Status);
        Assert.Equal(75, result.ActualDurationMinutes);
        Assert.Equal(4, result.Version);
    }

    [Fact]
    public async Task Work_order_can_be_put_on_hold_resumed_and_its_history_is_readable()
    {
        var created = await CreateOrderAsync();

        using (var assign = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/assign",
            new { assignedToUserId = ApiFactory.TestUser, expectedVersion = created.Version, comment = "Assigned for hold test" }))
        {
            Assert.Equal(HttpStatusCode.OK, assign.StatusCode);
        }

        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.Technician);
        using (var start = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/start",
            new { expectedVersion = 2, comment = "Started for hold test" }))
        {
            Assert.Equal(HttpStatusCode.OK, start.StatusCode);
        }

        using (var invalidHold = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/hold",
            new { expectedVersion = 3, comment = " " }))
        {
            Assert.Equal(HttpStatusCode.BadRequest, invalidHold.StatusCode);
        }

        using (var hold = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/hold",
            new { expectedVersion = 3, comment = "Waiting for isolation permit" }))
        {
            Assert.Equal(HttpStatusCode.OK, hold.StatusCode);
            var held = await hold.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
            Assert.NotNull(held);
            Assert.Equal(WorkOrderStatus.OnHold, held.Status);
            Assert.Equal(4, held.Version);
        }

        using (var blockedCompletion = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/complete",
            new { expectedVersion = 4, workPerformed = "Attempt while paused", actualDurationMinutes = 20, comment = "Must stay on hold" }))
        {
            Assert.Equal(HttpStatusCode.Conflict, blockedCompletion.StatusCode);
        }

        using (var resume = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/resume",
            new { expectedVersion = 4, comment = "Permit received; work resumed" }))
        {
            Assert.Equal(HttpStatusCode.OK, resume.StatusCode);
            var resumed = await resume.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
            Assert.NotNull(resumed);
            Assert.Equal(WorkOrderStatus.InProgress, resumed.Status);
            Assert.Equal(5, resumed.Version);
        }

        using var historyResponse = await _client.GetAsync($"/api/v1/work-orders/{created.Id}/history");
        Assert.Equal(HttpStatusCode.OK, historyResponse.StatusCode);
        var history = await historyResponse.Content.ReadFromJsonAsync<List<WorkOrderStatusHistoryResponse>>(JsonOptions);
        Assert.NotNull(history);
        Assert.Equal(
            new[] { WorkOrderStatus.Open, WorkOrderStatus.Assigned, WorkOrderStatus.InProgress, WorkOrderStatus.OnHold, WorkOrderStatus.InProgress },
            history.Select(item => item.ToStatus).ToArray());
        Assert.Contains(history, item => item.Comment == "Waiting for isolation permit");
        Assert.Contains(history, item => item.Comment == "Permit received; work resumed");
    }

    [Fact]
    public async Task Work_order_with_required_form_cannot_close_until_technician_submits_that_form()
    {
        using var templateResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/templates",
            new
            {
                code = "REQUIRED-CHECK",
                title = "Required equipment checklist",
                category = "inspection",
                description = "Checklist required before closing the work order",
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
                        }
                    }
                }
            });
        Assert.Equal(HttpStatusCode.Created, templateResponse.StatusCode);
        using var templateDocument = JsonDocument.Parse(await templateResponse.Content.ReadAsStringAsync());
        var templateId = templateDocument.RootElement.GetProperty("id").GetGuid();

        using var createResponse = await _client.PostAsJsonAsync(
            "/api/v1/work-orders",
            new
            {
                workOrderNumber = "WO-FORM-" + Guid.NewGuid().ToString("N")[..8],
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                formTemplateId = templateId,
                title = "Inspect critical equipment",
                description = "The linked checklist must be completed",
                workOrderType = "inspection",
                priority = "high",
                scheduledStartAtUtc = (DateTimeOffset?)null,
                dueAtUtc = (DateTimeOffset?)null
            });
        Assert.Equal(HttpStatusCode.Created, createResponse.StatusCode);
        var created = await createResponse.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
        Assert.NotNull(created);
        Assert.Equal(templateId, created.FormTemplateId);

        using var assignResponse = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/assign",
            new
            {
                assignedToUserId = ApiFactory.TestUser,
                expectedVersion = created.Version,
                comment = "Assign checklist to technician"
            });
        Assert.Equal(HttpStatusCode.OK, assignResponse.StatusCode);

        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.Technician);
        using var startResponse = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/start",
            new { expectedVersion = 2, comment = "Technician started the work" });
        Assert.Equal(HttpStatusCode.OK, startResponse.StatusCode);

        using var blockedCompletion = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/complete",
            new
            {
                expectedVersion = 3,
                workPerformed = "Inspection performed",
                actualDurationMinutes = 45,
                comment = "Attempt before checklist"
            });
        Assert.Equal(HttpStatusCode.BadRequest, blockedCompletion.StatusCode);

        using var submissionResponse = await _client.PostAsJsonAsync(
            "/api/v1/forms/submissions",
            new
            {
                templateId,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                workOrderId = created.Id,
                values = new { result = "pass" }
            });
        Assert.Equal(HttpStatusCode.Created, submissionResponse.StatusCode);

        using var finalCompletion = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/complete",
            new
            {
                expectedVersion = 3,
                workPerformed = "Inspection performed; all readings recorded",
                actualDurationMinutes = 45,
                comment = "Checklist was submitted"
            });
        Assert.Equal(HttpStatusCode.OK, finalCompletion.StatusCode);
        var result = await finalCompletion.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
        Assert.NotNull(result);
        Assert.Equal(WorkOrderStatus.Completed, result.Status);
    }

    [Fact]
    public async Task Open_work_order_cannot_be_completed_without_starting()
    {
        var created = await CreateOrderAsync();
        using var response = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{created.Id}/complete",
            new { expectedVersion = created.Version, workPerformed = "Not allowed", actualDurationMinutes = 1, comment = "Invalid transition" });
        Assert.Equal(HttpStatusCode.Conflict, response.StatusCode);
    }

    [Fact]
    public async Task Asset_viewer_cannot_create_work_orders()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.AssetViewer);
        using var response = await _client.PostAsJsonAsync(
            "/api/v1/work-orders",
            new
            {
                workOrderNumber = "WO-VIEWER-DENIED",
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                title = "Viewer cannot create",
                description = (string?)null,
                workOrderType = "corrective",
                priority = "low",
                scheduledStartAtUtc = (DateTimeOffset?)null,
                dueAtUtc = (DateTimeOffset?)null
            });
        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
    }

    [Fact]
    public async Task Work_order_cannot_reference_an_asset_from_another_site_or_tenant()
    {
        using var response = await _client.PostAsJsonAsync(
            "/api/v1/work-orders",
            new
            {
                workOrderNumber = "WO-CROSS-TENANT",
                siteId = ApiFactory.SiteA,
                assetId = Guid.NewGuid(),
                title = "Invalid asset reference",
                description = "A random asset must not be accepted",
                workOrderType = "corrective",
                priority = "high",
                scheduledStartAtUtc = (DateTimeOffset?)null,
                dueAtUtc = (DateTimeOffset?)null
            });
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    private static JsonSerializerOptions CreateJsonOptions()
    {
        var options = new JsonSerializerOptions(JsonSerializerDefaults.Web);
        options.Converters.Add(new JsonStringEnumConverter(JsonNamingPolicy.CamelCase));
        return options;
    }

    private async Task<WorkOrderResponse> CreateOrderAsync()
    {
        using var response = await _client.PostAsJsonAsync(
            "/api/v1/work-orders",
            new
            {
                workOrderNumber = "WO-" + Guid.NewGuid().ToString("N")[..10].ToUpperInvariant(),
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                title = "Inspect pump bearing",
                description = "Check bearing noise and temperature",
                workOrderType = "corrective",
                priority = "high",
                scheduledStartAtUtc = (DateTimeOffset?)null,
                dueAtUtc = (DateTimeOffset?)null
            });
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var result = await response.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
        Assert.NotNull(result);
        return result;
    }
    [Fact]
    public async Task Technician_can_only_read_work_orders_assigned_to_their_own_user_id()
    {
        var assignedOrder = await CreateOrderAsync();
        using (var assign = await _client.PostAsJsonAsync(
            $"/api/v1/work-orders/{assignedOrder.Id}/assign",
            new
            {
                assignedToUserId = ApiFactory.TestUser,
                expectedVersion = assignedOrder.Version,
                comment = "Assign to the first technician"
            }))
        {
            Assert.Equal(HttpStatusCode.OK, assign.StatusCode);
        }

        var otherUserId = Guid.Parse("88888888-8888-4888-8888-888888888888");
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
            var membershipId = Guid.NewGuid();
            db.TenantMemberships.Add(new TenantMembership
            {
                Id = membershipId,
                TenantId = ApiFactory.TenantA,
                UserId = otherUserId,
                DisplayName = "Technician Two",
                IsActive = true,
                CreatedAtUtc = DateTimeOffset.UtcNow
            });
            db.TenantMembershipRoles.Add(new TenantMembershipRole
            {
                MembershipId = membershipId,
                RoleCode = TenantRoleCodes.Technician,
                AssignedAtUtc = DateTimeOffset.UtcNow,
                AssignedByUserId = ApiFactory.TestUser
            });
            await db.SaveChangesAsync();
        }

        using var otherTechnician = _factory.CreateAuthenticatedClient(ApiFactory.TenantA, otherUserId);
        using var hiddenDetails = await otherTechnician.GetAsync($"/api/v1/work-orders/{assignedOrder.Id}");
        Assert.Equal(HttpStatusCode.NotFound, hiddenDetails.StatusCode);
        using var hiddenHistory = await otherTechnician.GetAsync($"/api/v1/work-orders/{assignedOrder.Id}/history");
        Assert.Equal(HttpStatusCode.NotFound, hiddenHistory.StatusCode);
        using var hiddenList = await otherTechnician.GetAsync("/api/v1/work-orders");
        Assert.Equal(HttpStatusCode.OK, hiddenList.StatusCode);
        var visible = await hiddenList.Content.ReadFromJsonAsync<List<WorkOrderResponse>>(JsonOptions);
        Assert.NotNull(visible);
        Assert.DoesNotContain(visible, item => item.Id == assignedOrder.Id);
    }


    [Fact]
    public async Task Repeating_same_mutation_key_replays_original_work_order_without_duplicate()
    {
        var key = "wo-create-" + Guid.NewGuid().ToString("N");
        var number = "WO-IDEM-" + Guid.NewGuid().ToString("N")[..8].ToUpperInvariant();
        using var firstRequest = CreateIdempotentWorkOrderRequest(key, number, "First work order title");
        using var firstResponse = await _client.SendAsync(firstRequest);
        Assert.Equal(HttpStatusCode.Created, firstResponse.StatusCode);
        var first = await firstResponse.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
        Assert.NotNull(first);

        using var retryRequest = CreateIdempotentWorkOrderRequest(key, number, "First work order title");
        using var retryResponse = await _client.SendAsync(retryRequest);
        Assert.Equal(HttpStatusCode.Created, retryResponse.StatusCode);
        Assert.True(retryResponse.Headers.Contains("Idempotency-Replayed"));
        var replayed = await retryResponse.Content.ReadFromJsonAsync<WorkOrderResponse>(JsonOptions);
        Assert.NotNull(replayed);
        Assert.Equal(first.Id, replayed.Id);

        using var listResponse = await _client.GetAsync("/api/v1/work-orders");
        Assert.Equal(HttpStatusCode.OK, listResponse.StatusCode);
        var orders = await listResponse.Content.ReadFromJsonAsync<List<WorkOrderResponse>>(JsonOptions);
        Assert.NotNull(orders);
        Assert.Single(orders.Where(order => order.WorkOrderNumber == number));
    }

    [Fact]
    public async Task Reusing_mutation_key_with_different_payload_returns_conflict()
    {
        var key = "wo-create-" + Guid.NewGuid().ToString("N");
        var number = "WO-IDEM-" + Guid.NewGuid().ToString("N")[..8].ToUpperInvariant();
        using var firstRequest = CreateIdempotentWorkOrderRequest(key, number, "Original title");
        using var firstResponse = await _client.SendAsync(firstRequest);
        Assert.Equal(HttpStatusCode.Created, firstResponse.StatusCode);

        using var changedRequest = CreateIdempotentWorkOrderRequest(key, number, "Changed title");
        using var changedResponse = await _client.SendAsync(changedRequest);
        Assert.Equal(HttpStatusCode.Conflict, changedResponse.StatusCode);
    }

    private static HttpRequestMessage CreateIdempotentWorkOrderRequest(
        string key,
        string number,
        string title)
    {
        var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/work-orders")
        {
            Content = JsonContent.Create(new
            {
                workOrderNumber = number,
                siteId = ApiFactory.SiteA,
                assetId = (Guid?)null,
                title,
                description = "Create request with idempotency protection",
                workOrderType = "corrective",
                priority = "high",
                scheduledStartAtUtc = (DateTimeOffset?)null,
                dueAtUtc = (DateTimeOffset?)null
            })
        };
        request.Headers.Add("Idempotency-Key", key);
        return request;
    }

}