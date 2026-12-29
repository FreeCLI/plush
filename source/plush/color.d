module plush.color;

import std.algorithm.searching : canFind, startsWith;
import std.conv : to;
import std.process : environment;
import std.string : replace, split, strip, toLower;

/// Color depth tiers detected for terminal output.
/// Background colors are strictly restricted to `ansi256` and `truecolor` (>16 colors).
enum PlushColorDepth
{
    none,
    ansi16,
    ansi256,
    truecolor,
}

/// Plush Shell's signature aesthetic surface background (Deep Petrol Slate).
enum string plushSurfaceBg = "#0C1319";

private enum string sgrReset = "\x1b[0m";

/// Detects active color depth for `isTty`.
/// Precedence: NO_COLOR (none) > TERM=dumb (none) > PLUSH_COLOR_MODE/PROHELP_COLOR_MODE
/// > FORCE_COLOR/CLICOLOR_FORCE > COLORTERM > explicit TERM tokens > TrueColor env vars > OS default.
PlushColorDepth detectColorDepth(bool isTty)
{
    if (environment.get("NO_COLOR", "").length > 0)
        return PlushColorDepth.none;
    auto termRaw = environment.get("TERM", "");
    if (termRaw == "dumb")
        return PlushColorDepth.none;

    bool forced = false;
    auto fc = environment.get("FORCE_COLOR", "");
    if (fc.length > 0 && fc != "0")
        forced = true;
    auto cfc = environment.get("CLICOLOR_FORCE", "");
    if (cfc.length > 0 && cfc != "0")
        forced = true;

    if (!isTty && !forced)
        return PlushColorDepth.none;

    return detectEnabledColorDepth();
}

/// Detects color depth assuming color output is enabled (ignores TTY state).
PlushColorDepth detectEnabledColorDepth()
{
    auto mode = environment.get("PLUSH_COLOR_MODE", "").strip().toLower();
    if (!mode.length)
        mode = environment.get("PROHELP_COLOR_MODE", "").strip().toLower();
    if (mode == "16" || mode == "ansi" || mode == "ansi16" || mode == "user16")
        return PlushColorDepth.ansi16;
    if (mode == "256" || mode == "ansi256" || mode == "8bit")
        return PlushColorDepth.ansi256;
    if (mode == "truecolor" || mode == "24bit" || mode == "24" || mode == "rgb" || mode == "themed")
        return PlushColorDepth.truecolor;

    auto ct = environment.get("COLORTERM", "").toLower();
    if (ct.canFind("truecolor") || ct.canFind("24bit"))
        return PlushColorDepth.truecolor;

    auto term = environment.get("TERM", "").toLower();
    if (term.length)
    {
        foreach (tok; ["direct", "truecolor", "kitty", "alacritty", "ghostty", "wezterm"])
        {
            if (term.canFind(tok))
                return PlushColorDepth.truecolor;
        }
        if (term.canFind("256color") || term.canFind("256"))
            return PlushColorDepth.ansi256;
        foreach (tok; ["16color", "vt100", "vt220", "linux", "ansi", "xterm", "screen", "tmux", "rxvt", "cons25"])
        {
            if (term == tok || term.startsWith(tok ~ "-"))
                return PlushColorDepth.ansi16;
        }
    }

    foreach (v; [
        "WT_SESSION", "KITTY_WINDOW_ID", "WEZTERM_EXECUTABLE",
        "GHOSTTY_RESOURCES_DIR", "ALACRITTY_SOCKET", "KONSOLE_VERSION", "VTE_VERSION"
    ])
    {
        if (environment.get(v, "").length > 0)
            return PlushColorDepth.truecolor;
    }

    auto tp = environment.get("TERM_PROGRAM", "");
    foreach (known; ["vscode", "WezTerm", "iTerm.app", "ghostty", "Alacritty", "Hyper", "rio", "Tabby", "WarpTerminal", "mintty"])
    {
        if (tp == known)
            return PlushColorDepth.truecolor;
    }

    version (Windows)
        return PlushColorDepth.truecolor;
    else
        return PlushColorDepth.ansi16;
}

