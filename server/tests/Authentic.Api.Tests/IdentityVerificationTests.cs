using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Authentic.Api.Identity;
using Authentic.Api.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace Authentic.Api.Tests;

/// <summary>The verification state machine: nothing reaches "verified" unless every required check passed.</summary>
public class VerificationRulesTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 15, 10, 0, 0, TimeSpan.Zero);

    private static VerificationCase InReview(params string[] passed)
    {
        var c = VerificationRules.NewCase(Guid.NewGuid(), "passport", Now);
        foreach (var check in c.Checks.Where(x => passed.Contains(x.Name))) check.Result = CheckResult.Passed;
        VerificationRules.Decide(c, VerificationStatus.ManualReview, null, Now);
        return c;
    }

    [Fact]
    public void NewCase_IsPending_WithEveryRequiredCheckPending()
    {
        var c = VerificationRules.NewCase(Guid.NewGuid(), "passport", Now);
        Assert.Equal(VerificationStatus.Pending, c.Status);
        Assert.Equal(VerificationRules.RequiredChecks, c.Checks.Select(x => x.Name));
        Assert.All(c.Checks, x => Assert.Equal(CheckResult.Pending, x.Result));
    }

    [Fact]
    public void Verify_FailsUnlessAllRequiredChecksPassed()
    {
        // Document and data fine, but no liveness or face match: e.g. OCR alone.
        var c = InReview("document_authenticity", "data_consistency");
        var error = Assert.Throws<VerificationRuleException>(() =>
            VerificationRules.Decide(c, VerificationStatus.Verified, null, Now));
        Assert.Contains("liveness", error.Message);
        Assert.Contains("face_match", error.Message);
        Assert.Equal(VerificationStatus.ManualReview, c.Status);
    }

    [Fact]
    public void Verify_SucceedsWhenAllRequiredChecksPassed()
    {
        var c = InReview(VerificationRules.RequiredChecks);
        VerificationRules.Decide(c, VerificationStatus.Verified, null, Now);
        Assert.Equal(VerificationStatus.Verified, c.Status);
        Assert.Equal(Now, c.DecidedAt);
    }

    [Fact]
    public void PendingCase_CannotJumpStraightToVerified()
    {
        var c = VerificationRules.NewCase(Guid.NewGuid(), "passport", Now);
        foreach (var check in c.Checks) check.Result = CheckResult.Passed;
        Assert.Throws<VerificationRuleException>(() => VerificationRules.Decide(c, VerificationStatus.Verified, null, Now));
    }

    [Fact]
    public void DecidedCases_AreFinal_AndRejectionNeedsAReason()
    {
        var c = InReview();
        Assert.Throws<VerificationRuleException>(() => VerificationRules.Decide(c, VerificationStatus.Rejected, " ", Now));
        VerificationRules.Decide(c, VerificationStatus.Rejected, "Document expired", Now);
        Assert.Throws<VerificationRuleException>(() => VerificationRules.Decide(c, VerificationStatus.ManualReview, null, Now));
    }
}

public sealed class IdentityVerificationApiTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public IdentityVerificationApiTests() => _client = _factory.CreateClientFrom("203.0.113.60");

    public void Dispose() => _factory.Dispose();

    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string path, string token, object? body = null)
    {
        using var request = new HttpRequestMessage(method, path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (body is not null) request.Content = JsonContent.Create(body);
        return await _client.SendAsync(request);
    }

    [Fact]
    public async Task Start_OpensAPendingCase_AndCurrentReturnsIt()
    {
        var tokens = await _client.SignInAsync(_factory, "idv@example.com");
        Assert.Equal(HttpStatusCode.NotFound, (await SendAsync(HttpMethod.Get, "/v1/identity/verifications/current", tokens.AccessToken)).StatusCode);

        var created = await SendAsync(HttpMethod.Post, "/v1/identity/verifications", tokens.AccessToken, new { documentType = "Passport" });
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var body = (await created.Content.ReadFromJsonAsync<VerificationResponse>())!;
        Assert.Equal("pending", body.Status);
        Assert.Equal("passport", body.DocumentType);
        Assert.All(body.Checks, x => Assert.Equal("pending", x.Result));

        var current = await SendAsync(HttpMethod.Get, "/v1/identity/verifications/current", tokens.AccessToken);
        Assert.Equal(body.Id, (await current.Content.ReadFromJsonAsync<VerificationResponse>())!.Id);

        await using var db = _factory.CreateDbContext();
        Assert.True(await db.AuditEvents.AnyAsync(e => e.Action == "identity.verification_started"));
    }

    [Fact]
    public async Task Start_RejectsUnknownDocumentTypes_AndASecondOpenCase()
    {
        var tokens = await _client.SignInAsync(_factory, "idv2@example.com");
        var bad = await SendAsync(HttpMethod.Post, "/v1/identity/verifications", tokens.AccessToken, new { documentType = "library_card" });
        Assert.Equal(HttpStatusCode.BadRequest, bad.StatusCode);
        Assert.Equal("invalid_document_type", await bad.ProblemCodeAsync());

        Assert.Equal(HttpStatusCode.Created,
            (await SendAsync(HttpMethod.Post, "/v1/identity/verifications", tokens.AccessToken, new { documentType = "european_id" })).StatusCode);
        var second = await SendAsync(HttpMethod.Post, "/v1/identity/verifications", tokens.AccessToken, new { documentType = "passport" });
        Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
    }

    [Fact]
    public async Task Start_InParallel_OpensExactlyOneCase()
    {
        var tokens = await _client.SignInAsync(_factory, "idv-race@example.com");
        var results = await Task.WhenAll(Enumerable.Range(0, 8).Select(_ =>
            SendAsync(HttpMethod.Post, "/v1/identity/verifications", tokens.AccessToken, new { documentType = "passport" })));
        Assert.Single(results, r => r.StatusCode == HttpStatusCode.Created);
        Assert.All(results.Where(r => r.StatusCode != HttpStatusCode.Created), r => Assert.Equal(HttpStatusCode.Conflict, r.StatusCode));
    }

    [Fact]
    public async Task Database_RefusesVerifiedWithoutPassedChecks_EvenForDirectSql()
    {
        var tokens = await _client.SignInAsync(_factory, "idv-db@example.com");
        var created = await SendAsync(HttpMethod.Post, "/v1/identity/verifications", tokens.AccessToken, new { documentType = "passport" });
        var id = (await created.Content.ReadFromJsonAsync<VerificationResponse>())!.Id;

        await using var db = _factory.CreateDbContext();
        var error = await Assert.ThrowsAsync<Npgsql.PostgresException>(() =>
            db.Database.ExecuteSqlInterpolatedAsync($"UPDATE identity.verification_cases SET status = 'verified' WHERE id = {id}"));
        Assert.Contains("cannot be verified", error.MessageText);

        // With all four checks passed, the same update is allowed.
        await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE identity.verification_checks SET result = 'passed' WHERE case_id = {id}");
        Assert.Equal(1, await db.Database.ExecuteSqlInterpolatedAsync($"UPDATE identity.verification_cases SET status = 'verified' WHERE id = {id}"));
    }

    [Fact]
    public async Task Endpoints_RequireAToken()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetAsync("/v1/identity/verifications/current")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await _client.PostAsJsonAsync("/v1/identity/verifications", new { documentType = "passport" })).StatusCode);
    }
}
