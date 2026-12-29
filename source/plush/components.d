module plush.components;

import std.algorithm.comparison : max, min;
import std.algorithm.sorting : sort;
import std.array : appender, join, replicate;
import std.conv : to;
import std.json;
import std.string : indexOf, splitLines, strip, toLower;
import plush.color;
import plush.langcmd : displayWidth;

/// FreeCLI Component Output Protocol version (`v: 1`).
enum int componentProtocolVersion = 1;

enum ComponentKind
{
    section,
    table,
    notice,
    text,
}

struct TableColumn
{
    string key;
    string label;
    /// `"left"` or `"right"`.
    string align_ = "left";
    /// `1` = always kept when narrow; `2..4` = progressively folded as width shrinks.
    int priority = 1;
}

struct ComponentLink
{
    string label;
    string url;
}

struct ComponentBlock
{
    ComponentKind kind = ComponentKind.text;
    /// Vertical block zoom factor relative to baseline (`1.0`). Clamped to `[0.75, 2.0]`.
    double scale = 1.0;
    /// Optional `#RRGGBB` background surface for this block (only emitted in >16-color modes).
    string bg;
    string title;
    string subtitle;
    /// `"info"`, `"ok"`, `"warn"`, `"err"`, or `"neutral"`.
    string tone = "neutral";
    string body;
    TableColumn[] columns;
    string[][] rows;
    /// Optional per-cell style tokens aligned with `rows`: `"dir"`, `"exec"`, `"link"`,
    /// `"file"`, `"cmd"`, `"flag"`, `"muted"`, `"num"`, `"ok"`, `"warn"`, `"err"`.
    string[][] cellStyles;
    ComponentLink[] links;
}

struct ComponentOutput
{
    string command;
    /// Optional `#RRGGBB` surface background applying across all blocks in this output.
    string backgroundColor;
    ComponentBlock[] blocks;
    string plainFallback;
}

struct RenderedComponent
{
    string[] raw;
    string[] visible;
}

double clampScale(double s) @safe pure nothrow
{
    import std.math : isNaN;

    if (isNaN(s) || s <= 0.0)
        return 1.0;
    if (s < 0.75)
        return 0.75;
    if (s > 2.0)
        return 2.0;
    return s;
}

double peakScale(const ComponentBlock[] blocks) @safe pure nothrow
{
    double peak = 1.0;
    bool any = false;
    foreach (b; blocks)
    {
        double sc = clampScale(b.scale);
        if (!any || sc > peak)
        {
            peak = sc;
            any = true;
        }
    }
    return peak;
}

// ---- Plush Calm palette (TrueColor / extended 256 / ANSI-16 safe) ----

private enum sgrReset = "\x1b[0m";

private struct ComponentPalette
{
    PlushColorDepth depth;
    string l1;
    string l2;
    string l2Bold;
    string l3;
    string l4;
    string l5;
    string sage;
    string teal;
    string slateTeal;
    string link;
    string ok;
    string warn;
    string err;

    bool enabled() const @safe pure nothrow
    {
        return depth != PlushColorDepth.none;
    }
}

private ComponentPalette makeComponentPalette(PlushColorDepth depth, bool lightTheme) @safe pure
{
    ComponentPalette p;
    p.depth = depth;
    if (depth == PlushColorDepth.none)
        return p;
    if (lightTheme)
    {
        p.l1 = fgSgrForRgb(17, 22, 29, depth, "\x1b[1m", true);
        p.l2 = fgSgrForRgb(45, 53, 63, depth, "");
        p.l2Bold = fgSgrForRgb(36, 43, 52, depth, "\x1b[1m", true);
        p.l3 = fgSgrForRgb(70, 80, 93, depth, "");
        p.l4 = fgSgrForRgb(95, 107, 122, depth, "\x1b[2m");
        p.l5 = fgSgrForRgb(115, 127, 142, depth, "\x1b[2m");
        p.sage = fgSgrForRgb(45, 117, 82, depth, "\x1b[1;32m", true);
        p.teal = fgSgrForRgb(38, 108, 115, depth, "\x1b[36m");
        p.slateTeal = fgSgrForRgb(46, 98, 126, depth, "\x1b[36m");
        p.link = fgSgrForRgb(46, 98, 126, depth, "\x1b[4;36m", false, true);
        p.ok = fgSgrForRgb(52, 118, 72, depth, "\x1b[32m");
        p.warn = fgSgrForRgb(154, 120, 40, depth, "\x1b[33m");
        p.err = fgSgrForRgb(158, 66, 64, depth, "\x1b[31m");
        return p;
    }
    p.l1 = fgSgrForRgb(242, 245, 248, depth, "\x1b[1m", true);
    p.l2 = fgSgrForRgb(207, 214, 222, depth, "");
    p.l2Bold = fgSgrForRgb(214, 221, 229, depth, "\x1b[1m", true);
    p.l3 = fgSgrForRgb(174, 184, 197, depth, "");
    p.l4 = fgSgrForRgb(140, 151, 167, depth, "\x1b[2m");
    p.l5 = fgSgrForRgb(109, 121, 138, depth, "\x1b[2m");
    p.sage = fgSgrForRgb(130, 191, 158, depth, "\x1b[1;32m", true);
    p.teal = fgSgrForRgb(112, 174, 178, depth, "\x1b[36m");
    p.slateTeal = fgSgrForRgb(118, 166, 189, depth, "\x1b[36m");
    p.link = fgSgrForRgb(118, 166, 189, depth, "\x1b[4;36m", false, true);
    p.ok = fgSgrForRgb(126, 184, 142, depth, "\x1b[32m");
    p.warn = fgSgrForRgb(186, 168, 122, depth, "\x1b[33m");
    p.err = fgSgrForRgb(196, 126, 124, depth, "\x1b[31m");
    return p;
}

private string wrapSgr(string sgr, string text, bool color) @safe pure
{
    if (!color || !sgr.length || !text.length)
        return text;
    return sgr ~ text ~ sgrReset;
}

