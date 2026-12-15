using System.Net;
using Microsoft.AspNetCore.Hosting;
using Authentic.Api.Tests.Infrastructure;

namespace Authentic.Api.Tests;

/// <summary>AUTH-2026-001: every response, including token responses and errors, carries the security headers.</summary>
public sealed class SecurityHeaderTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public SecurityHeaderTests() => _client = _factory.CreateClientFrom("203.0.113.40");

    public void Dispose() => _factory.Dispose();

    private static void AssertHardened(HttpResponseMessage response)
    {
        string Header(string name) =>
            response.Headers.TryGetValues(name, out var v) ? string.Join(",", v)
            : response.Content.Headers.TryGetValues(name, out var c) ? string.Join(",", c) : "";

        Assert.Equal("no-store", Header("Cache-Control"));
        Assert.Equal("nosniff", Header("X-Content-Type-Options"));
        Assert.Equal("DENY", Header("X-Frame-Options"));
        Assert.Equal("no-referrer", Header("Referrer-Policy"));
        Assert.Contains("frame-ancestors 'none'", Header("Content-Security-Policy"));
        Assert.False(response.Headers.Contains("Server"));
    }

    [Fact]
    public async Task TokenResponses_AreNeverCached()
    {
        var tokens = await _client.SignInAsync(_factory, "headers@example.com");
        var refreshed = await _client.RefreshAsync(tokens.RefreshToken);
        Assert.Equal(HttpStatusCode.OK, refreshed.StatusCode);
        AssertHardened(refreshed);
    }

    [Fact]
    public async Task ErrorsAndHealth_CarryTheHeadersToo()
    {
        AssertHardened(await _client.GetMeAsync("not-a-token"));
        AssertHardened(await _client.GetAsync("/health"));
        AssertHardened(await _client.GetAsync("/no-such-endpoint"));
    }

    [Fact]
    public async Task OpenApi_IsOnlyServedWhenExposed()
    {
        Assert.Equal(HttpStatusCode.OK, (await _client.GetAsync("/openapi/v1.json")).StatusCode);

        using var hidden = _factory.WithWebHostBuilder(b => b.UseSetting("OpenApi:Expose", "false"));
        Assert.Equal(HttpStatusCode.NotFound, (await hidden.CreateClient().GetAsync("/openapi/v1.json")).StatusCode);
    }

    [Theory]
    [InlineData("/v1/auth/passkey", "{\"ticket\":\"not-a-guid\",\"credential\":null}")]
    [InlineData("/v1/auth/email/verify", "{\"email\":")]
    [InlineData("/v1/auth/token/refresh", "[1,2,3]")]
    public async Task MalformedBodies_AreA400_EvenInDevelopment(string path, string body)
    {
        using var dev = _factory.WithWebHostBuilder(b => b.UseEnvironment("Development"));
        var client = dev.CreateClient();
        var response = await client.PostAsync(path, new StringContent(body, System.Text.Encoding.UTF8, "application/json"));
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.DoesNotContain("Exception", await response.Content.ReadAsStringAsync());
    }
}
