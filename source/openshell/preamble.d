module openshell.preamble;

/// The line above the prompt. The globe is U+1F310 (not a flag emoji).
/// Never render this as `L=en`. The link target is the `oso-lang:` scheme.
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
}

Preamble makePreamble(string code, bool globe) @safe pure
{
    Preamble p;
    p.globe = globe;
    if (globe)
    {
        p.visible = "\U0001F310 " ~ code;
        p.cols = 2 + 1 + cast(int) code.length;
        p.rendered = osc8("oso-lang:", p.visible);
    }
    else
    {
        p.visible = "[" ~ code ~ "]";
        p.cols = cast(int) p.visible.length;
        p.rendered = p.visible;
    }
    return p;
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
    assert(g.rendered.indexOf("oso-lang:") > 0);

    auto b = makePreamble("en-US", false);
    assert(b.visible == "[en-US]");
    assert(b.rendered == "[en-US]");
    assert(b.cols == 7);
    assert(b.visible.indexOf("L=") < 0);
}
