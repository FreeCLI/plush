module openshell.langcmd;

import openshell.locale;
import openshell.preamble : osc8;

/// What `lang` should do. Rendering is separate so tests stay off the console.

enum LangKind
{
    root,
    region,
    switched,
    usageError,
}

struct Span
{
    int line;
    int col0;
    int col1;
    string[] argv;
}

struct Painted
{
    string[] lines;
    /// Same rows as `lines`. OSC 8 is applied when the caller asked for it.
    string[] raw;
    Span[] spans;
}

struct LangPlan
{
    LangKind kind;
    string region;
    string code;
    string message;
    LocaleRow[] rows;
    /// Arguments a following `lang <number>` selects. Empty when this call
    /// did not print a numbered list.
    string[] picks;
    int status;
}

LangPlan planLang(string[] args, LocaleCatalog cat, string[] menu)
{
    LangPlan p;
    if (args.length > 1)
    {
        p.kind = LangKind.usageError;
        p.status = 2;
        p.message = "error: unexpected argument '" ~ args[1] ~ "'\n  see: lang -help";
        return p;
    }
    if (args.length == 0)
    {
        p.kind = LangKind.root;
        foreach (name; listedRegions(cat))
            p.picks ~= lower(name);
        return p;
    }
    auto a = args[0];
    if (hasCodeset(a))
    {
        p.kind = LangKind.usageError;
        p.status = 2;
        p.message = "error: invalid language code '" ~ a ~ "': no codeset or modifier\n"
            ~ "  write: en_us, en-US or enus";
        return p;
    }
    if (allDigits(a))
    {
        int n;
        try
            n = toInt(a);
        catch (Exception)
            n = 0;
        if (menu.length == 0 || n < 1 || n > cast(int) menu.length)
        {
            p.kind = LangKind.usageError;
            p.status = 2;
            p.message = "error: no entry " ~ a ~ " in the last list\n  see: lang";
            return p;
        }
        return planLang([menu[n - 1]], cat, null);
    }
    auto regionRows = cat.inRegion(a);
    if (regionRows.length)
    {
        p.kind = LangKind.region;
        p.region = regionLabel(cat, a);
        p.rows = regionRows;
        foreach (row; regionRows)
            p.picks ~= row.canonical;
        return p;
    }
    if (bareLanguage(a))
    {
        auto exact = cat.canonicalOf(a);
        auto vars = cat.variantsOf(a);
        if (exact.length)
        {
            p.kind = LangKind.switched;
            p.code = exact;
            return p;
        }
        if (vars.length > 1)
        {
            p.kind = LangKind.usageError;
            p.status = 2;
            p.message = disambiguation(a, vars);
            return p;
        }
        if (vars.length == 1)
        {
            p.kind = LangKind.switched;
            p.code = vars[0].canonical;
            return p;
        }
    }
    auto canon = cat.canonicalOf(a);
    if (canon.length)
    {
        p.kind = LangKind.switched;
        p.code = canon;
        return p;
    }
    if (cat.registeredCode(a))
    {
        p.kind = LangKind.usageError;
        p.status = 1;
        p.message = "error: no input-language pack for '" ~ a ~ "'\n  installed: "
            ~ installedList(cat) ~ "\n  see: lang -help";
        return p;
    }
    p.kind = LangKind.usageError;
    p.status = 2;
    auto hint = suggestRegion(cat, a);
    p.message = "error: unknown language or region '" ~ a ~ "'";
    if (hint.length)
        p.message ~= "\n  did you mean: " ~ hint;
    p.message ~= "\n  see: lang -help";
    return p;
}

Painted renderLang(LangPlan plan, LocaleCatalog cat, string active, bool globe, bool osc)
{
    final switch (plan.kind)
    {
    case LangKind.root:
        return renderRoot(cat, active, globe, osc, plan.picks);
    case LangKind.region:
        return renderRows(plan.region, plan.rows, osc);
    case LangKind.switched:
        Painted p;
        auto line = "Input language: " ~ mark(plan.code, globe);
        p.lines = [line];
        p.raw = [line];
        return p;
    case LangKind.usageError:
        Painted e;
        e.lines = splitKeep(plan.message);
        e.raw = e.lines.dup;
        return e;
    }
}

private Painted renderRoot(LocaleCatalog cat, string active, bool globe, bool osc, string[] picks)
{
    Painted p;
    addPlain(p, "Input language: " ~ mark(active, globe));
    addPlain(p, "");
    foreach (i, name; picks)
    {
        auto label = numberLabel(i + 1, name);
        addLinked(p, label, name, ["lang", name], osc);
    }
    addPlain(p, "Type: lang <region|code>, or lang <number> to pick from this list.");
    return p;
}

private Painted renderRows(string title, LocaleRow[] rows, bool osc)
{
    Painted p;
    addPlain(p, title ~ ":");
    foreach (i, row; rows)
    {
        auto label = numberLabel(i + 1, row.canonical);
        addLinked(p, label, row.canonical, ["lang", row.canonical], osc);
    }
    addPlain(p, "Type: lang <code>, or lang <number> to pick from this list.");
    return p;
}