private string styleSgrForToken(string style, const ComponentPalette p) @safe pure nothrow
{
    switch (style)
    {
    case "dir":
        return p.slateTeal;
    case "exec":
    case "cmd":
        return p.sage;
    case "link":
        return p.link;
    case "flag":
        return p.teal;
    case "muted":
        return p.l5;
    case "num":
        return p.l3;
    case "ok":
        return p.ok;
    case "warn":
        return p.warn;
    case "err":
        return p.err;
    case "file":
    default:
        return p.l2;
    }
}

private string padRightCols(string s, int targetCols) @safe pure
{
    int w = displayWidth(s);
    if (w >= targetCols)
        return s;
    return s ~ replicate(" ", cast(size_t)(targetCols - w));
}

private string padLeftCols(string s, int targetCols) @safe pure
{
    int w = displayWidth(s);
    if (w >= targetCols)
        return s;
    return replicate(" ", cast(size_t)(targetCols - w)) ~ s;
}

string truncateToWidth(string s, int maxCols, bool unicode) @safe pure
{
    import std.utf : stride;

    if (maxCols <= 0)
        return "";
    if (displayWidth(s) <= maxCols)
        return s;
    string ell = unicode ? "\u2026" : "...";
    int ellW = displayWidth(ell);
    if (maxCols <= ellW)
        return ell[0 .. min(ell.length, cast(size_t) maxCols)];
    int budget = maxCols - ellW;
    int used = 0;
    size_t pos = 0;
    while (pos < s.length)
    {
        size_t step = stride(s, pos);
        int cw = displayWidth(s[pos .. pos + step]);
        if (used + cw > budget)
            break;
        used += cw;
        pos += step;
    }
    return s[0 .. pos] ~ ell;
}

string[] wrapTextToWidth(string text, int maxCols, bool unicode = true) @safe pure
{
    if (maxCols < 8)
        maxCols = 8;
    string[] outLines;
    foreach (rawLine; text.splitLines())
    {
        string ln = rawLine.strip();
        if (!ln.length)
        {
            outLines ~= "";
            continue;
        }
        if (displayWidth(ln) <= maxCols)
        {
            outLines ~= ln;
            continue;
        }
        string cur;
        int curW = 0;
        size_t i = 0;
        while (i < ln.length)
        {
            while (i < ln.length && ln[i] == ' ')
                i++;
            if (i >= ln.length)
                break;
            size_t start = i;
            while (i < ln.length && ln[i] != ' ')
                i++;
            string word = ln[start .. i];
            int ww = displayWidth(word);
            if (ww > maxCols)
            {
                if (cur.length)
                {
                    outLines ~= cur;
                    cur = "";
                    curW = 0;
                }
                outLines ~= truncateToWidth(word, maxCols, unicode);
                continue;
            }
            if (cur.length == 0)
            {
                cur = word;
                curW = ww;
            }
            else if (curW + 1 + ww <= maxCols)
            {
                cur ~= " " ~ word;
                curW += 1 + ww;
            }
            else
            {
                outLines ~= cur;
                cur = word;
                curW = ww;
            }
        }
        if (cur.length)
            outLines ~= cur;
    }
    return outLines.length ? outLines : [""];
}

private string formatScaleTag(double scale) @safe pure
{
    import std.format : format;

    double sc = clampScale(scale);
    if (sc >= 0.99 && sc <= 1.01)
        return "";
    return format("%.2gx", sc);
}

private void pushLine(ref RenderedComponent rc, string rawLine, string visibleLine, string bgSgr = "") @safe pure
{
    rc.raw ~= bgSgr.length ? paintStdoutLine(rawLine, bgSgr) : rawLine;
    rc.visible ~= visibleLine;
}

private int minWidthForColumn(const TableColumn col, int maxW) @safe pure
{
    int lblW = displayWidth(col.label);
    if (col.priority <= 1 || col.key.toLower() == "name")
        return min(max(lblW, 14), max(10, maxW / 3));
    if (col.priority == 2)
        return min(max(lblW, 10), max(8, maxW / 4));
    if (col.priority == 3)
        return min(max(lblW, 12), max(10, maxW / 4));
    return min(max(lblW, 18), max(14, maxW / 3));
}

