using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Web;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Security;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

[Collection("Database integration tests")]
public sealed class TenantInvitationTests : IClassFixture<IdentityFlowApiFactory>, IAsyncLifetime
{
    private readonly IdentityFlowApiFactory _factory;

    public TenantInvitationTests(IdentityFlowApiFactory factory) => _factory = factory;

    public async Task InitializeAsync() => await _factory.ResetDatabaseAsync();

    public Task DisposeAsync() => Task.CompletedTask;

    [Fact]
    public async Task Tenant_admin_can_invite_new_user_and_recipient_accepts_once()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.TenantAdmin);

        using var adminClient = _factory.CreateAuthenticatedClient();
        using var createResponse = await adminClient.PostAsJsonAsync(
            "/api/v1/access/members/invitations",
            new
            {
                displayName = "New Maintenance Technician",
                email = "invite.technician@example.com",
                roleCodes = new[] { TenantRoleCodes.Technician }
            });

        Assert.Equal(HttpStatusCode.Accepted, createResponse.StatusCode);
        var responseBody = await createResponse.Content.ReadAsStringAsync();
        Assert.DoesNotContain("token", responseBody, StringComparison.OrdinalIgnoreCase);

        var emailSender = _factory.Services.GetRequiredService<TestTransactionalEmailSender>();
        var email = Assert.Single(emailSender.Messages);
        Assert.Equal("invite.technician@example.com", email.Recipient);
        Assert.Contains("دعوت سازمانی DABERIA", email.Subject, StringComparison.Ordinal);

        var linkMatch = Regex.Match(
            email.HtmlBody,
            "href=\"(https://localhost/account/invitations/accept\\?token=[^\"]+)\"");
        Assert.True(linkMatch.Success, "The email must contain a HTTPS one-time invitation link.");
        var invitationUri = new Uri(WebUtility.HtmlDecode(linkMatch.Groups[1].Value));
        var invitationToken = HttpUtility.ParseQueryString(invitationUri.Query)["token"];
        Assert.False(string.IsNullOrWhiteSpace(invitationToken));

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<FacilitiesDbContext>();
        var invitation = await db.TenantInvitations.SingleAsync(
            item => item.Email == "invite.technician@example.com");
        var expectedHash = Convert.ToHexString(
            SHA256.HashData(Encoding.UTF8.GetBytes(invitationToken!)));
        Assert.Equal(expectedHash, invitation.TokenHash);
        Assert.NotEqual(invitationToken, invitation.TokenHash);
        Assert.Null(await scope.ServiceProvider
            .GetRequiredService<UserManager<ApplicationUser>>()
            .FindByEmailAsync("invite.technician@example.com"));

        using var acceptClient = _factory.CreateClient(
            new Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactoryClientOptions
            {
                AllowAutoRedirect = false,
                HandleCookies = true
            });
        using var acceptPage = await acceptClient.GetAsync(invitationUri.PathAndQuery);
        Assert.Equal(HttpStatusCode.OK, acceptPage.StatusCode);
        var invitationCacheControl = acceptPage.Headers.CacheControl?.ToString() ?? string.Empty;
        Assert.Contains("no-store", invitationCacheControl, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("no-cache", invitationCacheControl, StringComparison.OrdinalIgnoreCase);
        var html = await acceptPage.Content.ReadAsStringAsync();
        var csrfMatch = Regex.Match(
            html,
            "name=\"__RequestVerificationToken\" value=\"([^\"]+)\"");
        Assert.True(csrfMatch.Success);

        using var acceptForm = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = csrfMatch.Groups[1].Value,
            ["token"] = invitationToken!,
            ["password"] = "Daberia-Invite-2026!",
            ["confirmPassword"] = "Daberia-Invite-2026!"
        });
        using var acceptResponse = await acceptClient.PostAsync(
            "/account/invitations/accept",
            acceptForm);
        Assert.Equal(HttpStatusCode.OK, acceptResponse.StatusCode);
        Assert.Contains("دعوت سازمانی پذیرفته شد", await acceptResponse.Content.ReadAsStringAsync(), StringComparison.Ordinal);

        using var verifyScope = _factory.Services.CreateScope();
        var users = verifyScope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
        var acceptedUser = await users.FindByEmailAsync("invite.technician@example.com");
        Assert.NotNull(acceptedUser);
        Assert.True(acceptedUser.EmailConfirmed);
        Assert.True(await users.CheckPasswordAsync(acceptedUser, "Daberia-Invite-2026!"));

        var acceptedMembership = await verifyScope.ServiceProvider
            .GetRequiredService<FacilitiesDbContext>()
            .TenantMemberships.SingleAsync(
                item => item.TenantId == ApiFactory.TenantA &&
                        item.UserId == acceptedUser.Id);
        Assert.True(acceptedMembership.IsActive);
        Assert.Equal("New Maintenance Technician", acceptedMembership.DisplayName);
        var role = await verifyScope.ServiceProvider
            .GetRequiredService<FacilitiesDbContext>()
            .TenantMembershipRoles.SingleAsync(
                item => item.MembershipId == acceptedMembership.Id);
        Assert.Equal(TenantRoleCodes.Technician, role.RoleCode);

        using var replayResponse = await acceptClient.PostAsync(
            "/account/invitations/accept",
            acceptForm);
        Assert.Equal(HttpStatusCode.Gone, replayResponse.StatusCode);
    }

    [Fact]
    public async Task Failed_email_delivery_revokes_invitation_and_never_returns_raw_token()
    {
        await _factory.SetMembershipRolesAsync(ApiFactory.TenantA, TenantRoleCodes.TenantAdmin);
        var sender = _factory.Services.GetRequiredService<TestTransactionalEmailSender>();
        sender.FailNext = true;

        using var adminClient = _factory.CreateAuthenticatedClient();
        using var response = await adminClient.PostAsJsonAsync(
            "/api/v1/access/members/invitations",
            new
            {
                displayName = "Email Failure",
                email = "email.failure@example.com",
                roleCodes = new[] { TenantRoleCodes.AssetViewer }
            });

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        var responseBody = await response.Content.ReadAsStringAsync();
        Assert.DoesNotContain("token", responseBody, StringComparison.OrdinalIgnoreCase);

        using var scope = _factory.Services.CreateScope();
        var invitation = await scope.ServiceProvider
            .GetRequiredService<FacilitiesDbContext>()
            .TenantInvitations.SingleAsync(item => item.Email == "email.failure@example.com");
        Assert.NotNull(invitation.RevokedAtUtc);
        Assert.Null(invitation.AcceptedAtUtc);
    }

    [Fact]
    public async Task Member_without_tenant_admin_role_cannot_issue_invitation()
    {
        var sender = _factory.Services.GetRequiredService<TestTransactionalEmailSender>();
        var messagesBefore = sender.Messages.Count;
        using var client = _factory.CreateAuthenticatedClient();
        using var response = await client.PostAsJsonAsync(
            "/api/v1/access/members/invitations",
            new
            {
                displayName = "Unauthorized Invite",
                email = "unauthorized@example.com",
                roleCodes = new[] { TenantRoleCodes.Technician }
            });
        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
        Assert.Equal(messagesBefore, sender.Messages.Count);
    }
}