/// Returns true when a light terminal background theme is signaled via env vars.
bool detectLightTheme()
{
    auto explicit = environment.get("PLUSH_THEME", "").strip().toLower();
    if (!explicit.length)
        explicit = environment.get("PROHELP_THEME", "").strip().toLower();
    if (explicit == "light")
        return true;
    if (explicit == "dark")
        return false;

    auto fgbg = environment.get("COLORFGBG", "").strip();
    if (fgbg.length)
    {
        auto parts = fgbg.split(";");
        foreach_reverse (part; parts)
        {
            auto s = part.strip();
            if (!s.length)
                continue;
            try
            {
                int bg = s.to!int;
                if (bg == 7 || (bg >= 9 && bg <= 15))
                    return true;
                if ((bg >= 0 && bg <= 6) || bg == 8)
                    return false;
            }
            catch (Exception)
            {
            }
            break;
        }
    }
    return false;
}

/// Parse a `#RRGGBB` hex string into RGB bytes.
bool parseHexRgb(string hex, out ubyte r, out ubyte g, out ubyte b) @safe pure
{
    if (hex.length != 7 || hex[0] != '#')
        return false;
    try
    {
        int ri = to!int(hex[1 .. 3], 16);
        int gi = to!int(hex[3 .. 5], 16);
        int bi = to!int(hex[5 .. 7], 16);
        if (ri < 0 || ri > 255 || gi < 0 || gi > 255 || bi < 0 || bi > 255)
            return false;
        r = cast(ubyte) ri;
        g = cast(ubyte) gi;
        b = cast(ubyte) bi;
        return true;
    }
    catch (Exception)
    {
        return false;
    }
}

/// True when `hex` matches one of the 16 classic ANSI base colors (never used for surfaces).
bool isBase16HexColor(string hex) @safe pure nothrow
{
    if (hex.length != 7 || hex[0] != '#')
        return false;
    char[7] up;
    up[0] = '#';
    foreach (i; 1 .. 7)
    {
        char c = hex[i];
        up[i] = (c >= 'a' && c <= 'f') ? cast(char)(c - 'a' + 'A') : c;
    }
    static immutable string[16] base16 = [
        "#000000", "#800000", "#008000", "#808000",
        "#000080", "#800080", "#008080", "#C0C0C0",
        "#808080", "#FF0000", "#00FF00", "#FFFF00",
        "#0000FF", "#FF00FF", "#00FFFF", "#FFFFFF"
    ];
    foreach (c; base16)
    {
        if (up[] == c)
            return true;
    }
    return false;
}

private ubyte clampByte(int v, int lo, int hi) @safe pure nothrow
{
    if (v < lo) return cast(ubyte) lo;
    if (v > hi) return cast(ubyte) hi;
    return cast(ubyte) v;
}

/// Adapts dark surface hexes to high-lightness pastel tints on light themes (and vice versa).
void adaptRgbForTheme(ref ubyte r, ref ubyte g, ref ubyte b, bool lightTheme) @safe pure nothrow
{
    int luma = (299 * r + 587 * g + 114 * b) / 1000;
    if (lightTheme && luma < 128)
    {
        int avg = (cast(int) r + cast(int) g + cast(int) b) / 3;
        int dr = cast(int) r - avg;
        int dg = cast(int) g - avg;
        int db = cast(int) b - avg;
        r = clampByte(246 + dr, 232, 253);
        g = clampByte(246 + dg, 232, 253);
        b = clampByte(246 + db, 232, 253);
    }
    else if (!lightTheme && luma >= 128)
    {
        int avg = (cast(int) r + cast(int) g + cast(int) b) / 3;
        int dr = cast(int) r - avg;
        int dg = cast(int) g - avg;
        int db = cast(int) b - avg;
        r = clampByte(16 + dr, 8, 28);
        g = clampByte(16 + dg, 8, 28);
        b = clampByte(16 + db, 8, 28);
    }
}