private void renderTable(ref RenderedComponent rc, const ComponentBlock blk, int maxW, bool unicode,
    const ComponentPalette pal, string bgSgr) @safe pure
{
    if (blk.columns.length == 0)
        return;
    bool color = pal.enabled;

    enum int gap = 2;
    size_t[] selected;
    foreach (i; 0 .. blk.columns.length)
        selected ~= i;

    int minSum(const size_t[] idxs)
    {
        if (idxs.length == 0)
            return 0;
        int total = gap * cast(int)(idxs.length - 1);
        foreach (idx; idxs)
            total += minWidthForColumn(blk.columns[idx], maxW);
        return total;
    }

    // Drop highest priority (> 1) columns from right to left until remaining columns fit comfortably.
    while (selected.length > 1 && minSum(selected) > maxW)
    {
        int worstPrio = -1;
        ptrdiff_t dropPos = -1;
        foreach_reverse (pos, colIdx; selected)
        {
            int p = blk.columns[colIdx].priority;
            if (p > 1 && p > worstPrio)
            {
                worstPrio = p;
                dropPos = cast(ptrdiff_t) pos;
            }
        }
        if (dropPos < 0)
            break;
        size_t[] next;
        foreach (pos, colIdx; selected)
            if (cast(ptrdiff_t) pos != dropPos)
                next ~= colIdx;
        selected = next;
    }

    size_t hiddenCount = blk.columns.length - selected.length;
    int totalGap = selected.length > 1 ? gap * cast(int)(selected.length - 1) : 0;
    int usable = max(1, maxW - totalGap);

    // Compute natural widths and minimum widths for selected columns.
    auto natW = new int[selected.length];
    auto minW = new int[selected.length];
    auto colW = new int[selected.length];
    int natSum = 0;
    foreach (si, colIdx; selected)
    {
        int w = displayWidth(blk.columns[colIdx].label);
        foreach (row; blk.rows)
        {
            if (colIdx < row.length)
                w = max(w, displayWidth(row[colIdx]));
        }
        natW[si] = max(1, w);
        minW[si] = min(natW[si], max(3, minWidthForColumn(blk.columns[colIdx], maxW)));
        colW[si] = natW[si];
        natSum += natW[si];
    }

    // Shrink columns cleanly when natural widths exceed usable budget.
    if (natSum > usable)
    {
        int toTrim = natSum - usable;
        // First pass: trim columns above their minimum width proportionally.
        while (toTrim > 0)
        {
            bool trimmedAny = false;
            int widestIdx = -1;
            int widestSlack = 0;
            foreach (si; 0 .. selected.length)
            {
                int slack = colW[si] - minW[si];
                if (slack > widestSlack)
                {
                    widestSlack = slack;
                    widestIdx = cast(int) si;
                }
            }
            if (widestIdx < 0)
                break;
            colW[widestIdx] -= 1;
            toTrim--;
            trimmedAny = true;
            if (!trimmedAny)
                break;
        }
        // Final fallback pass: trim widest column down to 1 so line width <= maxW always holds.
        while (toTrim > 0)
        {
            int widestIdx = -1;
            int widest = 1;
            foreach (si; 0 .. selected.length)
            {
                if (colW[si] > widest)
                {
                    widest = colW[si];
                    widestIdx = cast(int) si;
                }
            }
            if (widestIdx < 0)
                break;
            colW[widestIdx] -= 1;
            toTrim--;
        }
    }

    // Header row.
    string hVis;
    string hRaw;
    int tableW = totalGap;
    foreach (si, colIdx; selected)
    {
        auto col = blk.columns[colIdx];
        tableW += colW[si];
        string txt = truncateToWidth(col.label, colW[si], unicode);
        string padded = col.align_ == "right" ? padLeftCols(txt, colW[si]) : padRightCols(txt, colW[si]);
        if (si > 0)
        {
            hVis ~= replicate(" ", gap);
            hRaw ~= replicate(" ", gap);
        }
        hVis ~= padded;
        hRaw ~= wrapSgr(pal.l4, padded, color);
    }
    pushLine(rc, hRaw, hVis, bgSgr);

    // Subtle single horizontal header hairline.
    string ruleChar = unicode ? "\u2500" : "-";
    string rule = replicate(ruleChar, cast(size_t) min(tableW, maxW));
    pushLine(rc, wrapSgr(pal.l5, rule, color), rule, bgSgr);

    // Data rows.
    foreach (ri, row; blk.rows)
    {
        string rVis;
        string rRaw;
        foreach (si, colIdx; selected)
        {
            auto col = blk.columns[colIdx];
            string cell = colIdx < row.length ? row[colIdx] : "";
            string style = (ri < blk.cellStyles.length && colIdx < blk.cellStyles[ri].length)
                ? blk.cellStyles[ri][colIdx]
                : "";
            string txt = truncateToWidth(cell, colW[si], unicode);
            string padded = col.align_ == "right" ? padLeftCols(txt, colW[si]) : padRightCols(txt, colW[si]);
            if (si > 0)
            {
                rVis ~= replicate(" ", gap);
                rRaw ~= replicate(" ", gap);
            }
            rVis ~= padded;
            string sgr = style.length ? styleSgrForToken(style, pal) : (col.align_ == "right" ? pal.l3 : pal.l2);
            rRaw ~= wrapSgr(sgr, padded, color);
        }
        pushLine(rc, rRaw, rVis, bgSgr);
    }

    if (hiddenCount > 0)
    {
        string mark = unicode ? "\u24D8" : "info:";
        string noun = hiddenCount == 1 ? "column" : "columns";
        string msg = mark ~ " " ~ hiddenCount.to!string ~ " " ~ noun
            ~ " hidden at " ~ (maxW + 1).to!string ~ " cols \u2014 widen window or run ui reflow";
        if (!unicode)
            msg = mark ~ " " ~ hiddenCount.to!string ~ " " ~ noun
                ~ " hidden at " ~ (maxW + 1).to!string ~ " cols - widen window or run ui reflow";
        string vis = truncateToWidth(msg, maxW, unicode);
        string raw = wrapSgr(pal.l5, vis, color);
        pushLine(rc, raw, vis, bgSgr);
    }
}

/// Renders structured `ComponentBlock[]` for a classic VT/ANSI terminal at `width` columns.
/// Strict invariant: every visible line has `displayWidth(line) <= max(19, width - 1)`.
RenderedComponent renderComponents(const ComponentBlock[] blocks, int width, bool unicode, bool color) @safe pure
{
    return renderComponents(blocks, width, unicode,
        color ? PlushColorDepth.truecolor : PlushColorDepth.none, "", false);
}

