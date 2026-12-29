using Authentic.Api.Gov;
using Authentic.Api.Security;
using Authentic.Api.Approvals;
using Authentic.Api.Identity;
using Authentic.Api.Audit;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Authentic.Api.Email;
using Authentic.Api.Passkeys;
using Authentic.Api.Users;
using Fido2NetLib;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

var builder = WebApplication.CreateBuilder(args);
var isDevelopment = builder.Environment.IsDevelopment() || builder.Environment.IsEnvironment("Testing");

// Configuration
builder.Services.Configure<AuthOptions>(builder.Configuration.GetSection(AuthOptions.Section));
builder.Services.Configure<ApprovalOptions>(builder.Configuration.GetSection(ApprovalOptions.Section));
if (!isDevelopment)
{
    // Bank-grade floor: configuration can't quietly weaken approvals outside Development.
    var approvals = builder.Configuration.GetSection(ApprovalOptions.Section).Get<ApprovalOptions>() ?? new ApprovalOptions();
    if (approvals.NewDevicePaymentDelay < TimeSpan.FromHours(1))
        throw new InvalidOperationException("Approvals:NewDevicePaymentDelay must be at least 1 hour outside Development.");
    if (approvals.RequestLifetime > TimeSpan.FromMinutes(5))
        throw new InvalidOperationException("Approvals:RequestLifetime may be at most 5 minutes (PSD2 RTS).");
}
builder.Services.Configure<EmailOptions>(builder.Configuration.GetSection(EmailOptions.Section));
builder.Services.Configure<PasskeyOptions>(builder.Configuration.GetSection(PasskeyOptions.Section));
builder.Services.Configure<UserDataOptions>(builder.Configuration.GetSection(UserDataOptions.Section));
if (!isDevelopment)
{
    var userData = builder.Configuration.GetSection(UserDataOptions.Section).Get<UserDataOptions>() ?? new UserDataOptions();
    if (userData.StepUpWindow > TimeSpan.FromMinutes(15))
        throw new InvalidOperationException("UserData:StepUpWindow may be at most 15 minutes outside Development.");
    if (userData.DeletionGraceDays is < 1 or > 90)
        throw new InvalidOperationException("UserData:DeletionGraceDays must be between 1 and 90.");
}

// Core services
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton<AuthKeys>();
builder.Services.AddSingleton<TokenService>();
builder.Services.AddScoped<AuditLog>();
builder.Services.AddSingleton<FieldEncryption>();
builder.Services.AddScoped<AccountDeletion>();
builder.Services.AddHostedService<AccountDeletionWorker>();

// Passkeys (WebAuthn): the second sign-in factor after the email code.
var passkeyConfig = builder.Configuration.GetSection(PasskeyOptions.Section).Get<PasskeyOptions>() ?? new PasskeyOptions();
builder.Services.AddSingleton<IFido2>(new Fido2(new Fido2Configuration
{
    ServerDomain = passkeyConfig.RpId,
    ServerName = passkeyConfig.RpName,
    Origins = new HashSet<string>(passkeyConfig.Origins),
    TimestampDriftTolerance = 300_000,
}));
builder.Services.AddScoped<PasskeyService>();
builder.Services.AddDbContext<AuthenticDbContext>(o =>
    o.UseNpgsql(builder.Configuration.GetConnectionString("Authentic")
                ?? throw new InvalidOperationException("ConnectionStrings:Authentic is not configured.")));

