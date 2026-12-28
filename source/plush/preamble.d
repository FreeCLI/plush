module plush.preamble;

/// The line above the prompt: active input language (`🌐 en-US` with `sos-lang:`
/// hyperlink, or `[en-US]` on ConHost) followed by the current directory
/// (`📁 Z:\path\...` in calm muted text, underlined & linked to `file:///` ONLY
/// while hovered so it opens in the default file explorer GUI on click).

struct Preamble
{
    /// Visible cells, no OSC 8.
    string visible;
    /// Resting rendered line (lang OSC 8 + calm un-underlined directory).
    string rendered;
    /// Rendered line while the directory span is hovered (underlined + `file:///` OSC 8).
    string renderedDirHovered;
    /// 1-based inclusive end column of the lang token.
    int cols;
    /// 1-based column range of the directory span (`dirCol0 == 0` when omitted).
    int dirCol0;
    int dirCol1;
    bool globe;
    string uri;
    string cwd;
    string displayDir;
}

/// Converts a local OS directory path into a `file:///` URI with minimal encoding.
string fileUri(string osPath) @safe pure
{
    import std.array : appender;
    import std.format : format;

    auto sb = appender!string();
    sb.put("file://");
    if (osPath.length >= 2 && osPath[1] == ':')
        sb.put('/');
    else if (osPath.length == 0 || (osPath[0] != '/' && osPath[0] != '\\'))
        sb.put('/');
    foreach (char c; osPath)
    {
        if (c == '\\')
            sb.put('/');
        else if (c == ' ')
            sb.put("%20");
        else if (c == '#')
            sb.put("%23");
        else if (c == '?')
            sb.put("%3F");
        else if (c == '%')
            sb.put("%25");
        else
            sb.put(c);
    }
    return sb.data;
}

/// Shortens a directory path on the left (`…\tail\dir` or `.../tail/dir`) when
/// wider than `maxCols` display columns.
string shortenDirDisplay(string dirPath, int maxCols, bool unicode) @safe pure
{
    import plush.langcmd : displayWidth;

    if (maxCols < 4 || displayWidth(dirPath) <= maxCols)
        return dirPath;
    string ell = unicode ? "\u2026" : "...";
    int ellW = displayWidth(ell);
    int budget = maxCols - ellW;
    if (budget <= 0)
        return ell;

    // Prefer keeping rightmost path segments intact.
    size_t best = dirPath.length;
    foreach_reverse (i; 0 .. dirPath.length)
    {
        char c = dirPath[i];
        if (c == '/' || c == '\\')
        {
            auto tail = dirPath[i .. $];
            if (displayWidth(tail) <= budget)
                best = i;
            else
                break;
        }
    }
    if (best < dirPath.length)
        return ell ~ dirPath[best .. $];

    // Single oversized segment: trim from the left by UTF-8 code point boundaries.
    import std.utf : stride;

    size_t pos = 0;
    while (pos < dirPath.length && displayWidth(dirPath[pos .. $]) > budget)
        pos += stride(dirPath, pos);
    return ell ~ dirPath[pos .. $];
}

Preamble makePreamble(string code, bool globe, string sessionToken = null, ulong seq = 0,
    string cwd = null, int termCols = 80, bool color = true) @safe pure
{
    import std.conv : to;
    import plush.langcmd : displayWidth;

    Preamble p;
    p.globe = globe;
    string langRendered;
    if (globe)
    {
        p.visible = "\U0001F310 " ~ code;
        p.cols = 2 + 1 + cast(int) code.length;
        p.uri = sessionToken.length
            ? ("sos-lang:s=" ~ sessionToken ~ "&m=" ~ seq.to!string)
            : "sos-lang:";
        langRendered = osc8(p.uri, p.visible);
    }
    else
    {
        p.visible = "[" ~ code ~ "]";
        p.cols = cast(int) p.visible.length;
        p.uri = null;
        langRendered = p.visible;
    }

    p.rendered = langRendered;
    p.renderedDirHovered = langRendered;

    if (cwd.length > 0)
    {
        int safeCols = termCols > 10 ? termCols - 1 : 79;
        enum gap = "   ";
        string folder = globe ? "\U0001F4C1 " : "";
        int prefixW = p.cols + cast(int) gap.length + (globe ? 3 : 0);
        int avail = safeCols - prefixW;
        if (avail >= 8)
        {
            p.cwd = cwd;
            p.displayDir = shortenDirDisplay(cwd, avail, globe);
            string dirVis = folder ~ p.displayDir;
            int dirW = displayWidth(dirVis);
            p.dirCol0 = p.cols + cast(int) gap.length + 1;
            p.dirCol1 = p.dirCol0 + dirW - 1;
            p.visible ~= gap ~ dirVis;

            // Resting state: NO underline and NO OSC 8 hyperlink.
            string restDir = color ? ("\x1b[2m" ~ dirVis ~ "\x1b[0m") : dirVis;
            p.rendered = langRendered ~ gap ~ restDir;

            // Hovered state: underlined link styling + file:/// OSC 8 target.
            string hovVis = color ? ("\x1b[4m" ~ dirVis ~ "\x1b[0m") : dirVis;
            string hovDir = globe ? osc8(fileUri(cwd), hovVis) : hovVis;
            p.renderedDirHovered = langRendered ~ gap ~ hovDir;
        }
    }
    return p;
}