/// Depth- and surface-aware renderer supporting >16-color backgrounds (`ansi256` indices `16..255`
/// and TrueColor `48;2;...`). In `ansi16` and `none`, zero background SGR escapes are emitted.
RenderedComponent renderComponents(const ComponentBlock[] blocks, int width, bool unicode,
    PlushColorDepth depth, string surfaceBgHex = "", bool lightTheme = false) @safe pure
{
    RenderedComponent rc;
    int maxW = width > 20 ? width - 1 : 19;
    auto pal = makeComponentPalette(depth, lightTheme);
    bool color = pal.enabled;
    string defaultBgSgr = bgSgrForHex(surfaceBgHex, depth, lightTheme);

    foreach (bi, blk; blocks)
    {
        string blkBgSgr = blk.bg.length ? bgSgrForHex(blk.bg, depth, lightTheme) : defaultBgSgr;
        if (bi > 0)
            pushLine(rc, "", "", defaultBgSgr);

        final switch (blk.kind)
        {
        case ComponentKind.section:
            double sc = clampScale(blk.scale);
            string tag = formatScaleTag(sc);
            string marker = sc >= 1.20 ? (unicode ? "\u058D  " : "::  ") : "";
            string titleSgr = sc >= 1.20 ? pal.l1 : (sc >= 0.95 ? pal.l2Bold : pal.l4);
            string subSgr = sc >= 0.95 ? pal.l4 : pal.l5;
            if (blk.title.length)
            {
                string visHead = marker ~ blk.title ~ (tag.length ? ("  [" ~ tag ~ "]") : "");
                visHead = truncateToWidth(visHead, maxW, unicode);
                string rawHead;
                if (color)
                {
                    if (marker.length && visHead.length >= marker.length && visHead[0 .. marker.length] == marker)
                    {
                        string afterM = visHead[marker.length .. $];
                        string suffix = tag.length ? ("  [" ~ tag ~ "]") : "";
                        if (suffix.length && afterM.length > suffix.length && afterM[$ - suffix.length .. $] == suffix)
                        {
                            rawHead = wrapSgr(pal.teal, marker, true)
                                ~ wrapSgr(titleSgr, afterM[0 .. $ - suffix.length], true)
                                ~ wrapSgr(pal.l5, suffix, true);
                        }
                        else
                        {
                            rawHead = wrapSgr(pal.teal, marker, true) ~ wrapSgr(titleSgr, afterM, true);
                        }
                    }
                    else
                    {
                        string suffix = tag.length ? ("  [" ~ tag ~ "]") : "";
                        if (suffix.length && visHead.length > suffix.length && visHead[$ - suffix.length .. $] == suffix)
                        {
                            rawHead = wrapSgr(titleSgr, visHead[0 .. $ - suffix.length], true)
                                ~ wrapSgr(pal.l5, suffix, true);
                        }
                        else
                        {
                            rawHead = wrapSgr(titleSgr, visHead, true);
                        }
                    }
                }
                else
                {
                    rawHead = visHead;
                }
                pushLine(rc, rawHead, visHead, blkBgSgr);
            }
            if (blk.subtitle.length)
            {
                foreach (ln; wrapTextToWidth(blk.subtitle, maxW, unicode))
                    pushLine(rc, wrapSgr(subSgr, ln, color), ln, blkBgSgr);
            }
            break;

        case ComponentKind.table:
            renderTable(rc, blk, maxW, unicode, pal, blkBgSgr);
            break;

        case ComponentKind.notice:
            string mark;
            string markSgr;
            switch (blk.tone)
            {
            case "ok":
                mark = unicode ? "\u2713" : "ok:";
                markSgr = pal.ok;
                break;
            case "warn":
                mark = "!";
                markSgr = pal.warn;
                break;
            case "err":
                mark = unicode ? "\u2717" : "err:";
                markSgr = pal.err;
                break;
            default:
                mark = unicode ? "\u24D8" : "info:";
                markSgr = pal.l4;
                break;
            }
            string prefix = mark ~ " ";
            auto wrapped = wrapTextToWidth(prefix ~ blk.body, maxW, unicode);
            foreach (li, ln; wrapped)
            {
                if (li == 0 && ln.length >= mark.length && ln[0 .. mark.length] == mark)
                {
                    string rest = ln[mark.length .. $];
                    string raw = wrapSgr(markSgr, mark, color) ~ wrapSgr(pal.l3, rest, color);
                    pushLine(rc, raw, ln, blkBgSgr);
                }
                else
                {
                    pushLine(rc, wrapSgr(pal.l3, ln, color), ln, blkBgSgr);
                }
            }
            foreach (lnk; blk.links)
            {
                string vis = (lnk.label.length ? (lnk.label ~ ": ") : "") ~ lnk.url;
                vis = truncateToWidth(vis, maxW, unicode);
                string raw;
                if (color && lnk.url.length)
                {
                    auto urlPos = vis.indexOf(lnk.url);
                    if (urlPos >= 0)
                        raw = wrapSgr(pal.l5, vis[0 .. urlPos], true) ~ wrapSgr(pal.link, lnk.url, true);
                    else
                        raw = wrapSgr(pal.link, vis, true);
                }
                else
                {
                    raw = vis;
                }
                pushLine(rc, raw, vis, blkBgSgr);
            }
            break;

        case ComponentKind.text:
            double sc = clampScale(blk.scale);
            string sgr = sc >= 1.20 ? pal.l1 : (sc >= 0.95 ? pal.l2 : pal.l4);
            foreach (ln; wrapTextToWidth(blk.body, maxW, unicode))
                pushLine(rc, wrapSgr(sgr, ln, color), ln, blkBgSgr);
            break;
        }
    }

    return rc;
}

/// Renders an honest, ANSI-free plain/TSV representation suitable for pipes and `ui raw`.
string renderPlainFallback(const ComponentBlock[] blocks) @safe pure
{
    auto sb = appender!string();
    foreach (bi, blk; blocks)
    {
        if (bi > 0)
            sb.put("\n");
        final switch (blk.kind)
        {
        case ComponentKind.section:
            if (blk.title.length)
            {
                sb.put(blk.title);
                sb.put("\n");
            }
            if (blk.subtitle.length)
            {
                sb.put(blk.subtitle);
                sb.put("\n");
            }
            break;
        case ComponentKind.table:
            foreach (ci, col; blk.columns)
            {
                if (ci > 0)
                    sb.put("\t");
                sb.put(col.label);
            }
            sb.put("\n");
            foreach (row; blk.rows)
            {
                foreach (ci, cell; row)
                {
                    if (ci > 0)
                        sb.put("\t");
                    sb.put(cell);
                }
                sb.put("\n");
            }
            break;
        case ComponentKind.notice:
            sb.put(blk.tone.length ? (blk.tone ~ ": ") : "info: ");
            sb.put(blk.body);
            sb.put("\n");
            foreach (lnk; blk.links)
            {
                sb.put("  ");
                if (lnk.label.length)
                {
                    sb.put(lnk.label);
                    sb.put(": ");
                }
                sb.put(lnk.url);
                sb.put("\n");
            }
            break;
        case ComponentKind.text:
            sb.put(blk.body);
            sb.put("\n");
            break;
        }
    }
    return sb.data;
}

