using System.Collections.Concurrent;
using IndustrialFacilities.Api.Security;

namespace IndustrialFacilities.Api.Tests;

public sealed record CapturedEmail(string Recipient, string Subject, string HtmlBody);

public sealed class TestTransactionalEmailSender : ITransactionalEmailSender
{
    private readonly ConcurrentQueue<CapturedEmail> _messages = new();

    public bool FailNext { get; set; }
    public IReadOnlyList<CapturedEmail> Messages => _messages.ToArray();

    public Task SendAsync(
        string recipient,
        string subject,
        string htmlBody,
        CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();
        if (FailNext)
        {
            FailNext = false;
            throw new InvalidOperationException("Simulated SMTP failure.");
        }

        _messages.Enqueue(new CapturedEmail(recipient, subject, htmlBody));
        return Task.CompletedTask;
    }
}
