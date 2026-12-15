using Authentic.Api.Tests.Infrastructure;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Authentic.Api.Tests;

/// <summary>A production server must refuse to start with development shortcuts.</summary>
public class ProductionSafetyTests
{
    private static WebApplicationFactory<Program> ProductionFactory(Dictionary<string, string?> settings) =>
        new WebApplicationFactory<Program>().WithWebHostBuilder(b =>
        {
            b.UseEnvironment("Production");
            b.UseSetting("ConnectionStrings:Authentic", AuthenticApiFactory.ServerConnectionString + ";Database=postgres");
            foreach (var (key, value) in settings) b.UseSetting(key, value);
        });

    [Fact]
    public void Production_WithLogEmailProvider_DoesNotStart()
    {
        using var factory = ProductionFactory(new() { ["Email:Provider"] = "Log" });
        var ex = Assert.ThrowsAny<Exception>(() => factory.CreateClient());
        Assert.Contains("Email:Provider", ex.ToString());
    }

    [Fact]
    public void Production_WithoutSigningKey_DoesNotStart()
    {
        using var factory = ProductionFactory(new() { ["Email:Provider"] = "Smtp" });
        var ex = Assert.ThrowsAny<Exception>(() => factory.CreateClient());
        Assert.Contains("SigningKeyPem", ex.ToString());
    }
}
