using System.Net;
using System.Net.Mail;
using System.Net.Mime;
using System.Reflection;

namespace Authentic.Api.Email;

/// <summary>
/// HTML version of the verification email (docs/EMAIL.md). Table layout and inline styles so it
/// renders the same in Gmail, Outlook and Apple Mail. Images are attached inline (cid:), so no
/// remote images and no tracking.
/// </summary>
public static class VerificationEmailHtml
{
    public const string LockId = "authentic-lock";
    public const string WordmarkId = "authentic-wordmark";

    private const string Font = "'DM Sans',Inter,-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif";

    public static string Render(string code, TimeSpan validFor)
    {
        var digits = WebUtility.HtmlEncode(string.Join("\u2009", code.ToCharArray()));
        var minutes = (int)validFor.TotalMinutes;
        return $$"""
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <meta name="color-scheme" content="light">
        <title>{{WebUtility.HtmlEncode(VerificationEmail.Subject(code))}}</title>
        </head>
        <body style="margin:0;padding:0;background:#FFFFFF;">
        <div style="display:none;max-height:0;overflow:hidden;">Your AUTHENTIC verification code is {{WebUtility.HtmlEncode(code)}}. It is valid for {{minutes}} minutes.</div>
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:#FFFFFF;">
          <tr><td align="center" style="padding:32px 16px;">
            <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:480px;font-family:{{Font}};color:#0B0D10;">
              <tr><td align="center" style="padding-bottom:28px;">
                <img src="cid:{{LockId}}" width="200" height="200" alt="" style="display:block;border:0;width:200px;height:200px;">
              </td></tr>
              <tr><td align="center" style="font-size:28px;line-height:36px;font-weight:700;padding-bottom:16px;">
                Your verification code
              </td></tr>
              <tr><td align="center" style="font-size:16px;line-height:26px;padding:0 8px 28px;">
                You&rsquo;re receiving this e-mail because someone is signing in to AUTHENTIC with this address.
              </td></tr>
              <tr><td align="center" style="background:#F0F2F1;border-radius:10px;padding:30px 12px;">
                <span style="font-size:40px;line-height:44px;font-weight:700;letter-spacing:2px;font-variant-numeric:tabular-nums;">{{digits}}</span>
              </td></tr>
              <tr><td align="center" style="font-size:16px;line-height:24px;padding:28px 8px 0;">
                Enter this code in the AUTHENTIC app.
              </td></tr>
              <tr><td align="center" style="font-size:16px;line-height:28px;color:#6B7480;padding:32px 8px 28px;">
                If you did not try to sign in, you can ignore this email. The code will remain active for {{minutes}} minutes. Never share it: AUTHENTIC will never ask you for it by phone or chat.
              </td></tr>
              <tr><td style="border-top:1px solid #DADDE0;font-size:0;line-height:0;">&nbsp;</td></tr>
              <tr><td align="center" style="padding:28px 0 16px;">
                <img src="cid:{{WordmarkId}}" width="160" alt="Authentic" style="display:block;border:0;width:160px;height:auto;">
              </td></tr>
              <tr><td align="center" style="font-size:14px;line-height:24px;color:#6B7480;">
                If you have any questions, visit <a href="https://authic.org" style="color:#6B7480;text-decoration:underline;">authic.org</a>
              </td></tr>
              <tr><td align="center" style="font-size:12px;line-height:20px;color:#9AA1A9;padding-top:8px;">
                This is an automated message from a send-only address. Replies are not read.
              </td></tr>
            </table>
          </td></tr>
        </table>
        </body>
        </html>
        """;
    }

    /// <summary>Plain text first, HTML second: mail apps show the last part they can render.</summary>
    public static void AddTo(MailMessage message, string code, TimeSpan validFor)
    {
        message.AlternateViews.Add(AlternateView.CreateAlternateViewFromString(
            VerificationEmail.Body(code, validFor), System.Text.Encoding.UTF8, MediaTypeNames.Text.Plain));

        var html = AlternateView.CreateAlternateViewFromString(
            Render(code, validFor), System.Text.Encoding.UTF8, MediaTypeNames.Text.Html);
        html.LinkedResources.Add(Image("Email.lock.png", LockId));
        html.LinkedResources.Add(Image("Email.wordmark.png", WordmarkId));
        message.AlternateViews.Add(html);
    }

    private static LinkedResource Image(string resource, string contentId)
    {
        var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(resource)
            ?? throw new InvalidOperationException($"Embedded email image '{resource}' is missing.");
        return new LinkedResource(stream, "image/png") { ContentId = contentId, TransferEncoding = TransferEncoding.Base64 };
    }
}
