module openshell.langcmd;

import openshell.helptext;
import openshell.locale;
import openshell.preamble : osc8;

/// What `lang` should do. Rendering is separate so tests stay off the console.

enum LangKind
{
    root,
    region,
    variants,
    switched,
    helpText,
    helpInteract,
    helpJson,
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
    /// Same rows as `lines`, with OSC 8 wrapped around the clickable word.
    string[] raw;
    Span[] spans;
}

struct LangPlan
{
    LangKind kind;
    string region;
    string code;
    string outputLang;
    string warning;
    string message;
    LocaleRow[] rows;
    int status;
}

LangPlan planLang(string[] args, LocaleCatalog cat)
{
    auto help = parseHelp(args);
    LangPlan p;
    p.warning = help.warning;
    p.outputLang = help.outputLang;
    if (help.error.length)
    {
        p.kind = LangKind.usageError;
        p.message = help.error;
        p.status = help.status ? help.status : 2;
        return p;
    }
    if (help.isHelp)
    {
        if (help.rest.length)
        {
            p.kind = LangKind.usageError;
            p.message = "open-shell: lang help has no further topic";
            p.status = 2;
            return p;
        }
        if (help.mode == HelpMode.json)
            p.kind = LangKind.helpJson;
        else if (help.mode == HelpMode.interact)
            p.kind = LangKind.helpInteract;
        else
            p.kind = LangKind.helpText;
        return p;
    }
    if (help.rest.length > 1)
    {
        p.kind = LangKind.usageError;
        p.message = "open-shell: lang takes one region or code";
        p.status = 2;
        return p;
    }
    if (help.rest.length == 0)
    {
        p.kind = LangKind.root;
        return p;
    }
    auto a = help.rest[0];
    if (allDigits(a))
    {
        auto regs = listedRegions(cat);
        int n;
        try
            n = toInt(a);
        catch (Exception)
            n = 0;
        if (n < 1 || n > cast(int) regs.length)
        {
            p.kind = LangKind.usageError;
            p.message = "open-shell: region number is out of range";
            p.status = 2;
            return p;
        }
        p.kind = LangKind.region;
        p.region = regs[n - 1];
        p.rows = cat.inRegion(p.region);
        return p;
    }
    auto canon = cat.canonicalOf(a);
    if (canon.length == 0)
    {
        auto regionRows = cat.inRegion(a);
        if (regionRows.length)
        {
            p.kind = LangKind.region;
            p.region = a;
            p.rows = regionRows;
            return p;
        }
        auto vars = cat.variantsOf(a);
        if (vars.length > 1)
        {
            p.kind = LangKind.variants;
            p.code = a;
            p.rows = vars;
            return p;
        }
        if (vars.length == 1)
        {
            p.kind = LangKind.switched;
            p.code = vars[0].canonical;
            return p;
        }
        p.kind = LangKind.usageError;
        p.message = "open-shell: unknown language or region: " ~ a;
        p.status = 2;
        return p;
    }
    auto lang = primaryLanguage(canon);
    auto vars = cat.variantsOf(lang);
    auto flat = flatForm(a);
    bool languageOnly = canon == lang || flat == lower(lang);
    if (languageOnly && vars.length > 1)
    {
        p.kind = LangKind.variants;
        p.code = lang;
        p.rows = vars;
        return p;
    }
    p.kind = LangKind.switched;
    p.code = canon;
    return p;
}

Painted renderLang(LangPlan plan, LocaleCatalog cat, string active)
{
    final switch (plan.kind)
    {
    case LangKind.root:
        return renderRoot(cat, active);
    case LangKind.region:
        return renderRows(plan.region, plan.rows);
    case LangKind.variants:
        return renderRows("Variants of " ~ plan.code, plan.rows);
    case LangKind.switched:
        Painted p;
        auto line = "Input language: " ~ plan.code;
        p.lines = [line];
        p.raw = [line];
        return p;
    case LangKind.helpText:
        return renderHelpPainted(HelpMode.text, cat);
    case LangKind.helpInteract:
        return renderHelpPainted(HelpMode.interact, cat);
    case LangKind.helpJson:
        Painted j;
        auto line = renderHelp(langHelpDoc(), HelpMode.json);
        if (line.length && line[$ - 1] == '\n')
            line = line[0 .. $ - 1];
        j.lines = [line];
        j.raw = [line];
        return j;
    case LangKind.usageError:
        Painted e;
        e.lines = [plan.message];
        e.raw = [plan.message];
        return e;
    }
}

