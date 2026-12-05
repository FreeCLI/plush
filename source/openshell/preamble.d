module openshell.preamble;

/// The line above the prompt. The globe is U+1F310 (not a flag emoji).
/// Never render this as `L=en`.

struct Preamble
{
    /// Visible cells, no OSC 8.
    string visible;
    /// Visible text wrapped in an OSC 8 link. The link is a label; the
    /// click that runs `lang` is SGR mouse reporting, not the URI.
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
    }
    else
    {
        p.visible = "[" ~ code ~ "]";
        p.cols = cast(int) p.visible.length;
    }
    p.rendered = osc8("open-shell:lang", p.visible);
    return p;
}

string osc8(string uri, string visible) @safe pure
{
    return "\x1b]8;;" ~ uri ~ "\x1b\\" ~ visible ~ "\x1b]8;;\x1b\\";
}

unittest
{
    auto g = makePreamble("en", true);
    assert(g.cols == 2 + 1 + 2);
    assert(g.visible.length > 2);
    assert(g.rendered.length > g.visible.length);

    auto b = makePreamble("en-US", false);
    assert(b.visible == "[en-US]");
    assert(b.cols == 7);
    import std.string : indexOf;

    assert(b.visible.indexOf("L=") < 0);
}
