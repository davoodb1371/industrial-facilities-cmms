var builder = WebApplication.CreateBuilder(args);

builder.Services.AddProblemDetails();

var app = builder.Build();

app.UseExceptionHandler();

app.MapGet("/health/live", () =>
    Results.Ok(new
    {
        status = "ok",
        service = "industrial-facilities-cmms-api",
        apiVersion = "0.1.0"
    }))
    .WithName("Liveness");

app.MapGet("/api/v1/info", () =>
    Results.Ok(new
    {
        product = "Industrial Facilities CMMS",
        apiVersion = "0.1.0",
        status = "proof-of-concept"
    }))
    .WithName("ProductInfo");

app.Run();

public partial class Program { }