private string jsonStr(const JSONValue obj, string key, string fallback = "") @safe
{
    if (obj.type != JSONType.object)
        return fallback;
    if (auto p = key in obj)
    {
        if (p.type == JSONType.string)
            return p.str;
        if (p.type == JSONType.integer)
            return p.integer.to!string;
        if (p.type == JSONType.uinteger)
            return p.uinteger.to!string;
        if (p.type == JSONType.float_)
            return p.floating.to!string;
        if (p.type == JSONType.true_)
            return "true";
        if (p.type == JSONType.false_)
            return "false";
    }
    return fallback;
}

private double jsonNum(const JSONValue obj, string key, double fallback) @safe
{
    if (obj.type != JSONType.object)
        return fallback;
    if (auto p = key in obj)
    {
        if (p.type == JSONType.float_)
            return p.floating;
        if (p.type == JSONType.integer)
            return cast(double) p.integer;
        if (p.type == JSONType.uinteger)
            return cast(double) p.uinteger;
    }
    return fallback;
}

/// Parses FreeCLI Component Protocol v1 JSONL into typed `ComponentBlock[]`.
ComponentBlock[] parseComponentJsonl(string input)
{
    string ignored;
    return parseComponentStream(input, ignored);
}

/// Parses FreeCLI Component Protocol v1 JSONL into typed blocks and optional `surfaceBg`.
ComponentBlock[] parseComponentStream(string input, out string surfaceBg)
{
    surfaceBg = "";
    ComponentBlock[] outBlocks;
    foreach (rawLine; input.splitLines())
    {
        string ln = rawLine.strip();
        if (!ln.length)
            continue;
        JSONValue j;
        try
            j = parseJSON(ln);
        catch (JSONException)
            continue;
        if (j.type != JSONType.object)
            continue;
        if (auto pv = "v" in j)
        {
            if (pv.type == JSONType.integer && pv.integer != componentProtocolVersion)
                continue;
        }
        string kindStr = jsonStr(j, "op", jsonStr(j, "type", ""));
        if (kindStr == "surface")
        {
            string sb = jsonStr(j, "background", jsonStr(j, "bg", "")).strip();
            if (sb.length)
                surfaceBg = sb;
            continue;
        }
        ComponentBlock blk;
        blk.scale = clampScale(jsonNum(j, "scale", 1.0));
        blk.bg = jsonStr(j, "bg", jsonStr(j, "background", "")).strip();
        switch (kindStr)
        {
        case "section":
            blk.kind = ComponentKind.section;
            blk.title = jsonStr(j, "title");
            blk.subtitle = jsonStr(j, "subtitle");
            blk.tone = jsonStr(j, "tone", "neutral");
            break;
        case "table":
            blk.kind = ComponentKind.table;
            if (auto pc = "columns" in j)
            {
                if (pc.type == JSONType.array)
                {
                    foreach (c; pc.array)
                    {
                        if (c.type == JSONType.string)
                            blk.columns ~= TableColumn(c.str, c.str, "left", 1);
                        else if (c.type == JSONType.object)
                        {
                            string key = jsonStr(c, "key");
                            string lbl = jsonStr(c, "label", key);
                            string aln = jsonStr(c, "align", "left") == "right" ? "right" : "left";
                            int prio = cast(int) jsonNum(c, "priority", 1.0);
                            if (prio < 1)
                                prio = 1;
                            if (prio > 4)
                                prio = 4;
                            blk.columns ~= TableColumn(key.length ? key : lbl, lbl.length ? lbl : key, aln, prio);
                        }
                    }
                }
            }
            if (auto pr = "rows" in j)
            {
                if (pr.type == JSONType.array)
                {
                    foreach (r; pr.array)
                    {
                        string[] rowCells;
                        if (r.type == JSONType.array)
                        {
                            foreach (v; r.array)
                                rowCells ~= v.type == JSONType.string ? v.str : v.toString();
                        }
                        else if (r.type == JSONType.object)
                        {
                            foreach (col; blk.columns)
                                rowCells ~= jsonStr(r, col.key);
                        }
                        blk.rows ~= rowCells;
                    }
                }
            }
            if (auto ps = "styles" in j)
            {
                if (ps.type == JSONType.array)
                {
                    foreach (sr; ps.array)
                    {
                        string[] sRow;
                        if (sr.type == JSONType.array)
                        {
                            foreach (sv; sr.array)
                                sRow ~= sv.type == JSONType.string ? sv.str : "";
                        }
                        blk.cellStyles ~= sRow;
                    }
                }
            }
            break;
        case "notice":
            blk.kind = ComponentKind.notice;
            blk.tone = jsonStr(j, "tone", "info");
            blk.body = jsonStr(j, "text", jsonStr(j, "body"));
            if (auto pl = "links" in j)
            {
                if (pl.type == JSONType.array)
                {
                    foreach (lv; pl.array)
                    {
                        if (lv.type == JSONType.object)
                            blk.links ~= ComponentLink(jsonStr(lv, "label"), jsonStr(lv, "url"));
                    }
                }
            }
            break;
        case "text":
            blk.kind = ComponentKind.text;
            blk.body = jsonStr(j, "text", jsonStr(j, "body"));
            break;
        default:
            continue;
        }
        outBlocks ~= blk;
    }
    return outBlocks;
}