/// Number of visual separator rows placed between prior output and the prompt
/// preamble: 1 blank line + 1 non-textual horizontal divider line.
enum int promptSeparatorRows = 2;

/// Renders the full-width non-textual horizontal divider placed between the
/// blank line and the prompt preamble. Uses U+2500 (`─`, rendered as a
/// continuous hairline by Windows Terminal's built-in box-drawing glyphs
/// and natively present in Consolas), clamped to `termWidth - 1` so
/// wrap-at-EOL (`ENABLE_WRAP_AT_EOL_OUTPUT`) never inserts an extra row.
string formatPromptDivider(int termWidth, bool unicode, bool color) @safe pure
{
    import std.array : replicate;

    int w = termWidth > 1 ? termWidth - 1 : 1;
    string rule = replicate(unicode ? "\u2500" : "-", cast(size_t) w);
    if (!color)
        return rule;
    return "\x1b[2m" ~ rule ~ "\x1b[0m";
}

/// Renders a previously active prompt preamble as softly dimmed plain text
/// with NO OSC 8 hyperlink and NO underline so expired prompts blend into scrollback.
string makeExpiredPreamble(string code, bool globe, bool color, string displayDir = null) @safe pure
{
    string vis = globe ? ("\U0001F310 " ~ code) : ("[" ~ code ~ "]");
    if (displayDir.length)
        vis ~= "   " ~ (globe ? "\U0001F4C1 " : "") ~ displayDir;
    if (!color)
        return vis;
    return "\x1b[2m" ~ vis ~ "\x1b[0m";
}

string osc8(string uri, string visible) @safe pure
{
    return "\x1b]8;;" ~ uri ~ "\x1b\\" ~ visible ~ "\x1b]8;;\x1b\\";
}

unittest
{
    import std.string : indexOf;

    auto g = makePreamble("en", true);
    assert(g.cols == 2 + 1 + 2);
    assert(g.visible.length > 2);
    assert(g.rendered.length > g.visible.length);
    assert(g.rendered.indexOf("sos-lang:") > 0);

    auto tok = makePreamble("es-MX", true, "abc123", 4);
    assert(tok.uri == "sos-lang:s=abc123&m=4");
    assert(tok.rendered.indexOf("sos-lang:s=abc123&m=4") > 0);

    auto exp = makeExpiredPreamble("es-MX", true, true);
    assert(exp.indexOf("\x1b]8;;") < 0);
    assert(exp.indexOf("\x1b[2m") == 0);

    auto b = makePreamble("en-US", false);
    assert(b.visible == "[en-US]");
    assert(b.rendered == "[en-US]");
    assert(b.cols == 7);
    assert(b.visible.indexOf("L=") < 0);

    auto div = formatPromptDivider(80, true, true);
    assert(div.indexOf("\x1b[2m") == 0);
    assert(div.length == 4 + 79 * 3 + 4);
    assert(div[$ - 4 .. $] == "\x1b[0m");

    auto divAscii = formatPromptDivider(80, false, false);
    assert(divAscii.length == 79 && divAscii[0] == '-' && divAscii.indexOf("\x1b") < 0);
    assert(formatPromptDivider(1, true, false) == "\u2500");
    assert(formatPromptDivider(0, false, false) == "-");

    // file:/// URI and directory preamble (resting un-underlined, hover underlined + linked).
    assert(fileUri(`Z:\code\my app`) == "file:///Z:/code/my%20app");
    assert(fileUri("/home/user/proj") == "file:///home/user/proj");
    assert(shortenDirDisplay(`Z:\code\github.com\freecli\plush`, 20, true) == "\u2026\\freecli\\plush");

    auto wd = makePreamble("en-US", true, "s1", 2, `Z:\code\freecli\plush`, 80, true);
    assert(wd.dirCol0 == wd.cols + 4);
    assert(wd.dirCol1 > wd.dirCol0);
    assert(wd.rendered.indexOf("\x1b[4m") < 0);
    assert(wd.rendered.indexOf("file:///") < 0);
    assert(wd.rendered.indexOf("\U0001F4C1 ") > 0);
    assert(wd.renderedDirHovered.indexOf("\x1b[4m") > 0);
    assert(wd.renderedDirHovered.indexOf("file:///Z:/code/freecli/plush") > 0);

    auto expDir = makeExpiredPreamble("en-US", true, true, wd.displayDir);
    assert(expDir.indexOf("\x1b]8;;") < 0);
    assert(expDir.indexOf("\x1b[4m") < 0);
    assert(expDir.indexOf(wd.displayDir) > 0);
}
