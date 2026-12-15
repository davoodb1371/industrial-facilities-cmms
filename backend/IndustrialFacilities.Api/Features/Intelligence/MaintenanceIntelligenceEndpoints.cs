using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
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

        var overduePlans = duePlans
            .Where(x => x.NextDueOn < today)
            .ToList();
        var unassignedOrders = openOrders
            .Where(x => x.AssignedToUserId is null)
            .ToList();
        var criticalAssets = assets
            .Where(x => x.Criticality == AssetCriticality.Critical)
            .ToList();
        var repeatedBreakdownGroups = orders
            .Where(x => x.AssetId is not null &&
                (x.WorkOrderType.ToString() == "Corrective" ||
                 x.WorkOrderType.ToString() == "Emergency") &&
                x.Status != WorkOrderStatus.Cancelled)
            .GroupBy(x => x.AssetId)
            .Where(group => group.Count() >= 2)
            .ToList();

        var rules = new StringBuilder();
        rules.AppendLine("گزارش غربالگری مهندسی نگهداری — موتور قواعد شفاف IFCMMS");
        rules.AppendLine($"زمان برداشت داده: {DateTimeOffset.UtcNow:yyyy-MM-dd HH:mm} UTC");
        rules.AppendLine();
        rules.AppendLine("وضعیت داده‌های بررسی‌شده:");
        rules.AppendLine($"• دارایی فعال بررسی‌شده: {assets.Count} (سقف برداشت ۵۰۰ رکورد)");
        rules.AppendLine($"• دستورکار بررسی‌شده: {orders.Count} (۲۰۰ دستورکار اخیر)");
        rules.AppendLine($"• دستورکار باز در داده‌های بررسی‌شده: {openOrders.Count}");
        rules.AppendLine($"• دارایی با بحرانی‌بودن Critical: {criticalAssets.Count}");
        rules.AppendLine($"• دستورکار بحرانی/اضطراری باز: {criticalOrders.Count}");
        rules.AppendLine($"• دستورکار باز بدون تخصیص: {unassignedOrders.Count}");
        rules.AppendLine($"• برنامه PM در پنجره سررسید: {duePlans.Count}؛ از این تعداد عقب‌افتاده: {overduePlans.Count}");
        rules.AppendLine();

        var recommendationNumber = 1;
        if (criticalOrders.Count > 0)
        {
            rules.AppendLine($"{recommendationNumber++}. اولویت فوری: {criticalOrders.Count} دستورکار بحرانی یا اضطراری باز وجود دارد. ابتدا وضعیت ایمن تجهیز، اثر بر تولید و مجوزهای لازم را توسط مسئول شیفت/نگهداری بررسی کنید.");
            foreach (var order in criticalOrders.Take(5))
            {
                rules.AppendLine($"   - {order.WorkOrderNumber}: {order.Title} (اولویت {order.Priority})");
            }
        }

        if (overduePlans.Count > 0)
        {
            rules.AppendLine($"{recommendationNumber++}. عقب‌افتادگی PM: {overduePlans.Count} برنامه از تاریخ موعد عبور کرده است. امکان اجرا، تعویق مصوب، توقف تجهیز و ریسک عدم انجام را بررسی و نتیجه را در سابقه ثبت کنید.");
            foreach (var plan in overduePlans.Take(5))
            {
                rules.AppendLine($"   - {plan.Code}: {plan.Title} (موعد {plan.NextDueOn:yyyy-MM-dd})");
            }
        }

        if (unassignedOrders.Count > 0)
        {
            rules.AppendLine($"{recommendationNumber++}. تخصیص منابع: {unassignedOrders.Count} دستورکار باز هنوز مسئول اجرایی ندارد. آن‌ها را بر اساس صلاحیت، اولویت و ظرفیت شیفت تخصیص دهید.");
        }

        if (repeatedBreakdownGroups.Count > 0)
        {
            rules.AppendLine($"{recommendationNumber++}. نشانه بررسی خرابی تکرارشونده: در داده‌های اخیر، {repeatedBreakdownGroups.Count} تجهیز دست‌کم دو دستورکار اصلاحی/اضطراری ثبت‌شده دارد. این فقط یک علامت غربالگری است؛ برای اثبات تکرار، Failure Mode و علت خرابی را مقایسه کنید.");
        }

        if (recommendationNumber == 1)
        {
            rules.AppendLine("در داده‌های برداشت‌شده، هشدار فوری از قواعد فعلی شناسایی نشد. این نتیجه به معنی نبود ریسک نیست؛ کامل‌بودن سوابق و پوشش داده را کنترل کنید.");
        }

        rules.AppendLine();
        rules.AppendLine("محدودیت و احتیاط مهندسی:");
        rules.AppendLine("این خروجی تحلیل قاعده‌محور و قابل توضیح است، نه پیش‌بینی قطعی خرابی یا جایگزین FMEA/RBI. برداشت دستورکار به ۲۰۰ رکورد اخیر و دارایی/PM به حداکثر ۵۰۰ رکورد محدود است. MTBF، MTTR معتبر، روند ارتعاش/دما و عمر باقیمانده بدون داده اندازه‌گیری و زمان کارکرد کافی محاسبه نمی‌شوند. هیچ دستورکار، برنامه یا وضعیت تجهیز به‌صورت خودکار تغییر نکرده است.");
        var rulesAnswer = rules.ToString();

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
                rulesAnswer,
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
                    rulesAnswer,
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
                    rulesAnswer,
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
                    rulesAnswer,
                    "rules",
                    true,
                    model));
            }

            var answer = contentElement.GetString();
            if (string.IsNullOrWhiteSpace(answer))
            {
                return Results.Ok(new MaintenanceAssistantResponse(
                    rulesAnswer,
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
                rulesAnswer,
                "rules",
                true,
                model));
        }
        catch (JsonException)
        {
            return Results.Ok(new MaintenanceAssistantResponse(
                rulesAnswer,
                "rules",
                true,
                model));
        }
        catch (TaskCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            return Results.Ok(new MaintenanceAssistantResponse(
                rulesAnswer,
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