/// Serializes `ComponentBlock[]` into FreeCLI Component Protocol v1 JSONL.
string serializeComponentJsonl(const ComponentBlock[] blocks, string surfaceBgHex = "") @safe
{
    auto sb = appender!string();
    if (surfaceBgHex.length)
    {
        JSONValue sj = [
            "v": JSONValue(componentProtocolVersion),
            "type": JSONValue("surface"),
            "background": JSONValue(surfaceBgHex),
        ];
        sb.put(sj.toString());
        sb.put("\n");
    }
    foreach (blk; blocks)
    {
        JSONValue j = ["v": JSONValue(componentProtocolVersion)];
        double sc = clampScale(blk.scale);
        if (sc != 1.0)
            j["scale"] = JSONValue(sc);
        if (blk.bg.length)
            j["bg"] = JSONValue(blk.bg);

        final switch (blk.kind)
        {
        case ComponentKind.section:
            j["type"] = JSONValue("section");
            j["title"] = JSONValue(blk.title);
            if (blk.subtitle.length)
                j["subtitle"] = JSONValue(blk.subtitle);
            if (blk.tone.length && blk.tone != "neutral")
                j["tone"] = JSONValue(blk.tone);
            break;
        case ComponentKind.table:
            j["type"] = JSONValue("table");
            JSONValue[] cols;
            foreach (c; blk.columns)
            {
                JSONValue jc = [
                    "key": JSONValue(c.key),
                    "label": JSONValue(c.label),
                    "align": JSONValue(c.align_),
                    "priority": JSONValue(c.priority),
                ];
                cols ~= jc;
            }
            j["columns"] = JSONValue(cols);
            JSONValue[] rows;
            foreach (r; blk.rows)
            {
                JSONValue[] cells;
                foreach (cell; r)
                    cells ~= JSONValue(cell);
                rows ~= JSONValue(cells);
            }
            j["rows"] = JSONValue(rows);
            if (blk.cellStyles.length)
            {
                JSONValue[] sRows;
                foreach (sr; blk.cellStyles)
                {
                    JSONValue[] sCells;
                    foreach (sv; sr)
                        sCells ~= JSONValue(sv);
                    sRows ~= JSONValue(sCells);
                }
                j["styles"] = JSONValue(sRows);
            }
            break;
        case ComponentKind.notice:
            j["type"] = JSONValue("notice");
            j["tone"] = JSONValue(blk.tone.length ? blk.tone : "info");
            j["text"] = JSONValue(blk.body);
            if (blk.links.length)
            {
                JSONValue[] lnks;
                foreach (l; blk.links)
                    lnks ~= JSONValue(["label": JSONValue(l.label), "url": JSONValue(l.url)]);
                j["links"] = JSONValue(lnks);
            }
            break;
        case ComponentKind.text:
            j["type"] = JSONValue("text");
            j["text"] = JSONValue(blk.body);
            break;
        }
        sb.put(j.toString());
        sb.put("\n");
    }
    return sb.data;
}

// ---- Built-in structured generators ----

bool canHandleStructuredLs(string[] words) @safe pure
{
    if (words.length == 0)
        return false;
    string cmd = words[0];
    foreach_reverse (i; 0 .. cmd.length)
    {
        if (cmd[i] == '/' || cmd[i] == '\\')
        {
            cmd = cmd[i + 1 .. $];
            break;
        }
    }
    cmd = cmd.toLower();
    if (cmd != "ls")
        return false;
    bool sawPath = false;
    foreach (w; words[1 .. $])
    {
        if (w.length > 0 && w[0] == '-')
        {
            if (w.length == 1 || w[1] == '-')
                return false;
            foreach (char ch; w[1 .. $])
            {
                if (ch != 'a' && ch != 'l')
                    return false;
            }
        }
        else
        {
            if (sawPath)
                return false;
            sawPath = true;
        }
    }
    return true;
}

private string formatBytes(ulong bytes) @safe pure
{
    import std.format : format;

    if (bytes < 1024)
        return bytes.to!string ~ " B";
    if (bytes < 1024 * 1024)
        return format("%.1f KB", cast(double) bytes / 1024.0);
    if (bytes < 1024UL * 1024 * 1024)
        return format("%.1f MB", cast(double) bytes / (1024.0 * 1024.0));
    return format("%.2f GB", cast(double) bytes / (1024.0 * 1024.0 * 1024.0));
}

private string formatModTime(long unixSecs) @safe nothrow
{
    import std.datetime.systime : SysTime;
    import std.format : format;

    try
    {
        auto st = SysTime.fromUnixTime(unixSecs);
        return format("%04d-%02d-%02d %02d:%02d", st.year, cast(int) st.month, st.day, st.hour, st.minute);
    }
    catch (Exception)
    {
        return "-";
    }
}

private bool looksExecutable(string name) @safe pure
{
    string low = name.toLower();
    foreach (ext; [".exe", ".bat", ".cmd", ".ps1", ".com", ".sh"])
        if (low.length >= ext.length && low[$ - ext.length .. $] == ext)
            return true;
    return false;
}