private string mark(string code, bool globe)
{
    if (globe)
        return "\U0001F310 " ~ code;
    return "[" ~ code ~ "]";
}

private void addPlain(ref Painted p, string line)
{
    p.lines ~= line;
    p.raw ~= line;
}

private void addLinked(ref Painted p, string visible, string word, string[] argv, bool osc)
{
    import std.string : indexOf;

    auto at = visible.indexOf(word);
    int col0 = 1;
    int col1 = cast(int) visible.length;
    string raw = visible;
    if (at >= 0)
    {
        col0 = cast(int) at + 1;
        col1 = col0 + cast(int) word.length - 1;
        if (osc)
            raw = visible[0 .. at] ~ osc8("oso-lang:" ~ word, word) ~ visible[at + word.length .. $];
    }
    p.spans ~= Span(cast(int) p.lines.length, col0, col1, argv);
    p.lines ~= visible;
    p.raw ~= raw;
}

private string numberLabel(size_t n, string rest)
{
    return "  " ~ num(n) ~ "  " ~ rest;
}

private string num(size_t n)
{
    import std.conv : to;

    return to!string(n);
}

private int toInt(string s)
{
    import std.conv : to;

    return to!int(s);
}

private bool allDigits(string s)
{
    if (s.length == 0)
        return false;
    foreach (char c; s)
    {
        if (c < '0' || c > '9')
            return false;
    }
    return true;
}

private bool bareLanguage(string s)
{
    if (s.length < 2 || s.length > 3)
        return false;
    foreach (char c; s)
    {
        bool alpha = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
        if (!alpha)
            return false;
    }
    return true;
}

private bool hasCodeset(string code)
{
    import std.string : indexOf;

    return code.indexOf('.') >= 0 || code.indexOf('@') >= 0;
}

private string regionLabel(LocaleCatalog cat, string name)
{
    foreach (n; cat.regionNames())
    {
        if (lower(n) == lower(name))
            return n;
    }
    return name;
}

private string disambiguation(string language, LocaleRow[] vars)
{
    string msg = "error: '" ~ language ~ "' has regional variants; pick one";
    foreach (row; vars)
        msg ~= "\n  " ~ row.canonical ~ " : " ~ row.hyphenless;
    msg ~= "\n  see: lang -help";
    return msg;
}

private string installedList(LocaleCatalog cat)
{
    import std.algorithm.sorting : sort;

    string[] names;
    foreach (row; cat.all())
        names ~= row.canonical;
    sort(names);
    bool more;
    if (names.length > 8)
    {
        names = names[0 .. 8].dup;
        more = true;
    }
    string r;
    foreach (i, name; names)
    {
        if (i)
            r ~= ", ";
        r ~= name;
    }
    if (more)
        r ~= ", ...";
    return r;
}

private string suggestRegion(LocaleCatalog cat, string token)
{
    string best;
    int bestD = 3;
    auto key = lower(token);
    foreach (name; cat.regionNames())
    {
        auto n = lower(name);
        auto d = editDistance(key, n);
        if (d > 0 && d < bestD)
        {
            bestD = d;
            best = n;
        }
    }
    if (bestD <= 2)
        return best;
    return null;
}

private int editDistance(string a, string b)
{
    int[] prev = new int[b.length + 1];
    int[] curr = new int[b.length + 1];
    foreach (j; 0 .. b.length + 1)
        prev[j] = cast(int) j;
    foreach (i, char ca; a)
    {
        curr[0] = cast(int) i + 1;
        foreach (j, char cb; b)
        {
            int cost = ca == cb ? 0 : 1;
            int del = prev[j + 1] + 1;
            int ins = curr[j] + 1;
            int sub = prev[j] + cost;
            int m = del < ins ? del : ins;
            curr[j + 1] = m < sub ? m : sub;
        }
        prev[] = curr[];
    }
    return prev[b.length];
}

private string flatForm(string s)
{
    import std.string : replace, toLower;

    return s.toLower.replace("-", "").replace("_", "");
}

private string lower(string s)
{
    import std.string : toLower;

    return s.toLower;
}

private string[] splitKeep(string s)
{
    import std.string : lineSplitter;

    string[] rows;
    foreach (line; lineSplitter(s))
        rows ~= line;
    return rows;
}