/// Quantizes RGB strictly to xterm extended 256-color indices (16..255).
/// Never returns base ANSI 16 indices (0..15).
ubyte rgbToAnsi256Extended(ubyte r, ubyte g, ubyte b) @safe pure nothrow
{
    static immutable int[6] cubeLevels = [0, 95, 135, 175, 215, 255];

    int nearestCubeIdx(int v)
    {
        int best = 0;
        int bestDist = int.max;
        foreach (i, lvl; cubeLevels)
        {
            int d = v - lvl;
            int dist = d * d;
            if (dist < bestDist)
            {
                bestDist = dist;
                best = cast(int) i;
            }
        }
        return best;
    }

    int ri = nearestCubeIdx(r);
    int gi = nearestCubeIdx(g);
    int bi = nearestCubeIdx(b);
    int cr = cubeLevels[ri];
    int cg = cubeLevels[gi];
    int cb = cubeLevels[bi];
    int cubeDist = (r - cr) * (r - cr) + (g - cg) * (g - cg) + (b - cb) * (b - cb);
    ubyte cubeIdx = cast(ubyte)(16 + 36 * ri + 6 * gi + bi);

    int avg = (cast(int) r + cast(int) g + cast(int) b) / 3;
    int grayStep = (avg - 8 + 5) / 10;
    if (grayStep < 0) grayStep = 0;
    if (grayStep > 23) grayStep = 23;
    int gv = 8 + grayStep * 10;
    int grayDist = (r - gv) * (r - gv) + (g - gv) * (g - gv) + (b - gv) * (b - gv);
    ubyte grayIdx = cast(ubyte)(232 + grayStep);

    ubyte chosen = (grayDist <= cubeDist) ? grayIdx : cubeIdx;
    // Avoid pure-black cube index 16 when input is visibly tinted/non-black.
    if (chosen == 16 && (cast(int) r + cast(int) g + cast(int) b) > 12)
        chosen = (cast(int) r + cast(int) g + cast(int) b) >= 42 ? 233 : 232;
    return chosen < 16 ? 16 : chosen;
}

/// Returns the SGR background escape for `#RRGGBB` when `depth` is >16 colors.
/// Returns `""` for `none`, `ansi16`, invalid hex, or base-16 ANSI colors.
string bgSgrForHex(string hex, PlushColorDepth depth, bool lightTheme = false) @safe pure
{
    if (depth != PlushColorDepth.ansi256 && depth != PlushColorDepth.truecolor)
        return "";
    if (!hex.length || isBase16HexColor(hex))
        return "";
    ubyte r, g, b;
    if (!parseHexRgb(hex, r, g, b))
        return "";
    adaptRgbForTheme(r, g, b, lightTheme);
    if (depth == PlushColorDepth.ansi256)
        return "\x1b[48;5;" ~ rgbToAnsi256Extended(r, g, b).to!string ~ "m";
    return "\x1b[48;2;" ~ r.to!string ~ ";" ~ g.to!string ~ ";" ~ b.to!string ~ "m";
}

/// Returns an SGR foreground escape adapted for `depth`.
string fgSgrForRgb(ubyte r, ubyte g, ubyte b, PlushColorDepth depth,
    string ansi16Fallback = "", bool bold = false, bool underline = false) @safe pure
{
    if (depth == PlushColorDepth.none)
        return "";
    if (depth == PlushColorDepth.ansi16)
        return ansi16Fallback;
    string prefix = "\x1b[";
    if (bold) prefix ~= "1;";
    if (underline) prefix ~= "4;";
    if (depth == PlushColorDepth.ansi256)
        return prefix ~ "38;5;" ~ rgbToAnsi256Extended(r, g, b).to!string ~ "m";
    return prefix ~ "38;2;" ~ r.to!string ~ ";" ~ g.to!string ~ ";" ~ b.to!string ~ "m";
}

/// Paints one stdout line with `bgSgr`, re-stamping `bgSgr` after any nested resets,
/// and finishes cleanly with BCE line-fill handback (`\x1b[24m\x1b[K\x1b[0m`).
string paintStdoutLine(string rawLine, string bgSgr) @safe pure
{
    if (!bgSgr.length)
        return rawLine;
    string body_ = rawLine.replace(sgrReset, sgrReset ~ bgSgr).replace("\x1b[m", "\x1b[m" ~ bgSgr);
    return bgSgr ~ body_ ~ "\x1b[24m\x1b[K" ~ sgrReset;
}