ComponentOutput buildLsComponent(string[] words)
{
    import std.file : DirEntry, FileException, SpanMode, dirEntries, getcwd;
    import std.path : baseName;

    bool showAll = false;
    string target = ".";
    foreach (w; words[1 .. $])
    {
        if (w.length > 0 && w[0] == '-')
        {
            foreach (char ch; w[1 .. $])
                if (ch == 'a')
                    showAll = true;
        }
        else
        {
            target = w;
        }
    }

    string displayTarget = target;
    if (target == ".")
    {
        try
            displayTarget = getcwd();
        catch (FileException)
            displayTarget = ".";
    }

    ComponentOutput outComp;
    outComp.command = words.join(" ");

    struct EntryInfo
    {
        string name;
        bool isDir;
        bool isLink;
        ulong size;
        long mtime;
    }

    EntryInfo[] entries;
    try
    {
        foreach (DirEntry de; dirEntries(target, SpanMode.shallow))
        {
            string nm = baseName(de.name);
            if (!showAll && nm.length && nm[0] == '.')
                continue;
            EntryInfo info;
            info.name = nm;
            try
                info.isLink = de.isSymlink;
            catch (FileException)
                info.isLink = false;
            try
                info.isDir = de.isDir;
            catch (FileException)
                info.isDir = false;
            if (!info.isDir)
            {
                try
                    info.size = de.size;
                catch (FileException)
                    info.size = 0;
            }
            try
                info.mtime = de.timeLastModified.toUnixTime();
            catch (FileException)
                info.mtime = 0;
            entries ~= info;
        }
    }
    catch (FileException e)
    {
        ComponentBlock err;
        err.kind = ComponentKind.notice;
        err.tone = "err";
        err.body = "ls: " ~ e.msg;
        outComp.blocks = [err];
        outComp.plainFallback = renderPlainFallback(outComp.blocks);
        return outComp;
    }

    entries.sort!((a, b) {
        if (a.isDir != b.isDir)
            return a.isDir && !b.isDir;
        return a.name.toLower() < b.name.toLower();
    });

    size_t dirCount = 0;
    size_t fileCount = 0;
    ComponentBlock tbl;
    tbl.kind = ComponentKind.table;
    tbl.columns = [
        TableColumn("name", "Name", "left", 1),
        TableColumn("size", "Size", "right", 2),
        TableColumn("modified", "Modified", "left", 3),
        TableColumn("type", "Type", "left", 4),
    ];

    foreach (e; entries)
    {
        if (e.isDir)
            dirCount++;
        else
            fileCount++;
        string nameCell = e.isDir ? (e.name ~ "/") : e.name;
        string sizeCell = e.isDir ? "-" : formatBytes(e.size);
        string modCell = e.mtime > 0 ? formatModTime(e.mtime) : "-";
        string typeCell = e.isLink ? "link" : (e.isDir ? "dir" : (looksExecutable(e.name) ? "exec" : "file"));
        string nameStyle = e.isLink ? "link" : (e.isDir ? "dir" : (looksExecutable(e.name) ? "exec" : "file"));
        tbl.rows ~= [nameCell, sizeCell, modCell, typeCell];
        tbl.cellStyles ~= [nameStyle, "num", "muted", "muted"];
    }

    ComponentBlock head;
    head.kind = ComponentKind.section;
    head.scale = 1.15;
    head.title = displayTarget;
    head.subtitle = entries.length.to!string ~ " items (" ~ dirCount.to!string ~ " dirs, "
        ~ fileCount.to!string ~ " files) \u2014 resize window to reflow";

    outComp.blocks = [head, tbl];
    if (entries.length == 0)
    {
        ComponentBlock emptyNotice;
        emptyNotice.kind = ComponentKind.notice;
        emptyNotice.tone = "info";
        emptyNotice.body = showAll ? "Directory is empty." : "No visible entries (use ls -a for dotfiles).";
        outComp.blocks = [head, emptyNotice];
    }
    outComp.plainFallback = renderPlainFallback(outComp.blocks);
    return outComp;
}

ComponentOutput buildDemoComponent()
{
    ComponentBlock hero;
    hero.kind = ComponentKind.section;
    hero.scale = 1.35;
    hero.title = "FreeCLI Component Output";
    hero.subtitle = "Dual-channel structured blocks \u2014 resize this window to watch columns reflow live";

    ComponentBlock tbl;
    tbl.kind = ComponentKind.table;
    tbl.columns = [
        TableColumn("component", "Component", "left", 1),
        TableColumn("layer", "Layer", "left", 2),
        TableColumn("status", "Status", "left", 2),
        TableColumn("scale", "Scale", "right", 3),
        TableColumn("notes", "Notes", "left", 4),
    ];
    tbl.rows = [
        ["plush", "Structured shell", "v0 live", "1.00x", "Dual-channel JSONL v1 + live resize reflow"],
        ["prohelp", "CLI help spec", "active", "1.00x", "Unboxed Help Blocks + calm L4 info glyph"],
        ["open-terminal", "D GPU host", "scaffold", "1.35x", "Vello section-zoom & private font loading"],
        ["webview-surface", "HTML op log", "demo", "1.15x", "layout.html + append-only ops.jsonl"],
        ["component-footer", "Metadata", "spec", "0.85x", "Relative vertical zoom without inline reflow"],
    ];
    tbl.cellStyles = [
        ["cmd", "file", "ok", "num", "muted"],
        ["cmd", "file", "ok", "num", "muted"],
        ["flag", "file", "warn", "num", "muted"],
        ["flag", "file", "ok", "num", "muted"],
        ["muted", "muted", "num", "num", "muted"],
    ];

    ComponentBlock notice;
    notice.kind = ComponentKind.notice;
    notice.tone = "info";
    notice.body = "Pipes and agents still receive honest plain stdout; interactive hosts consume FREECLI_UI_STREAM JSONL v1 blocks.";
    notice.links = [ComponentLink("Spec", "https://github.com/FreeCLI/shell-architecture")];

    ComponentBlock foot;
    foot.kind = ComponentKind.section;
    foot.scale = 0.85;
    foot.title = "Commands";
    foot.subtitle = "Try: ls, ui reflow, ui raw, ui json, ui history";

    ComponentOutput outComp;
    outComp.command = "ui demo";
    outComp.blocks = [hero, tbl, notice, foot];
    outComp.plainFallback = renderPlainFallback(outComp.blocks);
    return outComp;
}

ComponentOutput buildHistoryComponent(const ComponentOutput[] history)
{
    ComponentBlock head;
    head.kind = ComponentKind.section;
    head.scale = 1.15;
    head.title = "Component History";
    head.subtitle = history.length.to!string ~ " structured outputs captured this session";

    ComponentOutput outComp;
    outComp.command = "ui history";

    if (history.length == 0)
    {
        ComponentBlock empty;
        empty.kind = ComponentKind.notice;
        empty.tone = "info";
        empty.body = "No structured outputs recorded yet. Run ls or ui demo.";
        outComp.blocks = [head, empty];
        outComp.plainFallback = renderPlainFallback(outComp.blocks);
        return outComp;
    }

    import std.format : format;

    ComponentBlock tbl;
    tbl.kind = ComponentKind.table;
    tbl.columns = [
        TableColumn("idx", "#", "right", 1),
        TableColumn("cmd", "Command", "left", 1),
        TableColumn("blocks", "Blocks", "right", 2),
        TableColumn("scale", "Peak Scale", "right", 3),
    ];
    foreach (i, h; history)
    {
        tbl.rows ~= [
            (i + 1).to!string,
            h.command.length ? h.command : "(stream)",
            h.blocks.length.to!string,
            format("%.2fx", peakScale(h.blocks)),
        ];
        tbl.cellStyles ~= ["muted", "cmd", "num", "num"];
    }
    outComp.blocks = [head, tbl];
    outComp.plainFallback = renderPlainFallback(outComp.blocks);
    return outComp;
}

