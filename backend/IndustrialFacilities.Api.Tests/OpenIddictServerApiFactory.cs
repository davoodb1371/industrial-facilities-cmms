namespace IndustrialFacilities.Api.Tests;

public sealed class OpenIddictServerApiFactory : ApiFactory
{
    protected override bool OpenIddictServerEnabledForTests => true;
}
