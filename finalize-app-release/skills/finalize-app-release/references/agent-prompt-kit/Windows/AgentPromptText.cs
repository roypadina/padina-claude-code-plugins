// Kit file: the C# twin of AgentPromptText.swift (finalize-app-release/references/agent-prompt-kit). The same bytes in every
// Windows app that has Copy for Agent, with its tests. Change it there, both languages together.
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace AgentPromptKit;

/// <summary>The parts of a Copy for Agent prompt that must be right in every app: text from outside stays data, secrets and sign-in
/// codes stay out.</summary>
public static partial class AgentPromptText
{
    /// <summary>One line for "…": no line breaks, control or invisible characters, no quotes that could end it, at most `max`.</summary>
    public static string Quoted(string text, int max = 120)
    {
        var safe = new StringBuilder();
        foreach (var c in OneLine(text)) safe.Append("\"“”„‟«»`".Contains(c) ? '\'' : c);
        return Cut(safe.ToString(), max, out var cut) is var line && cut ? Cut(line, max - 1, out _) + "…" : line;
    }

    /// <summary>Several lines, each after `| `, so that none can pass for a line of the prompt. At most `max` characters and `lines` lines.</summary>
    public static string Block(string text, int max = 1_500, int lines = 30)
    {
        var all = Breaks(Start(text)).Split('\n').Select(OneLine).Where(l => l.Length > 0).ToList();
        var result = new List<string>();
        int left = max;
        foreach (var line in all.Take(lines))
        {
            if (left <= 0) break;
            result.Add("| " + Cut(line, left, out _));
            left -= new StringInfo(line).LengthInTextElements;
        }
        if (left < 0 || all.Count > result.Count) result.Add("| … (cut)");
        return string.Join("\n", result);
    }

    /// <summary>Tokens, keys and passwords become `[removed]`. A safety net: never copy a field that is meant to hold one.</summary>
    public static string WithoutSecrets(string text)
    {
        text = Visible(Start(text));
        foreach (var (pattern, replacement) in Secrets) text = pattern.Replace(text, replacement);
        return text;
    }

    /// <summary>A sign-in code, or so close to one that its text must not be copied. Wrong the safe way: an order number beside "code" counts.</summary>
    public static bool LooksLikeSignInCode(string text)
    {
        var plain = NotCodes().Replace(Visible(Start(text)), " ");
        if (OnlyNumber().IsMatch(plain)) return true;
        if (CodeWords().IsMatch(plain) && (Number().IsMatch(plain) || Mixed().IsMatch(plain))) return true;
        return SignInWords().IsMatch(plain) && SixDigits().IsMatch(plain);
    }

    // ASCII digits and boundaries as in the Swift file's patterns where it matters; no pattern can run away on long text.
    [GeneratedRegex(@"\b\d{4}-\d\d-\d\d\b|\b\d{1,2}:\d\d(:\d\d)?\b|\b(exit|error|status|return|response|http)[ -]?code\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex NotCodes();
    [GeneratedRegex(@"^\s*\d(?:[ -]?\d){3,7}\s*$")]
    private static partial Regex OnlyNumber();
    [GeneratedRegex(@"(?<!\d)\d(?:[ -]?\d){3,7}(?!\d)")]
    private static partial Regex Number();
    [GeneratedRegex(@"\b(?=[A-Z0-9-]{0,16}\d)(?=[A-Z0-9-]{0,16}[A-Z])[A-Z0-9]{2,8}(?:-[A-Z0-9]{2,8})?\b")]
    private static partial Regex Mixed();
    [GeneratedRegex(@"(?<!\d)(?<!\d\.)\d{3}[ -]?\d{3}(?!\d|\.\d)")]
    private static partial Regex SixDigits();
    [GeneratedRegex(@"\b(code|passcode|otp|pin|2fa|mfa|tan|verification|one[- ]time|código|codice|kod)\b|קוד|אימות|חד[- ]פעמי|验证码|驗證碼|校验码|动态码|код|コード|코드", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex CodeWords();
    [GeneratedRegex(@"\b(sign(ing)?[- ]?in|log(ging)?[- ]?in|verify|confirm|authenticate)\b|התחבר|כניסה|登录|登入", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex SignInWords();

    private static readonly (Regex, string)[] Secrets =
    [
        (Secret(@"-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(-----END [A-Z ]*PRIVATE KEY-----|\z)"), "[removed]"),
        (Secret(@"(?<=://)(?!git@)[^/\s@]+@"), "[removed]@"),  // https://name:token@host
        (Secret(@"([?&][\w.-]{0,40}(?:key|token|secret|password|pwd|auth|sig|signature|code)=)[^\s&#""']+"), "$1[removed]"),  // in a web address
        (Secret(@"((?:password|passwd|pwd|passphrase|token|secret|api[-_ ]?key|access[-_]?key|authorization|סיסמ[הא]|密码|密碼)[\w-]{0,40}[""']?\s{0,8}[:=：]\s{0,8})(?:(?:bearer|basic)\s+)?(?!\[removed\])(""[^""]*""|'[^']*'|\S+)"), "$1[removed]"),
        (Secret(@"\b(bearer|basic)\s+[\w.~+/=-]{16,}"), "$1 [removed]"),
        (Secret(@"\b(gh[pousr]_\w{16,}|github_pat_\w{20,}|glpat-[\w-]{16,}|(?:sk|rk|pk)[-_][\w-]{16,}|xox[a-z]-[\w-]{10,}|tk_\w{16,}|npm_\w{20,}|AKIA[0-9A-Z]{16}|AIza[\w-]{30,}|eyJ[\w-]{10,}\.[\w-]{10,}(?:\.[\w-]*)?)"), "[removed]"),
    ];

    private static Regex Secret(string pattern) => new(pattern, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    [GeneratedRegex(@"\r\n|[\r\u000B\u000C\u0085\u2028\u2029]")]
    private static partial Regex LineBreaks();
    private static string Breaks(string text) => LineBreaks().Replace(text, "\n");

    /// No prompt needs more of a text, and a click must not wait for a megabyte of it.
    private static string Start(string text) => text.Length > 20_000 ? text[..20_000] : text;

    private static string Visible(string text)
    {
        var result = new StringBuilder();
        foreach (var r in text.EnumerateRunes()) if (!IsInvisible(r)) result.Append(r);
        return result.ToString();
    }

    private static string OneLine(string text)
    {
        var result = new StringBuilder();
        foreach (var r in Visible(Breaks(text)).EnumerateRunes()) result.Append(r.Value is < 0x20 or (>= 0x7F and <= 0x9F) ? new Rune(' ') : r);
        return result.ToString().Trim();
    }

    /// Whole characters as a reader sees them, never half of an emoji.
    private static string Cut(string text, int max, out bool cut)
    {
        var info = new StringInfo(text);
        cut = info.LengthInTextElements > max;
        return cut ? info.SubstringByTextElements(0, max) : text;
    }

    /// Shows nothing but a model reads it: text direction, zero width, Unicode tags, fillers (Unicode's default ignorable characters).
    private static bool IsInvisible(Rune r) => Rune.GetUnicodeCategory(r) == UnicodeCategory.Format
        || r.Value is 0x34F or 0x115F or 0x1160 or 0x17B4 or 0x17B5 or (>= 0x180B and <= 0x180F) or (>= 0x2060 and <= 0x206F) or 0x3164
            or (>= 0xFE00 and <= 0xFE0F) or 0xFFA0 or (>= 0xFFF0 and <= 0xFFF8) or (>= 0xE0000 and <= 0xE0FFF);
}
