using System.Net;
using System.Net.Mail;
using Microsoft.Extensions.Options;

namespace Authentic.Api.Email;

public interface IEmailSender
{
    Task SendVerificationCodeAsync(string to, string code, TimeSpan validFor, CancellationToken cancellationToken);
}

/// <summary>Configuration section "Email".</summary>
public sealed class EmailOptions
{
    public const string Section = "Email";

    /// <summary>"Log" (Development only) or "Smtp".</summary>
    public string Provider { get; set; } = "Log";
    public string From { get; set; } = "AUTHENTIC <no-reply@authic.org>";
    public SmtpSettings Smtp { get; set; } = new();

    public sealed class SmtpSettings
    {
        public string Host { get; set; } = "";
        public int Port { get; set; } = 587;
        public bool EnableSsl { get; set; } = true;
        public string? UserName { get; set; }
        public string? Password { get; set; }
    }
}

public static class VerificationEmail
{
    public static string Subject(string code) => $"{code} is your AUTHENTIC verification code";

    public static string Body(string code, TimeSpan validFor) =>
        $"""
        Your AUTHENTIC verification code is:

            {code}

        It is valid for {(int)validFor.TotalMinutes} minutes. Never share this code with anyone.
        AUTHENTIC will never ask you for it by phone or chat.

        If you didn't try to sign in, you can ignore this email.

        This is an automated message from a send-only address. Replies are not read.
        """;
}

/// <summary>
/// Development only: writes the code to the server log instead of sending an email.
/// Registration refuses it outside Development (see Program.cs).
/// </summary>
public sealed class LogEmailSender(ILogger<LogEmailSender> logger) : IEmailSender
{
    public Task SendVerificationCodeAsync(string to, string code, TimeSpan validFor, CancellationToken cancellationToken)
    {
        logger.LogWarning("[DEV EMAIL] To: {To} | Subject: {Subject}", to, VerificationEmail.Subject(code));
        return Task.CompletedTask;
    }
}

/// <summary>Sends through any SMTP provider (credentials from configuration / secrets).</summary>
public sealed class SmtpEmailSender(IOptions<EmailOptions> options) : IEmailSender
{
    public async Task SendVerificationCodeAsync(string to, string code, TimeSpan validFor, CancellationToken cancellationToken)
    {
        var o = options.Value;
        using var message = new MailMessage
        {
            From = new MailAddress(o.From),
            Subject = VerificationEmail.Subject(code),
            SubjectEncoding = System.Text.Encoding.UTF8,
        };
        message.To.Add(to);
        // Send-only address: tell mail servers not to send auto-replies (out-of-office) back (RFC 3834).
        message.Headers.Add("Auto-Submitted", "auto-generated");
        message.Headers.Add("X-Auto-Response-Suppress", "All");
        VerificationEmailHtml.AddTo(message, code, validFor);

        using var client = new SmtpClient(o.Smtp.Host, o.Smtp.Port) { EnableSsl = o.Smtp.EnableSsl };
        if (!string.IsNullOrEmpty(o.Smtp.UserName))
            client.Credentials = new NetworkCredential(o.Smtp.UserName, o.Smtp.Password);

        await client.SendMailAsync(message, cancellationToken);
    }
}