private Painted renderRoot(LocaleCatalog cat, string active)
{
    Painted p;
    addPlain(p, "Input language: " ~ active);
    addPlain(p, "");
    addPlain(p, "Regions");
    auto regs = listedRegions(cat);
    foreach (i, name; regs)
    {
        auto n = cat.inRegion(name).length;
        auto label = numberLabel(i + 1, name ~ " (" ~ num(n) ~ ")");
        addLinked(p, label, name, ["lang", name]);
    }
    addPlain(p, "");
    addPlain(p, "Notation: en-US : enus / en_us");
    addPlain(p, "Type a region number or name, or a code. Click a row when the terminal reports mouse clicks.");
    addPlain(p, "Where the mouse is not available, type lang and the region or code.");
    return p;
}

private Painted renderRows(string title, LocaleRow[] rows)
{
    Painted p;
    addPlain(p, title);
    foreach (i, row; rows)
    {
        auto label = numberLabel(i + 1, row.canonical ~ "  " ~ row.english);
        auto map = row.canonical ~ " : " ~ row.hyphenless ~ " / " ~ row.underscore;
        if (row.hyphenless != lower(row.canonical) || row.underscore != lower(row.canonical))
            label ~= "  " ~ map;
        addLinked(p, label, row.canonical, ["lang", row.canonical]);
    }
    addPlain(p, "Type the code to switch. A number on this list is a label; click the row if the mouse is on.");
    return p;
}

private Painted renderHelpPainted(HelpMode mode, LocaleCatalog cat)
{
    Painted p;
    auto text = renderHelp(langHelpDoc(), mode);
    foreach (line; splitKeep(text))
        addPlain(p, line);
    addPlain(p, "");
    addPlain(p, "Code mapping");
    foreach (row; cat.all())
    {
        if (row.hyphenless == lower(row.canonical) && row.underscore == lower(row.canonical))
            continue;
        auto line = row.canonical ~ " : " ~ row.hyphenless ~ " / " ~ row.underscore;
        addLinked(p, line, row.canonical, ["lang", row.canonical]);
    }
    return p;
}

private void addPlain(ref Painted p, string line)
{
    p.lines ~= line;
    p.raw ~= line;
}

private void addLinked(ref Painted p, string visible, string word, string[] argv)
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
        raw = visible[0 .. at] ~ osc8("open-shell:lang/" ~ word, word) ~ visible[at + word.length .. $];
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
    auto cat = new Fixture();
    auto root = planLang(null, cat);
    assert(root.kind == LangKind.root);
    auto painted = renderLang(root, cat, "en");
    assert(painted.lines.length > 3);
    bool sawAfrica;
    foreach (line; painted.lines)
    {
        if (line.length >= 6)
        {
            import std.string : indexOf;

            if (line.indexOf("Africa") >= 0)
                sawAfrica = true;
        }
    }
    assert(sawAfrica);

    auto africa = planLang(["africa"], cat);
    assert(africa.kind == LangKind.region);
    assert(africa.rows.length == 1);
    assert(africa.rows[0].canonical == "sw-KE");

    auto one = planLang(["1"], cat);
    assert(one.kind == LangKind.region);
    assert(one.region == "Africa");

    auto many = planLang(["en"], cat);
    assert(many.kind == LangKind.variants);
    assert(many.rows.length > 1);

    auto us = planLang(["en-US"], cat);
    assert(us.kind == LangKind.switched && us.code == "en-US");
    us = planLang(["en_us"], cat);
    assert(us.kind == LangKind.switched && us.code == "en-US");
    us = planLang(["ENUS"], cat);
    assert(us.kind == LangKind.switched && us.code == "en-US");

    auto hant = planLang(["zhhant"], cat);
    assert(hant.kind == LangKind.switched && hant.code == "zh-Hant");

    auto zh = planLang(["zh"], cat);
    assert(zh.kind == LangKind.variants);

    auto bad = planLang(["nope"], cat);
    assert(bad.kind == LangKind.usageError && bad.status == 2);

    auto help = planLang(["-help"], cat);
    assert(help.kind == LangKind.helpText);
    auto hp = renderLang(help, cat, "en");
    import std.string : indexOf;

    bool sawMap;
    foreach (line; hp.lines)
    {
        if (line.indexOf("en-US : enus / en_us") >= 0)
            sawMap = true;
    }
    assert(sawMap);

    auto inter = planLang(["-help/interact"], cat);
    assert(inter.kind == LangKind.helpInteract);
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
}

private string dashy(string s)
{
    import std.string : replace, toLower;

    return s.toLower.replace("_", "-");
}
