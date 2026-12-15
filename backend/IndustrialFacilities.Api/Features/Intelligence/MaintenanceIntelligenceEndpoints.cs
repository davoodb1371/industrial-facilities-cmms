using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Intelligence;

public static class MaintenanceIntelligenceEndpoints
{
    public static IEndpointRouteBuilder MapMaintenanceIntelligenceEndpoints(this IEndpointRouteBuilder endpoints)
    {
        endpoints.MapPost("/api/v1/intelligence/assistant", AskAsync)
            .RequireAuthorization(AuthenticationPolicies.WorkOrderRead)
            .WithTags("Maintenance intelligence")
            .WithName("AskMaintenanceAssistant");
        return endpoints;
    }

    private static async Task<IResult> AskAsync(
        MaintenanceAssistantRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        IConfiguration configuration,
        IHttpClientFactory httpClientFactory,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(request.Message) || request.Message.Trim().Length > 2000)
        {
            return Results.ValidationProblem(new Dictionary<string, string[]>
            {
                ["message"] = ["متن پرسش الزامی است و نباید بیشتر از ۲۰۰۰ نویسه باشد."]
            });
        }

        var today = DateOnly.FromDateTime(DateTime.UtcNow);
        var assets = await db.Assets.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.Status != AssetStatus.Retired)
            .OrderBy(x => x.Code)
            .Take(500)
            .ToListAsync(cancellationToken);

        var orders = await db.WorkOrders.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId)
            .OrderByDescending(x => x.CreatedAtUtc)
            .Take(200)
            .ToListAsync(cancellationToken);

        var plans = await db.PreventiveMaintenancePlans.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.IsActive)
            .OrderBy(x => x.NextDueOn)
            .Take(500)
            .ToListAsync(cancellationToken);

        var openOrders = orders
            .Where(x => x.Status is not WorkOrderStatus.Completed and not WorkOrderStatus.Cancelled)
            .ToList();

        var duePlans = plans
            .Where(x => x.NextDueOn <= today.AddDays(x.LeadTimeDays))
            .ToList();

        var criticalOrders = openOrders
            .Where(x => x.Priority == WorkOrderPriority.Critical || x.WorkOrderType == WorkOrderType.Emergency)
            .ToList();

        var snapshot = new
        {
            capturedAtUtc = DateTimeOffset.UtcNow,
            summary = new
            {
                activeAssets = assets.Count,
                criticalAssets = assets.Count(x => x.Criticality == AssetCriticality.Critical),
                highCriticalityAssets = assets.Count(x => x.Criticality == AssetCriticality.High),
                openWorkOrders = openOrders.Count,
                criticalOrEmergencyWorkOrders = criticalOrders.Count,
                unassignedWorkOrders = openOrders.Count(x => x.AssignedToUserId is null),
                plansInLeadTime = duePlans.Count,
                overduePlans = duePlans.Count(x => x.NextDueOn < today)
            },
            assets = assets.Select(asset => new
            {
                asset.Code,
                asset.Name,
                criticality = asset.Criticality.ToString(),
                status = asset.Status.ToString(),
                openWorkOrders = openOrders.Count(order => order.AssetId == asset.Id),
                overduePlans = duePlans
                    .Where(plan => plan.AssetId == asset.Id && plan.NextDueOn < today)
                    .Select(plan => new { plan.Code, plan.Title, plan.NextDueOn })
                    .Take(5)
            }).Take(100),
            workOrders = openOrders
                .OrderByDescending(x => x.Priority)
                .Take(50)
                .Select(order => new
                {
                    order.WorkOrderNumber,
                    order.Title,
                    type = order.WorkOrderType.ToString(),
                    priority = order.Priority.ToString(),
                    status = order.Status.ToString(),
                    assigned = order.AssignedToUserId is not null,
                    order.DueAtUtc
                }),
            dueMaintenancePlans = duePlans.Take(100).Select(plan => new
            {
                plan.Code,
                plan.Title,
                assetId = plan.AssetId,
                plan.NextDueOn,
                plan.LeadTimeDays
            })
        };

        var apiKey = configuration["AI:ApiKey"];
        var baseUrl = configuration["AI:BaseUrl"];
        var model = configuration["AI:Model"];
        var modelConfigured =
            !string.IsNullOrWhiteSpace(apiKey) &&
            !string.IsNullOrWhiteSpace(baseUrl) &&
            !string.IsNullOrWhiteSpace(model);

        if (!modelConfigured)
        {
            return Results.Ok(new MaintenanceAssistantResponse(
                string.Empty,
                "rules",
                false,
                null));
        }

        var endpoint = baseUrl!.Trim().TrimEnd('/');
        if (!endpoint.EndsWith("/chat/completions", StringComparison.OrdinalIgnoreCase))
        {
            endpoint += "/chat/completions";
        }

        var systemMessage =
            "تو دستیار تخصصی مدیریت دارایی فیزیکی و نگهداری و تعمیرات صنعتی هستی. " +
            "فقط بر اساس داده‌های ساختاریافته‌ای که در پیام کاربر آمده پاسخ بده. " +
            "به هیچ عنوان مقدار ارتعاش، دما، فشار، ضخامت، ساعات کارکرد، نرخ خرابی، MTBF، MTTR، " +
            "استاندارد یا الزام قانونی را جعل نکن. اگر داده لازم وجود ندارد صریحاً بگو. " +
            "ریسک غربالگری را با FMEA، RBI یا تشخیص خرابی قطعی یکسان ندان. " +
            "پاسخ را فارسی، اجرایی، کوتاه و با ترتیب اولویت بنویس. " +
            "هیچ دستورکار، دارایی یا برنامه‌ای را خودت تغییر نده؛ فقط پیشنهاد بده. " +
            "هر پیشنهاد باید دلیل مبتنی بر داده و اقدام بعدی قابل تأیید داشته باشد.";

        var userMessage =
            "پرسش کاربر:\n" + request.Message.Trim() +
            "\n\nتصویر ساختاریافته و محدودشده داده‌های مستأجر جاری:\n" +
            JsonSerializer.Serialize(snapshot);

        try
        {
            using var client = httpClientFactory.CreateClient("maintenance-ai");
            using var httpRequest = new HttpRequestMessage(HttpMethod.Post, endpoint);
            httpRequest.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);
            httpRequest.Content = JsonContent.Create(new
            {
                model,
                temperature = 0.2,
                messages = new[]
                {
                    new { role = "system", content = systemMessage },
                    new { role = "user", content = userMessage }
                }
            });

            using var response = await client.SendAsync(httpRequest, cancellationToken);
            if (!response.IsSuccessStatusCode)
            {
                return Results.Ok(new MaintenanceAssistantResponse(
                    string.Empty,
                    "rules",
                    true,
                    model));
            }

            var responseBody = await response.Content.ReadAsStringAsync(cancellationToken);
            using var document = JsonDocument.Parse(responseBody);
            if (!document.RootElement.TryGetProperty("choices", out var choices) ||
                choices.ValueKind != JsonValueKind.Array ||
                choices.GetArrayLength() == 0)
            {
                return Results.Ok(new MaintenanceAssistantResponse(
                    string.Empty,
                    "rules",
                    true,
                    model));
            }

            var choice = choices[0];
            if (!choice.TryGetProperty("message", out var messageElement) ||
                !messageElement.TryGetProperty("content", out var contentElement) ||
                contentElement.ValueKind != JsonValueKind.String)
            {
                return Results.Ok(new MaintenanceAssistantResponse(
                    string.Empty,
                    "rules",
                    true,
                    model));
            }

            var answer = contentElement.GetString();
            if (string.IsNullOrWhiteSpace(answer))
            {
                return Results.Ok(new MaintenanceAssistantResponse(
                    string.Empty,
                    "rules",
                    true,
                    model));
            }

            return Results.Ok(new MaintenanceAssistantResponse(
                answer.Trim(),
                "model",
                true,
                model));
        }
        catch (HttpRequestException)
        {
            return Results.Ok(new MaintenanceAssistantResponse(
                string.Empty,
                "rules",
                true,
                model));
        }
        catch (JsonException)
        {
            return Results.Ok(new MaintenanceAssistantResponse(
                string.Empty,
                "rules",
                true,
                model));
        }
        catch (TaskCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            return Results.Ok(new MaintenanceAssistantResponse(
                string.Empty,
                "rules",
                true,
                model));
        }
    }
}

public sealed record MaintenanceAssistantRequest(string Message);

public sealed record MaintenanceAssistantResponse(
    string Answer,
    string Source,
    bool ModelConfigured,
    string? Model);
