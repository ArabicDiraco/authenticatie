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
            b.UseSetting("Email:Smtp:Password", "test-only-not-a-real-password");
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
    public void Production_WithoutSmtpPassword_DoesNotStart()
    {
        using var factory = ProductionFactory(new() { ["Email:Provider"] = "Smtp", ["Email:Smtp:Password"] = "" });
        var ex = Assert.ThrowsAny<Exception>(() => factory.CreateClient());
        Assert.Contains("Email:Smtp:Password", ex.ToString());
    }

    [Theory]
    [InlineData("Approvals:NewDevicePaymentDelay", "00:10:00", "NewDevicePaymentDelay")]
    [InlineData("Approvals:RequestLifetime", "00:30:00", "RequestLifetime")]
    public void Production_WithWeakenedApprovalRules_DoesNotStart(string key, string value, string expected)
    {
        using var factory = ProductionFactory(new() { ["Email:Provider"] = "Smtp", [key] = value });
        var ex = Assert.ThrowsAny<Exception>(() => factory.CreateClient());
        Assert.Contains(expected, ex.ToString());
    }

    [Fact]
    public void Production_WithoutSigningKey_DoesNotStart()
    {
        using var factory = ProductionFactory(new() { ["Email:Provider"] = "Smtp" });
        var ex = Assert.ThrowsAny<Exception>(() => factory.CreateClient());
        Assert.Contains("SigningKeyPem", ex.ToString());
    }

    [Fact]
    public void Production_WithoutFieldEncryptionKeys_DoesNotStart()
    {
        using var signing = System.Security.Cryptography.ECDsa.Create(System.Security.Cryptography.ECCurve.NamedCurves.nistP256);
        using var factory = ProductionFactory(new()
        {
            ["Email:Provider"] = "Smtp",
            ["Auth:SigningKeyPem"] = signing.ExportECPrivateKeyPem(),
            ["Auth:OtpPepper"] = Convert.ToBase64String(System.Security.Cryptography.RandomNumberGenerator.GetBytes(32)),
        });
        var ex = Assert.ThrowsAny<Exception>(() => factory.CreateClient());
        Assert.Contains("UserData:FieldKeys", ex.ToString());
    }

    [Fact]
    public void Production_WithLongStepUpWindow_DoesNotStart()
    {
        using var factory = ProductionFactory(new() { ["Email:Provider"] = "Smtp", ["UserData:StepUpWindow"] = "01:00:00" });
        var ex = Assert.ThrowsAny<Exception>(() => factory.CreateClient());
        Assert.Contains("StepUpWindow", ex.ToString());
    }
}