unittest
{
    import std.string : indexOf;

    // 256-color quantization strictly avoids indices 0..15.
    foreach (sample; [
        [0, 0, 0], [12, 19, 25], [14, 17, 23], [11, 21, 18],
        [25, 15, 16], [120, 140, 180], [245, 248, 252], [255, 255, 255]
    ])
    {
        ubyte idx = rgbToAnsi256Extended(cast(ubyte) sample[0], cast(ubyte) sample[1], cast(ubyte) sample[2]);
        assert(idx >= 16, "extended 256-color index must be >= 16");
    }
    assert(rgbToAnsi256Extended(12, 19, 25) >= 232);

    // Base-16 hex rejection.
    assert(isBase16HexColor("#000000"));
    assert(isBase16HexColor("#ff0000"));
    assert(isBase16HexColor("#000080"));
    assert(!isBase16HexColor(plushSurfaceBg));
    assert(bgSgrForHex("#000000", PlushColorDepth.truecolor) == "");
    assert(bgSgrForHex("#FF0000", PlushColorDepth.ansi256) == "");

    // Strict >16-color gate.
    assert(bgSgrForHex(plushSurfaceBg, PlushColorDepth.none) == "");
    assert(bgSgrForHex(plushSurfaceBg, PlushColorDepth.ansi16) == "");

    auto bg256 = bgSgrForHex(plushSurfaceBg, PlushColorDepth.ansi256, false);
    assert(bg256.startsWith("\x1b[48;5;") && bg256[$ - 1] == 'm', bg256);
    int idx256 = bg256["\x1b[48;5;".length .. $ - 1].to!int;
    assert(idx256 >= 16 && idx256 <= 255);

    auto bgTc = bgSgrForHex(plushSurfaceBg, PlushColorDepth.truecolor, false);
    assert(bgTc == "\x1b[48;2;12;19;25m", bgTc);

    // Light theme auto-adaptation.
    ubyte r = 12, g = 19, b = 25;
    adaptRgbForTheme(r, g, b, true);
    assert(r >= 232 && g >= 232 && b >= 232);

    // Nested reset re-stamping and clean BCE line handback.
    auto painted = paintStdoutLine("a\x1b[1mB\x1b[0mc", bgTc);
    assert(painted == bgTc ~ "a\x1b[1mB\x1b[0m" ~ bgTc ~ "c\x1b[24m\x1b[K\x1b[0m", painted);
    assert(paintStdoutLine("plain", "") == "plain");

    // Env depth detection.
    auto savedMode = environment.get("PLUSH_COLOR_MODE", "");
    auto savedPhMode = environment.get("PROHELP_COLOR_MODE", "");
    auto savedTerm = environment.get("TERM", "");
    auto savedCt = environment.get("COLORTERM", "");
    auto savedWt = environment.get("WT_SESSION", "");
    auto savedNc = environment.get("NO_COLOR", "");
    scope (exit)
    {
        if (savedMode.length) environment["PLUSH_COLOR_MODE"] = savedMode; else environment.remove("PLUSH_COLOR_MODE");
        if (savedPhMode.length) environment["PROHELP_COLOR_MODE"] = savedPhMode; else environment.remove("PROHELP_COLOR_MODE");
        if (savedTerm.length) environment["TERM"] = savedTerm; else environment.remove("TERM");
        if (savedCt.length) environment["COLORTERM"] = savedCt; else environment.remove("COLORTERM");
        if (savedWt.length) environment["WT_SESSION"] = savedWt; else environment.remove("WT_SESSION");
        if (savedNc.length) environment["NO_COLOR"] = savedNc; else environment.remove("NO_COLOR");
    }

    environment.remove("NO_COLOR");
    environment.remove("PLUSH_COLOR_MODE");
    environment.remove("PROHELP_COLOR_MODE");
    environment.remove("COLORTERM");
    environment.remove("WT_SESSION");
    environment["TERM"] = "xterm-256color";
    assert(detectColorDepth(true) == PlushColorDepth.ansi256);
    assert(detectColorDepth(false) == PlushColorDepth.none);

    environment["TERM"] = "vt100";
    assert(detectColorDepth(true) == PlushColorDepth.ansi16);

    environment["TERM"] = "xterm-256color";
    environment["PLUSH_COLOR_MODE"] = "16";
    assert(detectColorDepth(true) == PlushColorDepth.ansi16);
    environment["PLUSH_COLOR_MODE"] = "truecolor";
    assert(detectColorDepth(true) == PlushColorDepth.truecolor);

    environment["NO_COLOR"] = "1";
    assert(detectColorDepth(true) == PlushColorDepth.none);
}
