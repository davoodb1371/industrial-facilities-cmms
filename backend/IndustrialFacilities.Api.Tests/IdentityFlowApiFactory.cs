namespace IndustrialFacilities.Api.Tests;

// Identity account routes are hosted with the authorization server in production.
// Keep the test authentication handler for membership-management integration tests.
public sealed class IdentityFlowApiFactory : ApiFactory
{
    protected override bool OpenIddictServerEnabledForTests => true;
}
