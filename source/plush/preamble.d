module plush.preamble;

/// The line above the prompt. The globe is U+1F310 (not a flag emoji).
/// Never render this as `L=en`. The link target is the `sos-lang:` scheme
/// with an optional session token and sequence number so stale links can be
/// identified and invalidated.
/// Terminals that cannot draw the globe get `[code]` and no hyperlink;
/// the numbered `lang` menu is the click path there.

struct Preamble
{
    /// Visible cells, no OSC 8.
    string visible;
    /// Visible text, wrapped in OSC 8 when the terminal can draw the globe.
    string rendered;
    int cols;
    bool globe;
    string uri;
}

Preamble makePreamble(string code, bool globe, string sessionToken = null, ulong seq = 0) @safe pure
{
    import std.conv : to;

    Preamble p;
    p.globe = globe;
    if (globe)
    {
        p.visible = "\U0001F310 " ~ code;
        p.cols = 2 + 1 + cast(int) code.length;
        p.uri = sessionToken.length
            ? ("sos-lang:s=" ~ sessionToken ~ "&m=" ~ seq.to!string)
            : "sos-lang:";
        p.rendered = osc8(p.uri, p.visible);
    }
    else
    {
        p.visible = "[" ~ code ~ "]";
        p.cols = cast(int) p.visible.length;
        p.uri = null;
        p.rendered = p.visible;
    }
    return p;
}

/// Renders a previously active prompt preamble as softly dimmed plain text
/// with NO OSC 8 hyperlink so expired prompts blend into scrollback.
string makeExpiredPreamble(string code, bool globe, bool color) @safe pure
{
    string vis = globe ? ("\U0001F310 " ~ code) : ("[" ~ code ~ "]");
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
}