unittest
{
    import std.string : indexOf;

    auto cat = new Fixture();
    auto root = planLang(null, cat, null);
    assert(root.kind == LangKind.root);
    assert(root.picks.length >= 1);
    auto painted = renderLang(root, cat, "en", true, true);
    assert(painted.lines[0].indexOf("en") > 0);
    bool sawAfrica;
    bool sawLink;
    foreach (i, line; painted.lines)
    {
        if (line.indexOf("africa") >= 0)
            sawAfrica = true;
        if (painted.raw[i].indexOf("oso-lang:africa") >= 0)
            sawLink = true;
    }
    assert(sawAfrica && sawLink);

    auto africa = planLang(["africa"], cat, null);
    assert(africa.kind == LangKind.region);
    assert(africa.rows.length == 1);
    assert(africa.rows[0].canonical == "sw-KE");
    assert(africa.picks == ["sw-KE"]);

    auto one = planLang(["1"], cat, root.picks);
    assert(one.kind == LangKind.region);
    assert(one.region == "Africa");

    auto none = planLang(["1"], cat, null);
    assert(none.kind == LangKind.usageError && none.status == 2);
    assert(none.message.indexOf("no entry 1") > 0);

    auto many = planLang(["en"], cat, null);
    assert(many.kind == LangKind.switched && many.code == "en");

    auto us = planLang(["en-US"], cat, null);
    assert(us.kind == LangKind.switched && us.code == "en-US");
    us = planLang(["en_us"], cat, null);
    assert(us.kind == LangKind.switched && us.code == "en-US");
    us = planLang(["ENUS"], cat, null);
    assert(us.kind == LangKind.switched && us.code == "en-US");

    auto hant = planLang(["zhhant"], cat, null);
    assert(hant.kind == LangKind.switched && hant.code == "zh-Hant");

    auto zh = planLang(["zh"], cat, null);
    assert(zh.kind == LangKind.usageError && zh.status == 2);
    assert(zh.message.indexOf("regional variants") > 0);
    assert(zh.message.indexOf("zh-Hant : zhhant") > 0);

    auto bad = planLang(["nope"], cat, null);
    assert(bad.kind == LangKind.usageError && bad.status == 2);
    assert(bad.message.indexOf("unknown language or region") > 0);

    auto near = planLang(["asi"], cat, null);
    assert(near.status == 2);
    assert(near.message.indexOf("did you mean: asia") > 0);

    auto codeset = planLang(["en_US.UTF-8"], cat, null);
    assert(codeset.status == 2);
    assert(codeset.message.indexOf("codeset") > 0);

    auto two = planLang(["africa", "asia"], cat, null);
    assert(two.status == 2);
    assert(two.message.indexOf("unexpected argument 'asia'") > 0);

    auto missing = planLang(["fr-CA"], cat, null);
    assert(missing.status == 1);
    assert(missing.message.indexOf("no input-language pack") > 0);

    auto plain = renderLang(root, cat, "en-US", false, false);
    assert(plain.raw[0] == plain.lines[0]);
    assert(plain.lines[0].indexOf("[en-US]") > 0);
}

private class Fixture : LocaleCatalog
{
    LocaleRow[] rows;

    this()
    {
        rows = [
            LocaleRow("en", "Other", "English", "English", "en", "en"),
            LocaleRow("en-US", "Americas", "English (United States)", "English", "enus", "en_us"),
            LocaleRow("en-GB", "Europe", "English (United Kingdom)", "English", "engb", "en_gb"),
            LocaleRow("es-MX", "Americas", "Spanish (Mexico)", "espanol", "esmx", "es_mx"),
            LocaleRow("sw-KE", "Africa", "Swahili (Kenya)", "Kiswahili", "swke", "sw_ke"),
            LocaleRow("zh-Hans", "Asia", "Chinese (Simplified)", "Chinese", "zhhans", "zh_hans"),
            LocaleRow("zh-Hant", "Asia", "Chinese (Traditional)", "Chinese", "zhhant", "zh_hant"),
        ];
    }

    override string canonicalOf(string input)
    {
        auto key = dashy(input);
        auto flat = flatForm(input);
        foreach (r; rows)
        {
            if (lower(r.canonical) == key)
                return r.canonical;
            if (r.hyphenless == flat)
                return r.canonical;
            if (r.underscore == lower(input))
                return r.canonical;
        }
        return null;
    }

    override LocaleRow[] variantsOf(string language)
    {
        auto lang = lower(primaryLanguage(dashy(language)));
        LocaleRow[] r;
        foreach (row; rows)
        {
            if (lower(primaryLanguage(row.canonical)) == lang)
                r ~= row;
        }
        return r;
    }

    override LocaleRow[] inRegion(string region)
    {
        LocaleRow[] r;
        foreach (row; rows)
        {
            if (lower(row.region) == lower(region))
                r ~= row;
        }
        return r;
    }

    override string[] regionNames()
    {
        return ["Africa", "Americas", "Asia", "Europe", "Oceania", "Other"];
    }

    override string mappingLine(string canonical)
    {
        foreach (r; rows)
        {
            if (r.canonical == canonical)
                return r.canonical ~ " : " ~ r.hyphenless ~ " / " ~ r.underscore;
        }
        return null;
    }

    override LocaleRow[] all()
    {
        return rows.dup;
    }

    override bool registeredCode(string input)
    {
        if (canonicalOf(input).length)
            return true;
        return flatForm(input) == "frca";
    }
}

private string dashy(string s)
{
    import std.string : replace, toLower;

    return s.toLower.replace("_", "-");
}
