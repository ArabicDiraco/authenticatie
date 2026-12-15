using System.Text.Json;
using Authentic.Api.Audit;
using Authentic.Api.Auth;

namespace Authentic.Api.Tests;

public class AuthCryptoTests
{
    [Theory]
    [InlineData(6)]
    [InlineData(8)]
    public void GenerateNumericCode_HasExactLengthAndOnlyDigits(int length)
    {
        for (var i = 0; i < 2000; i++)
        {
            var code = AuthCrypto.GenerateNumericCode(length);
            Assert.Equal(length, code.Length);
            Assert.True(code.All(char.IsAsciiDigit));
        }
    }

    [Fact]
    public void GenerateNumericCode_UsesEveryDigitInEveryPosition()
    {
        // 20 000 codes: every digit should appear in every position (a stuck or biased generator would not).
        var seen = new bool[6, 10];
        for (var i = 0; i < 20_000; i++)
        {
            var code = AuthCrypto.GenerateNumericCode(6);
            for (var p = 0; p < 6; p++) seen[p, code[p] - '0'] = true;
        }
        foreach (var hit in seen) Assert.True(hit);
    }

    [Theory]
    [InlineData("  Sam@Example.COM ", "sam@example.com")]
    [InlineData("a.b+tag@sub.example.nl", "a.b+tag@sub.example.nl")]
    public void NormalizeEmail_TrimsAndLowercases(string input, string expected) =>
        Assert.Equal(expected, AuthCrypto.NormalizeEmail(input));

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("no-at-sign")]
    [InlineData("a@b")]
    [InlineData("a@b.c")]
    [InlineData("two@@example.com")]
    [InlineData("space in@example.com")]
    public void NormalizeEmail_RejectsImplausibleAddresses(string? input) =>
        Assert.Null(AuthCrypto.NormalizeEmail(input));

    [Fact]
    public void NormalizeEmail_RejectsOverlongAddress() =>
        Assert.Null(AuthCrypto.NormalizeEmail(new string('a', 250) + "@example.com"));

    [Theory]
    [InlineData("123456", 6, true)]
    [InlineData("12345", 6, false)]
    [InlineData("12345a", 6, false)]
    [InlineData("١٢٣٤٥٦", 6, false)] // Arabic-Indic digits are not accepted
    [InlineData(null, 6, false)]
    public void IsNumericCode(string? code, int length, bool expected) =>
        Assert.Equal(expected, AuthCrypto.IsNumericCode(code, length));

    [Fact]
    public void Hmac_DependsOnKeyAndValue()
    {
        var k1 = new byte[32];
        var k2 = new byte[32];
        k2[0] = 1;
        Assert.Equal(AuthCrypto.Hmac(k1, "x"), AuthCrypto.Hmac(k1, "x"));
        Assert.NotEqual(AuthCrypto.Hmac(k1, "x"), AuthCrypto.Hmac(k2, "x"));
        Assert.NotEqual(AuthCrypto.Hmac(k1, "x"), AuthCrypto.Hmac(k1, "y"));
        Assert.Equal(64, AuthCrypto.Hmac(k1, "x").Length);
    }

    [Fact]
    public void HexEquals_ComparesExactly()
    {
        Assert.True(AuthCrypto.HexEquals("abcd", "abcd"));
        Assert.False(AuthCrypto.HexEquals("abcd", "abce"));
        Assert.False(AuthCrypto.HexEquals("abcd", "abcdef"));
    }

    [Fact]
    public void NewOpaqueToken_Is256BitBase64Url()
    {
        var tokens = Enumerable.Range(0, 100).Select(_ => AuthCrypto.NewOpaqueToken()).ToList();
        Assert.Equal(100, tokens.Distinct().Count());
        Assert.All(tokens, t =>
        {
            Assert.Equal(43, t.Length);
            Assert.DoesNotContain('+', t);
            Assert.DoesNotContain('/', t);
            Assert.DoesNotContain('=', t);
        });
    }
}

public class AuditCanonicalizationTests
{
    [Fact]
    public void Canonicalize_IsIndependentOfKeyOrderAndWhitespace()
    {
        using var a = JsonDocument.Parse("""{ "b": 1, "a": { "y": [1, 2], "x": "s" } }""");
        using var b = JsonDocument.Parse("""{"a":{"x":"s","y":[1,2]},"b":1}""");
        Assert.Equal(AuditLog.Canonicalize(a.RootElement), AuditLog.Canonicalize(b.RootElement));
        Assert.Equal("""{"a":{"x":"s","y":[1,2]},"b":1}""", AuditLog.Canonicalize(a.RootElement));
    }
}