// Email: the log sender only exists for local development; production must use a real provider.
var emailProvider = builder.Configuration[$"{EmailOptions.Section}:Provider"] ?? "Log";
switch (emailProvider)
{
    case "Smtp":
        // The password only comes from the secret store (env var Email__Smtp__Password), never from git.
        var smtp = builder.Configuration.GetSection($"{EmailOptions.Section}:Smtp");
        if (string.IsNullOrWhiteSpace(smtp["Host"]))
            throw new InvalidOperationException("Email:Smtp:Host is not configured.");
        if (!string.IsNullOrWhiteSpace(smtp["UserName"]) && string.IsNullOrEmpty(smtp["Password"]))
            throw new InvalidOperationException("Email:Smtp:Password is not configured (set Email__Smtp__Password).");
        builder.Services.AddSingleton<IEmailSender, SmtpEmailSender>();
        break;
    case "Log" when isDevelopment:
        builder.Services.AddSingleton<IEmailSender, LogEmailSender>();
        break;
    default:
        throw new InvalidOperationException(
            $"Email:Provider '{emailProvider}' is not allowed in {builder.Environment.EnvironmentName}. Configure 'Smtp'.");
}

// Authentication: ES256 access tokens; a revoked session is rejected immediately.
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer();
builder.Services.AddOptions<JwtBearerOptions>(JwtBearerDefaults.AuthenticationScheme)
    .Configure<TokenService>((o, tokens) =>
    {
        o.MapInboundClaims = false;
        o.TokenValidationParameters = tokens.ValidationParameters();
        o.Events = new JwtBearerEvents
        {
            OnTokenValidated = async context =>
            {
                var db = context.HttpContext.RequestServices.GetRequiredService<AuthenticDbContext>();
                if (!AuthEndpoints.TryGetIds(context.Principal!, out _, out var sessionId) ||
                    !await db.Sessions.AnyAsync(s => s.Id == sessionId && s.RevokedAt == null))
                {
                    context.Fail("Session revoked.");
                }
            },
        };
    });
builder.Services.AddAuthorization();

// Errors: RFC 9457 problem details, no stack traces.
builder.Services.AddProblemDetails();

// OpenAPI document at /openapi/v1.json
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(c => c.SwaggerDoc("v1", new() { Title = "AUTHENTIC API", Version = "v1" }));

// Behind a TLS-terminating proxy: trust X-Forwarded-For only from configured proxies.
builder.Services.Configure<ForwardedHeadersOptions>(o =>
{
    o.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    // Besides loopback, believe only the proxy's own network (e.g. "172.30.77.0/24"): the rate limits per IP depend on it.
    foreach (var network in builder.Configuration.GetSection("Proxy:TrustedNetworks").Get<string[]>() ?? [])
        o.KnownNetworks.Add(Microsoft.AspNetCore.HttpOverrides.IPNetwork.Parse(network));
});

// Malformed request bodies are always a 400 problem, never a 500 with a stack trace
// (ASP.NET throws on them in Development by default; ZAP finding AUTH-2026-002).
builder.Services.Configure<Microsoft.AspNetCore.Routing.RouteHandlerOptions>(o => o.ThrowOnBadRequest = false);

// No "Server: Kestrel" banner.
builder.WebHost.ConfigureKestrel(k => k.AddServerHeader = false);

var app = builder.Build();

// Fail fast on missing secrets instead of at the first request.
_ = app.Services.GetRequiredService<AuthKeys>();
_ = app.Services.GetRequiredService<FieldEncryption>();

app.UseForwardedHeaders();
app.UseSecurityHeaders();
app.UseExceptionHandler();
app.UseStatusCodePages();
if (!isDevelopment) app.UseHsts();

// The API description is for developers; production only serves it when OpenApi:Expose is set.
if (app.Configuration.GetValue("OpenApi:Expose", isDevelopment))
    app.UseSwagger(o => o.RouteTemplate = "openapi/{documentName}.json");
app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/health", () => Results.Ok(new { status = "ok" })).WithTags("System");
app.MapAuthEndpoints();
app.MapAccountEndpoints();
app.MapVerificationEndpoints();
app.MapApprovalEndpoints();
app.MapPasskeyEndpoints();
app.MapRecoveryEndpoints();
app.MapUserEndpoints();
app.MapGovEndpoints();

if (app.Configuration.GetValue<bool>("Database:MigrateOnStartup"))
{
    using var scope = app.Services.CreateScope();
    scope.ServiceProvider.GetRequiredService<AuthenticDbContext>().Database.Migrate();
}

app.Run();

public partial class Program;
