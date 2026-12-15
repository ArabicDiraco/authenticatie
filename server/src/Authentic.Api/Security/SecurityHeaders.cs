namespace Authentic.Api.Security;

/// <summary>
/// Security headers on every response. Everything this API returns is either a secret (tokens,
/// codes) or personal data, so nothing may be cached, framed, sniffed or leak a referrer.
/// Found by the local DAST run of 2026-12-15 (VULNERABILITY_REGISTER.md, AUTH-2026-001).
/// </summary>
public static class SecurityHeaders
{
    public static IApplicationBuilder UseSecurityHeaders(this IApplicationBuilder app) =>
        app.Use(async (context, next) =>
        {
            context.Response.OnStarting(() =>
            {
                var h = context.Response.Headers;
                h["Cache-Control"] = "no-store";
                h["Pragma"] = "no-cache";
                h["X-Content-Type-Options"] = "nosniff";
                h["X-Frame-Options"] = "DENY";
                h["Referrer-Policy"] = "no-referrer";
                h["Content-Security-Policy"] = "default-src 'none'; frame-ancestors 'none'; base-uri 'none'";
                h["Cross-Origin-Resource-Policy"] = "same-origin";
                h["Cross-Origin-Opener-Policy"] = "same-origin";
                h["Cross-Origin-Embedder-Policy"] = "require-corp";
                h["X-Permitted-Cross-Domain-Policies"] = "none";
                h["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()";
                h.Remove("Server");
                return Task.CompletedTask;
            });
            await next();
        });
}
