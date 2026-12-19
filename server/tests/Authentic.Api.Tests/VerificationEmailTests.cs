using System.Net.Mail;
using Authentic.Api.Email;

namespace Authentic.Api.Tests;

public class VerificationEmailTests
{
    [Fact]
    public void Message_HasPlainTextAndHtml_WithInlineImages()
    {
        using var message = new MailMessage("no-reply@authic.org", "user@example.com");
        VerificationEmailHtml.AddTo(message, "123456", TimeSpan.FromMinutes(10));

        Assert.Equal(2, message.AlternateViews.Count);
        Assert.Equal("text/plain", message.AlternateViews[0].ContentType.MediaType);
        var html = message.AlternateViews[1];
        Assert.Equal("text/html", html.ContentType.MediaType);
        Assert.Equal(2, html.LinkedResources.Count);
        Assert.All(html.LinkedResources, r => Assert.True(r.ContentStream.Length > 1000));
    }

    [Fact]
    public void Html_ShowsTheCode_TheLifetime_AndOnlyInlineImages()
    {
        var html = VerificationEmailHtml.Render("123456", TimeSpan.FromMinutes(10));
        Assert.Contains("1\u20092\u20093\u20094\u20095\u20096", html);
        Assert.Contains("10 minutes", html);
        Assert.Contains($"cid:{VerificationEmailHtml.LockId}", html);
        Assert.DoesNotContain("<img src=\"http", html);
    }

    [Fact]
    public void Html_EncodesTheCode()
    {
        var html = VerificationEmailHtml.Render("<b>", TimeSpan.FromMinutes(10));
        Assert.DoesNotContain("<b>", html);
    }
}
