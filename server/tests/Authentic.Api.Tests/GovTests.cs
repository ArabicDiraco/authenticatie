using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Authentic.Api.Auth;
using Authentic.Api.Gov;
using Authentic.Api.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace Authentic.Api.Tests;

/// <summary>Gov Connect: only users with an active gov status get past <c>/v1/gov/me</c>.</summary>
public sealed class GovTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public GovTests() => _client = _factory.CreateClientFrom("203.0.113.70");

    public void Dispose() => _factory.Dispose();

    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string path, string accessToken, object? body = null)
    {
        using var request = new HttpRequestMessage(method, path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        if (body is not null) request.Content = JsonContent.Create(body);
        return await _client.SendAsync(request);
    }

    private async Task<Guid> UserIdAsync(string accessToken) =>
        (await (await _client.GetMeAsync(accessToken)).Content.ReadFromJsonAsync<MeResponse>())!.UserId;

    private async Task GrantAsync(Guid userId, string irpId, DateTimeOffset? revokedAt = null)
    {
        await using var db = _factory.CreateDbContext();
        db.GovAccess.Add(new GovAccess
        {
            UserId = userId, IrpId = irpId, GrantedAt = DateTimeOffset.UtcNow, GrantedBy = "test", RevokedAt = revokedAt,
        });
        await db.SaveChangesAsync();
    }

    [Fact]
    public async Task GovMe_WithoutToken_Is401()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetAsync("/v1/gov/me")).StatusCode);
    }

    [Fact]
    public async Task GovMe_ForAnOrdinaryUser_Is403()
    {
        var me = await _client.SignInAsync(_factory, "citizen@example.com");
        var response = await SendAsync(HttpMethod.Get, "/v1/gov/me", me.AccessToken);
        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
        Assert.Equal("gov_status_required", await response.ProblemCodeAsync());
    }

    [Fact]
    public async Task GovMe_ForAGovUser_ReturnsIrpIdAndFirstName()
    {
        var me = await _client.SignInAsync(_factory, "official@example.com");
        await SendAsync(HttpMethod.Put, "/v1/users/me/profile", me.AccessToken, new { firstName = "Amina", lastName = "El Idrissi" });
        await GrantAsync(await UserIdAsync(me.AccessToken), "IRP-0042");

        var response = await SendAsync(HttpMethod.Get, "/v1/gov/me", me.AccessToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var gov = await response.Content.ReadFromJsonAsync<GovStatusResponse>();
        Assert.Equal("active", gov!.Status);
        Assert.Equal("IRP-0042", gov.IrpId);
        Assert.Equal("Amina", gov.FirstName);
    }

    [Fact]
    public async Task GovMe_AfterRevocation_Is403()
    {
        var me = await _client.SignInAsync(_factory, "former@example.com");
        await GrantAsync(await UserIdAsync(me.AccessToken), "IRP-0001", revokedAt: DateTimeOffset.UtcNow);
        Assert.Equal(HttpStatusCode.Forbidden, (await SendAsync(HttpMethod.Get, "/v1/gov/me", me.AccessToken)).StatusCode);
    }

    [Fact]
    public async Task GovMe_OnlySeesTheCallersOwnStatus()
    {
        var official = await _client.SignInAsync(_factory, "official2@example.com");
        var other = await _client.SignInAsync(_factory, "other@example.com");
        await GrantAsync(await UserIdAsync(official.AccessToken), "IRP-0777");
        Assert.Equal(HttpStatusCode.Forbidden, (await SendAsync(HttpMethod.Get, "/v1/gov/me", other.AccessToken)).StatusCode);
    }
}