unittest
{
    import std.string : indexOf;

    assert(clampScale(0.2) == 0.75);
    assert(clampScale(3.0) == 2.0);
    assert(clampScale(0.0) == 1.0);
    assert(clampScale(1.25) == 1.25);

    import std.math : abs;

    auto demo = buildDemoComponent();
    auto jsonl = serializeComponentJsonl(demo.blocks);
    assert(jsonl.indexOf(`"v":1`) >= 0, jsonl);
    assert(jsonl.indexOf(`"scale":`) >= 0, jsonl);
    auto parsed = parseComponentJsonl(jsonl);
    assert(parsed.length == demo.blocks.length);
    assert(parsed[0].kind == ComponentKind.section && abs(parsed[0].scale - 1.35) < 0.001, jsonl);
    assert(parsed[1].kind == ComponentKind.table && parsed[1].columns.length == 5 && parsed[1].rows.length == 5);
    assert(parsed[2].kind == ComponentKind.notice && parsed[2].links.length == 1);
    assert(abs(parsed[3].scale - 0.85) < 0.001, jsonl);

    // Table reflow invariant across wide, standard, narrow, and tiny widths.
    foreach (w; [120, 80, 52, 36])
    {
        auto rc = renderComponents(demo.blocks, w, true, true);
        assert(rc.raw.length == rc.visible.length && rc.visible.length > 0);
        int limit = w > 20 ? w - 1 : 19;
        foreach (ln; rc.visible)
            assert(displayWidth(ln) <= limit, "line exceeded width " ~ limit.to!string ~ ": " ~ ln);
    }

    // Narrow width folds lower-priority columns and emits an info hint.
    auto narrow = renderComponents(demo.blocks, 48, true, false);
    assert(narrow.visible.join("\n").indexOf("hidden at 48 cols") >= 0);

    // Plain fallback contains zero ANSI escape codes.
    auto plain = renderPlainFallback(demo.blocks);
    assert(plain.indexOf("\x1b[") < 0);
    assert(plain.indexOf("FreeCLI Component Output") >= 0);
    assert(plain.indexOf("Component\tLayer") >= 0);

    // `parseComponentJsonl` supports object rows and ignores unsupported protocol versions.
    string objJson = `{"v":1,"op":"table","columns":[{"key":"k","label":"Key"},{"key":"v","label":"Val","align":"right"}],"rows":[{"k":"a","v":"1"}]}` ~ "\n"
        ~ `{"v":99,"op":"text","text":"future"}` ~ "\n";
    auto objBlocks = parseComponentJsonl(objJson);
    assert(objBlocks.length == 1);
    assert(objBlocks[0].rows == [["a", "1"]]);

    // Structured `ls` matching.
    assert(canHandleStructuredLs(["ls"]));
    assert(canHandleStructuredLs(["ls", "-la"]));
    assert(canHandleStructuredLs(["ls", "-a", "."]));
    assert(!canHandleStructuredLs(["ls", "--help"]));
    assert(!canHandleStructuredLs(["ls", "-R"]));
    assert(!canHandleStructuredLs(["ls", "--color=never"]));
    assert(!canHandleStructuredLs(["ls", "a", "b"]));
    assert(!canHandleStructuredLs(["dir"]));

    auto lsOut = buildLsComponent(["ls", "."]);
    assert(lsOut.blocks.length >= 2);
    assert(lsOut.blocks[0].kind == ComponentKind.section);

    // Surface + per-block background JSONL v1 round-trip and >16-color gating.
    auto bgBlocks = [demo.blocks[0]];
    bgBlocks[0].bg = "#0B1512";
    auto bgJsonl = serializeComponentJsonl(bgBlocks, "#0C1319");
    assert(bgJsonl.indexOf(`"type":"surface"`) >= 0 && bgJsonl.indexOf(`"#0C1319"`) >= 0, bgJsonl);
    assert(bgJsonl.indexOf(`"bg":"#0B1512"`) >= 0, bgJsonl);
    string parsedSurf;
    auto parsedBg = parseComponentStream(bgJsonl, parsedSurf);
    assert(parsedSurf == "#0C1319" && parsedBg.length == 1 && parsedBg[0].bg == "#0B1512");

    auto rcTc = renderComponents(parsedBg, 80, true, PlushColorDepth.truecolor, parsedSurf, false);
    assert(rcTc.raw[0].indexOf("\x1b[48;2;11;21;18m") >= 0, rcTc.raw[0]);
    assert(rcTc.raw[0].indexOf("\x1b[24m\x1b[K\x1b[0m") >= 0, rcTc.raw[0]);

    auto rc256 = renderComponents(parsedBg, 80, true, PlushColorDepth.ansi256, parsedSurf, false);
    assert(rc256.raw[0].indexOf("\x1b[48;5;") >= 0, rc256.raw[0]);
    assert(rc256.raw[0].indexOf("\x1b[48;2;") < 0, rc256.raw[0]);

    auto rc16 = renderComponents(parsedBg, 80, true, PlushColorDepth.ansi16, parsedSurf, false);
    assert(rc16.raw[0].indexOf("\x1b[48;") < 0, rc16.raw[0]);
    assert(rc16.raw[0].indexOf("\x1b[40m") < 0 && rc16.raw[0].indexOf("\x1b[44m") < 0, rc16.raw[0]);

    auto rcNone = renderComponents(parsedBg, 80, true, PlushColorDepth.none, parsedSurf, false);
    assert(rcNone.raw[0].indexOf("\x1b[") < 0, rcNone.raw[0]);
}
