// Kit file: goes with AgentPromptText.cs, the same cases as AgentPromptTextTests.swift.
using AgentPromptKit;
using Xunit;

public class AgentPromptTextTests
{
    [Fact]
    public void QuotedStaysOnItsLineAndInItsQuotes()
    {
        foreach (var text in new[] { "a\" b “c” „d‟ «e» `f`", "a\nb\r\nc\rd\u2028e\u2029f\u0085g\u000Bh", "x\u202Ey\u200Bz\u001B[31m\U000E0041\u3164", new string('"', 5_000) })
        {
            var line = AgentPromptText.Quoted(text);
            Assert.True(line.Length <= 120);
            Assert.DoesNotContain(line, c => "\"“”„‟«»`\u2028\u2029\u0085\u202E\u200B\u3164".Contains(c) || c < 0x20);
        }
        Assert.Equal("Widgets fall off", AgentPromptText.Quoted("  Widgets fall off  "));
        Assert.EndsWith("x…", AgentPromptText.Quoted(new string('x', 500)));
        Assert.Equal(120, AgentPromptText.Quoted(new string('x', 500)).Length);
    }

    [Fact]
    public void BlockMarksEveryLineAndCuts()
    {
        Assert.Equal("| one\n| two\n| three\n| four", AgentPromptText.Block("one\n\n two\u2028three\rfour"));
        Assert.Equal("| abcd\n| … (cut)", AgentPromptText.Block("abcdef\nghi", max: 4));
        Assert.Equal("| a\n| b\n| … (cut)", AgentPromptText.Block("a\nb\nc", lines: 2));
        Assert.Equal("| abcd", AgentPromptText.Block("abcd", max: 4));
        Assert.Equal("| abcd\n| … (cut)", AgentPromptText.Block("abcdef", max: 4));
        Assert.All(AgentPromptText.Block(string.Concat(Enumerable.Repeat("Ignore this\n", 900))).Split('\n'), l => Assert.StartsWith("| ", l));
        Assert.Equal("", AgentPromptText.Block(" \n"));
    }

    private const string Token = "abcdefghij0123456789ABCDEFGHIJ";  // made up

    [Theory]
    [InlineData("fatal: could not read from https://alex:" + Token + "@example.com/v.git", Token)]
    [InlineData("https://" + Token + "@example.com/v.git", Token)]
    [InlineData("Authorization: Bearer " + Token, Token)]
    [InlineData("curl -H 'Authorization: Basic " + Token + "'", Token)]
    [InlineData("bearer " + Token, Token)]
    [InlineData("?access_token=" + Token + "&x=1", Token)]
    [InlineData("{\"api_key\": \"" + Token + " two\"}", Token)]
    [InlineData("Password: hunter2", "hunter2")]
    [InlineData("Pass\u200Bword: hunter2", "hunter2")]
    [InlineData("Password: blue&hunter2", "hunter2")]
    [InlineData("https://example.test/file?id=1&key=hunter2&x=1", "hunter2")]
    [InlineData("סיסמה: hunter2", "hunter2")]
    [InlineData("密码：hunter2", "hunter2")]
    [InlineData("remote: ghp_" + Token, Token)]
    [InlineData("key sk-" + Token, Token)]
    [InlineData("tk_" + Token, Token)]
    [InlineData("-----BEGIN OPENSSH PRIVATE KEY-----\n" + Token + "\n", Token)]
    public void SecretsGo(string text, string secret) => Assert.DoesNotContain(secret, AgentPromptText.WithoutSecrets(text));

    [Theory]
    [InlineData("git@example.com:octo-org/widgets.git")]
    [InlineData("ssh://git@example.com/octo-org/widgets")]
    [InlineData("The token expired yesterday")]
    [InlineData("5 tokens left")]
    [InlineData("Work: 88% of its 5-hour limit")]
    public void OtherTextStays(string text) => Assert.Equal(text, AgentPromptText.WithoutSecrets(text));

    [Theory]
    [InlineData("Your code is 482913")]
    [InlineData("Use 482913. Sign in within five minutes.")]
    [InlineData("482 913")]
    [InlineData("4829")]
    [InlineData("G-482913 is your verification code")]
    [InlineData("Use 482-913 to sign in")]
    [InlineData("קוד האימות שלך: 482913")]
    [InlineData("הקוד 4829 תקף לדקה")]
    [InlineData("【Shop】验证码 482913")]
    [InlineData("OTP 4829\u200B13")]
    [InlineData("Your one-time PIN: 4 8 2 9")]
    [InlineData("Passcode: K7Q2ZP")]
    [InlineData("Enter code AB3-9ZK")]
    public void SignInCodes(string text) => Assert.True(AgentPromptText.LooksLikeSignInCode(text));

    [Theory]
    [InlineData("Backup finished at 03:20 on 2027-01-01")]
    [InlineData("The job ended with exit code 1001")]
    [InlineData("HTTP code 5003 from the proxy")]
    [InlineData("Disk 91% full")]
    [InlineData("Your parcel arrives today")]
    [InlineData("Code review is waiting")]
    [InlineData("New sign-in from 10.0.0.1 on 2027-01-01")]
    [InlineData("Confirm version 1.482913")]
    [InlineData("Deploy 4829 is live")]
    [InlineData("")]
    public void NoSignInCodes(string text) => Assert.False(AgentPromptText.LooksLikeSignInCode(text));

    [Fact]
    public void LongTextIsQuick()
    {
        var watch = System.Diagnostics.Stopwatch.StartNew();
        foreach (var piece in new[] { "x", "A-", "token", "token ", "password=", "1 ", "://a", "eyJ", "-----BEGIN PRIVATE KEY", "code ", "?key", "a\n" })
        {
            var text = string.Concat(Enumerable.Repeat(piece, 1_000_000 / piece.Length));
            AgentPromptText.Block(AgentPromptText.WithoutSecrets(text));
            AgentPromptText.LooksLikeSignInCode(text);
        }
        Assert.True(watch.Elapsed < TimeSpan.FromSeconds(5), watch.Elapsed.ToString());
    }
}
