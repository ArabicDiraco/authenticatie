using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Authentic.Api.Auth;

namespace Authentic.Api.Tests.Infrastructure;

public static class ApiHelpers
{
    public static Task<HttpResponseMessage> StartAsync(this HttpClient client, string email, bool prefer = false) =>
        client.PostAsJsonAsync("/v1/auth/email/start", new { email, preferEmailContact = prefer });

    public static Task<HttpResponseMessage> VerifyAsync(this HttpClient client, string email, string code) =>
        client.PostAsJsonAsync("/v1/auth/email/verify", new { email, code });

    public static Task<HttpResponseMessage> RefreshAsync(this HttpClient client, string refreshToken) =>
        client.PostAsJsonAsync("/v1/auth/token/refresh", new { refreshToken });

    public static async Task<HttpResponseMessage> GetMeAsync(this HttpClient client, string accessToken)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "/v1/me");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return await client.SendAsync(request);
    }

    public static async Task<HttpResponseMessage> LogoutAsync(this HttpClient client, string accessToken)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/v1/auth/logout");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return await client.SendAsync(request);
    }

    /// <summary>Full happy path: start, read the emailed code, verify.</summary>
    public static async Task<TokenResponse> SignInAsync(this HttpClient client, AuthenticApiFactory factory, string email)
    {
        (await client.StartAsync(email)).EnsureSuccessStatusCode();
        var response = await client.VerifyAsync(email, factory.Emails.LastCodeFor(email));
        response.EnsureSuccessStatusCode();
        return (await response.Content.ReadFromJsonAsync<TokenResponse>())!;
    }

    public static async Task<string?> ProblemCodeAsync(this HttpResponseMessage response)
    {
        var json = await response.Content.ReadAsStringAsync();
        if (string.IsNullOrEmpty(json)) return null;
        using var doc = JsonDocument.Parse(json);
        return doc.RootElement.TryGetProperty("code", out var code) ? code.GetString() : null;
    }

    /// <summary>A code guaranteed to differ from <paramref name="code"/>.</summary>
    public static string WrongCode(string code) =>
        string.Concat(code.Select(c => (char)('0' + (c - '0' + 1) % 10)));
}
