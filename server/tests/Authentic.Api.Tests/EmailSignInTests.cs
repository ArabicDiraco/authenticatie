using System.Net;
using System.Net.Http.Json;
using Authentic.Api.Auth;
using Authentic.Api.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace Authentic.Api.Tests;

/// <summary>End-to-end tests of the email one-time-code flow against a real PostgreSQL database.</summary>
public sealed class EmailSignInTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public EmailSignInTests() => _client = _factory.CreateClientFrom("203.0.113.10");

    public void Dispose() => _factory.Dispose();

    [Fact]
    public async Task Start_ReturnsAccepted_AndEmailsASixDigitCode()
    {
        var response = await _client.StartAsync("Sam@Example.com");

        Assert.Equal(HttpStatusCode.Accepted, response.StatusCode);
        var code = _factory.Emails.LastCodeFor("sam@example.com");
        Assert.Matches("^[0-9]{6}$", code);
    }

    [Theory]
    [InlineData("")]
    [InlineData("not-an-email")]
    public async Task Start_InvalidEmail_Returns400(string email)
    {
        var response = await _client.StartAsync(email);
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Equal("invalid_email", await response.ProblemCodeAsync());
        Assert.Equal(0, _factory.Emails.SentCount);
    }

    [Fact]
    public async Task Start_RespondsIdenticallyForNewAndExistingAccounts()
    {
        await _client.SignInAsync(_factory, "existing@example.com");

        var existing = await _client.StartAsync("existing@example.com");
        var brandNew = await _client.StartAsync("brand-new@example.com");

        Assert.Equal(existing.StatusCode, brandNew.StatusCode);
        Assert.Equal(await existing.Content.ReadAsStringAsync(), await brandNew.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task Verify_CorrectCode_CreatesUser_AndReturnsWorkingTokens()
    {
        var tokens = await _client.SignInAsync(_factory, "new@example.com");

        Assert.False(string.IsNullOrEmpty(tokens.AccessToken));
        Assert.False(string.IsNullOrEmpty(tokens.RefreshToken));
        Assert.Equal(600, tokens.ExpiresIn);

        var me = await _client.GetMeAsync(tokens.AccessToken);
        Assert.Equal(HttpStatusCode.OK, me.StatusCode);
        var body = await me.Content.ReadFromJsonAsync<MeResponse>();
        Assert.Equal("new@example.com", body!.Email);

        await using var db = _factory.CreateDbContext();
        var email = await db.UserEmails.SingleAsync();
        Assert.NotNull(email.VerifiedAt);
        Assert.True(email.IsPrimary);
    }

    [Fact]
    public async Task Verify_SameEmailTwice_ReusesTheSameUser()
    {
        var first = await _client.SignInAsync(_factory, "twice@example.com");
        var second = await _client.SignInAsync(_factory, "twice@example.com");

        var a = await (await _client.GetMeAsync(first.AccessToken)).Content.ReadFromJsonAsync<MeResponse>();
        var b = await (await _client.GetMeAsync(second.AccessToken)).Content.ReadFromJsonAsync<MeResponse>();
        Assert.Equal(a!.UserId, b!.UserId);
        Assert.NotEqual(a.SessionId, b.SessionId);
    }

    [Fact]
    public async Task Verify_CodeCanOnlyBeUsedOnce()
    {
        await _client.StartAsync("once@example.com");
        var code = _factory.Emails.LastCodeFor("once@example.com");

        Assert.Equal(HttpStatusCode.OK, (await _client.VerifyAsync("once@example.com", code)).StatusCode);
        var replay = await _client.VerifyAsync("once@example.com", code);
        Assert.Equal(HttpStatusCode.Gone, replay.StatusCode);
    }

    [Fact]
    public async Task Verify_WrongCode_400_ThenLocksOutAfterFiveAttempts()
    {
        await _client.StartAsync("guess@example.com");
        var code = _factory.Emails.LastCodeFor("guess@example.com");
        var wrong = ApiHelpers.WrongCode(code);

        for (var i = 1; i <= 4; i++)
        {
            var r = await _client.VerifyAsync("guess@example.com", wrong);
            Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
            Assert.Equal("invalid_code", await r.ProblemCodeAsync());
        }

        var fifth = await _client.VerifyAsync("guess@example.com", wrong);
        Assert.Equal((HttpStatusCode)429, fifth.StatusCode);
        Assert.Equal("too_many_attempts", await fifth.ProblemCodeAsync());

        // The real code no longer works either.
        var afterLockout = await _client.VerifyAsync("guess@example.com", code);
        Assert.Equal(HttpStatusCode.Gone, afterLockout.StatusCode);
    }

    [Fact]
    public async Task Verify_ParallelGuesses_CannotExceedTheAttemptLimit()
    {
        await _client.StartAsync("race@example.com");
        var wrong = ApiHelpers.WrongCode(_factory.Emails.LastCodeFor("race@example.com"));

        var responses = await Task.WhenAll(Enumerable.Range(0, 20)
            .Select(_ => _factory.CreateClientFrom("203.0.113.10").VerifyAsync("race@example.com", wrong)));

        // 4 × 400, 1 × 429 (lockout), the rest 410 (no live code left).
        Assert.Equal(4, responses.Count(r => r.StatusCode == HttpStatusCode.BadRequest));
        Assert.Equal(1, responses.Count(r => r.StatusCode == (HttpStatusCode)429));
        Assert.Equal(15, responses.Count(r => r.StatusCode == HttpStatusCode.Gone));

        await using var db = _factory.CreateDbContext();
        var challenge = await db.OtpChallenges.SingleAsync();
        Assert.Equal(5, challenge.Attempts);
        Assert.NotNull(challenge.ConsumedAt);
    }

    [Fact]
    public async Task Verify_ExpiredCode_Returns410()
    {
        await _client.StartAsync("late@example.com");
        var code = _factory.Emails.LastCodeFor("late@example.com");

        _factory.Time.Advance(TimeSpan.FromMinutes(10) + TimeSpan.FromSeconds(1));

        var response = await _client.VerifyAsync("late@example.com", code);
        Assert.Equal(HttpStatusCode.Gone, response.StatusCode);
        Assert.Equal("code_expired", await response.ProblemCodeAsync());
    }

    [Fact]
    public async Task Verify_OldCode_StopsWorkingWhenANewOneIsRequested()
    {
        await _client.StartAsync("resend@example.com");
        var oldCode = _factory.Emails.LastCodeFor("resend@example.com");
        await _client.StartAsync("resend@example.com");
        var newCode = _factory.Emails.LastCodeFor("resend@example.com");

        if (oldCode != newCode) // 1-in-a-million chance they are equal
            Assert.Equal(HttpStatusCode.BadRequest, (await _client.VerifyAsync("resend@example.com", oldCode)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await _client.VerifyAsync("resend@example.com", newCode)).StatusCode);
    }

    [Fact]
    public async Task Verify_MalformedCode_Returns400WithoutUsingAnAttempt()
    {
        await _client.StartAsync("format@example.com");

        var response = await _client.VerifyAsync("format@example.com", "12ab");
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);

        await using var db = _factory.CreateDbContext();
        Assert.Equal(0, (await db.OtpChallenges.SingleAsync()).Attempts);
    }

    [Fact]
    public async Task Start_IsRateLimitedPerAddress()
    {
        for (var i = 0; i < 5; i++)
            Assert.Equal(HttpStatusCode.Accepted, (await _client.StartAsync("busy@example.com")).StatusCode);

        var sixth = await _client.StartAsync("busy@example.com");
        Assert.Equal((HttpStatusCode)429, sixth.StatusCode);
        Assert.Equal("rate_limited", await sixth.ProblemCodeAsync());
        Assert.True(sixth.Headers.Contains("Retry-After"));
        Assert.Equal(5, _factory.Emails.SentCount);

        // After an hour the address can receive codes again.
        _factory.Time.Advance(TimeSpan.FromMinutes(61));
        Assert.Equal(HttpStatusCode.Accepted, (await _client.StartAsync("busy@example.com")).StatusCode);
    }

    [Fact]
    public async Task Start_IsRateLimitedPerIpAddress()
    {
        var client = _factory.CreateClientFrom("198.51.100.7");
        for (var i = 0; i < 20; i++)
            Assert.Equal(HttpStatusCode.Accepted, (await client.StartAsync($"user{i}@example.com")).StatusCode);

        Assert.Equal((HttpStatusCode)429, (await client.StartAsync("user20@example.com")).StatusCode);

        // A different IP is unaffected.
        Assert.Equal(HttpStatusCode.Accepted, (await _factory.CreateClientFrom("198.51.100.8").StartAsync("user20@example.com")).StatusCode);
    }

    [Fact]
    public async Task CodesAndAddresses_AreNeverStoredInPlaintext()
    {
        await _client.StartAsync("secret@example.com");
        var code = _factory.Emails.LastCodeFor("secret@example.com");

        await using var db = _factory.CreateDbContext();
        var challenge = await db.OtpChallenges.SingleAsync();
        Assert.DoesNotContain(code, challenge.CodeHash);
        Assert.DoesNotContain("secret", challenge.DestinationHash);
        Assert.Equal(64, challenge.CodeHash.Length);
    }
}
