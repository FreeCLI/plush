module plush.langcmd;

import plush.i18n;
import plush.locale;
import plush.preamble : osc8;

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
    /// Line text after the 2-column indicator gutter (for live hover / expiry repaint).
    string itemText;
    /// Canonical choice key (e.g. `"Americas"`, `"es-MX"`) used to stamp the
    /// blended dim checkmark on whichever item was selected when expiring a menu.
    string choiceKey;
    /// OSC 8 URI attached to this span when links are enabled.
    string uri;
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

LangPlan planLang(string[] args, LocaleCatalog cat, string[] menu, string activeLocale = "en-US")
{
    auto ui = uiFor(activeLocale);
    LangPlan p;
    if (args.length > 1)
    {
        p.kind = LangKind.usageError;
        p.status = 2;
        p.message = ui.unexpectedArgFmt ~ args[1] ~ "'\n" ~ ui.seeLangHelp;
        return p;
    }
    if (args.length == 0)
    {
        p.kind = LangKind.root;
        foreach (name; listedRegions(cat))
            p.picks ~= regionLabel(cat, name);
        return p;
    }
    auto a = args[0];
    if (hasCodeset(a))
    {
        p.kind = LangKind.usageError;
        p.status = 2;
        p.message = "error: invalid language code '" ~ a ~ ui.codesetRejected ~ "\n"
            ~ ui.writeForms;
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
            p.message = ui.noEntryPrefix ~ a ~ ui.noEntrySuffix ~ "\n" ~ ui.seeLang;
            return p;
        }
        return planLang([menu[n - 1]], cat, null, activeLocale);
    }
    auto regionQuery = normalizeRegionQuery(a);
    auto regionRows = cat.inRegion(regionQuery);
    if (regionRows.length)
    {
        p.kind = LangKind.region;
        p.region = regionLabel(cat, regionQuery);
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
            p.message = disambiguation(a, vars, ui);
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
        p.message = ui.noPackFor ~ a ~ "'\n" ~ ui.installedLabel
            ~ installedList(cat) ~ "\n" ~ ui.seeLangHelp;
        return p;
    }
    p.kind = LangKind.usageError;
    p.status = 2;
    auto hint = suggestRegion(cat, a);
    p.message = ui.unknownLangOrRegion ~ a ~ "'";
    if (hint.length)
        p.message ~= "\n" ~ ui.didYouMean ~ hint;
    p.message ~= "\n" ~ ui.seeLangHelp;
    return p;
}

Painted renderLang(LangPlan plan, LocaleCatalog cat, string active, bool globe, bool osc,
    string sessionToken = null, ulong menuSeq = 0)
{
    final switch (plan.kind)
    {
    case LangKind.root:
        return renderRoot(cat, active, globe, osc, plan.picks, sessionToken, menuSeq);
    case LangKind.region:
        return renderRows(plan.region, plan.rows, active, globe, osc, sessionToken, menuSeq);
    case LangKind.switched:
        auto ui = uiFor(plan.code);
        Painted p;
        auto line = ui.langSwitchedLabel ~ mark(plan.code, globe);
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

private string menuUri(string choiceKey, string sessionToken, ulong menuSeq) @safe pure
{
    import std.conv : to;

    if (sessionToken.length)
        return "sos-lang:s=" ~ sessionToken ~ "&m=" ~ menuSeq.to!string ~ "&cmd=" ~ choiceKey;
    return "sos-lang:" ~ choiceKey;
}

private Painted renderRoot(LocaleCatalog cat, string active, bool globe, bool osc, string[] picks,
    string sessionToken, ulong menuSeq)
{
    import std.array : replicate;

    auto ui = uiFor(active);
    Painted p;
    addPlain(p, ui.activeLanguageLabel ~ mark(active, globe));
    addPlain(p, "");

    // Compute canonical width so localized region names line up neatly on a second column.
    int maxCanon = 0;
    foreach (canonName; picks)
    {
        int w = displayWidth(canonName);
        if (w > maxCanon)
            maxCanon = w;
    }

    foreach (i, canonName; picks)
    {
        auto localName = localizedRegion(canonName, active);
        auto icon = regionIcon(canonName, globe);
        auto iconPart = icon.length ? (icon ~ " ") : "";
        auto numText = num(i + 1);
        string bilingual = canonName;
        if (lower(localName) != lower(canonName))
        {
            int pad = maxCanon - displayWidth(canonName);
            bilingual = canonName ~ (pad > 0 ? replicate(" ", pad) : "") ~ "   " ~ localName;
        }
        // Always reserve a 2-column indicator gutter (`"  "`) for hover / selected checkmarks.
        auto itemText = numText ~ "  " ~ iconPart ~ bilingual;
        auto line = "  " ~ itemText;
        auto uri = menuUri(canonName, sessionToken, menuSeq);
        addLinked(p, line, itemText, uri, ["lang", canonName], canonName, osc);
    }
    addPlain(p, "");
    addPlain(p, ui.langRootHint);
    return p;
}

private Painted renderRows(string title, LocaleRow[] rows, string active, bool globe, bool osc,
    string sessionToken, ulong menuSeq)
{
    import std.array : replicate;

    auto ui = uiFor(active);
    Painted p;
    auto icon = regionIcon(title, globe);
    auto iconPart = icon.length ? (icon ~ " ") : "";
    auto localTitle = localizedRegion(title, active);
    string header = iconPart ~ title;
    if (lower(localTitle) != lower(title))
        header ~= "  " ~ localTitle;
    addPlain(p, header ~ ":");

    int maxCode = 0;
    int maxEndo = 0;
    foreach (row; rows)
    {
        int cw = displayWidth(row.canonical);
        if (cw > maxCode)
            maxCode = cw;
        string endo = row.endonym.length ? row.endonym : row.english;
        int ew = displayWidth(endo);
        if (ew > maxEndo)
            maxEndo = ew;
    }

    foreach (i, row; rows)
    {
        auto numText = num(i + 1);
        auto numPad = (i + 1 < 10 && rows.length >= 10) ? " " : "";
        int codePad = maxCode - displayWidth(row.canonical);
        string endo = row.endonym.length ? row.endonym : row.english;
        string namePart = endo;
        if (row.english.length && row.english != endo)
        {
            int endoPad = maxEndo - displayWidth(endo);
            string compactSep = "  ";
            int alignedW = 4 + (numPad.length ? 1 : 0) + cast(int) numText.length + maxCode + 2
                + maxEndo + 2 + displayWidth(row.english);
            if (alignedW <= 76 && endoPad > 0)
                namePart = endo ~ replicate(" ", endoPad) ~ "  " ~ row.english;
            else
                namePart = endo ~ compactSep ~ row.english;
        }
        auto itemText = numPad ~ numText ~ "  " ~ row.canonical
            ~ (codePad > 0 ? replicate(" ", codePad) : "") ~ "  " ~ namePart;
        // 2-column indicator gutter (`"  "`) reserved for live green hover / dim selected checkmark.
        auto line = "  " ~ itemText;
        auto uri = menuUri(row.canonical, sessionToken, menuSeq);
        addLinked(p, line, itemText, uri, ["lang", row.canonical], row.canonical, osc);
    }
    addPlain(p, "");
    addPlain(p, ui.langRegionHint);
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

int displayWidth(string s) @safe pure
{
    import std.utf : byDchar;
    import plush.linebuf : charColumns;

    int w = 0;
    foreach (dchar c; s.byDchar)
        w += charColumns(c);
    return w;
}

private void addLinked(ref Painted p, string visible, string itemText, string uri,
    string[] argv, string choiceKey, bool osc)
{
    int col0 = 3; // after the 2-column indicator gutter
    int col1 = displayWidth(visible);
    string raw = visible;
    if (osc)
        raw = "  " ~ osc8(uri, itemText);
    p.spans ~= Span(cast(int) p.lines.length, col0, col1, argv, itemText, choiceKey, uri);
    p.lines ~= visible;
    p.raw ~= raw;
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
            return capitalizeWord(n);
    }
    return capitalizeWord(name);
}

private string capitalizeWord(string s) @safe pure
{
    if (!s.length)
        return s;
    if (s[0] >= 'a' && s[0] <= 'z')
        return cast(char)(s[0] - 'a' + 'A') ~ s[1 .. $];
    return s;
}

private string disambiguation(string language, LocaleRow[] vars, UiStrings ui)
{
    string msg = "error: '" ~ language ~ ui.regionalVariants;
    foreach (row; vars)
        msg ~= "\n  " ~ row.canonical ~ " : " ~ row.hyphenless;
    msg ~= "\n" ~ ui.seeLangHelp;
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
            best = capitalizeWord(name);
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
    assert(root.picks[0] == "Africa");
    assert(root.picks[1] == "Americas");

    // English root: icons + canonical names, NO redundant duplicate.
    auto painted = renderLang(root, cat, "en-US", true, true, "tok42", 7);
    assert(painted.lines[0].indexOf("Active language:") >= 0);
    assert(painted.lines[0].indexOf("en-US") > 0);
    bool sawAfrica;
    bool sawTokLink;
    foreach (i, line; painted.lines)
    {
        if (line.indexOf("Africa") >= 0)
        {
            sawAfrica = true;
            assert(line.indexOf("\U0001F30D") >= 0);
        }
        if (painted.raw[i].indexOf("sos-lang:s=tok42&m=7&cmd=Africa") >= 0)
            sawTokLink = true;
    }
    assert(sawAfrica && sawTokLink);
    assert(painted.spans[0].argv == ["lang", "Africa"]);
    assert(painted.spans[0].choiceKey == "Africa");
    assert(painted.spans[0].col0 == 3); // 2-col gutter preserved

    // Chinese root: bilingual (escape-proof English + native script!).
    auto paintedZh = renderLang(root, cat, "zh-CN", true, true, "tok42", 8);
    assert(paintedZh.lines[0].indexOf("当前语言") >= 0);
    bool sawZhBilingual;
    foreach (line; paintedZh.lines)
        if (line.indexOf("Americas") >= 0 && line.indexOf("美洲") >= 0)
            sawZhBilingual = true;
    assert(sawZhBilingual);

    // Spanish root: bilingual `Americas` + `Américas`.
    auto paintedEs = renderLang(root, cat, "es-MX", true, true);
    assert(paintedEs.lines[0].indexOf("Idioma activo:") >= 0);
    bool sawEsBilingual;
    foreach (line; paintedEs.lines)
        if (line.indexOf("Americas") >= 0 && line.indexOf("Américas") >= 0)
            sawEsBilingual = true;
    assert(sawEsBilingual);

    // Clicking or typing localized region names resolves cleanly.
    auto esAm = planLang(["Américas"], cat, null, "es-MX");
    assert(esAm.kind == LangKind.region && esAm.region == "Americas");
    auto zhAm = planLang(["美洲"], cat, null, "zh-CN");
    assert(zhAm.kind == LangKind.region && zhAm.region == "Americas");

    // Asia rows show endonym + English name.
    auto asia = planLang(["asia"], cat, null, "en-US");
    auto asiaPainted = renderLang(asia, cat, "en-US", true, true, "tok42", 9);
    assert(asiaPainted.lines[0].indexOf("\U0001F30F Asia") >= 0);
    assert(asiaPainted.lines[1].indexOf("中文（简体）") >= 0);
    assert(asiaPainted.lines[1].indexOf("Chinese (Simplified)") >= 0);
    assert(asiaPainted.spans[0].choiceKey == "zh-Hans");
    assert(asiaPainted.spans[0].uri == "sos-lang:s=tok42&m=9&cmd=zh-Hans");

    // Switching to es-MX confirms in Spanish.
    auto switchedEs = renderLang(planLang(["es-MX"], cat, null), cat, "en-US", true, false);
    assert(switchedEs.lines[0].indexOf("Idioma cambiado a:") >= 0);

    // ConHost fallback omits emoji icons.
    auto plain = renderLang(root, cat, "en-US", false, false);
    assert(plain.raw[0] == plain.lines[0]);
    assert(plain.lines[0].indexOf("[en-US]") > 0);
    assert(plain.lines[2].indexOf("\U0001F30D") < 0);

    // Standard error & disambiguation checks.
    auto one = planLang(["1"], cat, root.picks);
    assert(one.kind == LangKind.region && one.region == "Africa");
    auto none = planLang(["1"], cat, null);
    assert(none.kind == LangKind.usageError && none.status == 2);
    auto zh = planLang(["zh"], cat, null);
    assert(zh.kind == LangKind.usageError && zh.status == 2);
    auto near = planLang(["asi"], cat, null);
    assert(near.status == 2 && near.message.indexOf("did you mean: Asia") > 0);
    auto codeset = planLang(["en_US.UTF-8"], cat, null);
    assert(codeset.status == 2 && codeset.message.indexOf("codeset") > 0);
    auto two = planLang(["africa", "asia"], cat, null);
    assert(two.status == 2 && two.message.indexOf("unexpected argument 'asia'") > 0);
    auto missing = planLang(["fr-CA"], cat, null);
    assert(missing.status == 1 && missing.message.indexOf("no language pack") > 0);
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
            LocaleRow("es-MX", "Americas", "Spanish (Mexico)", "español (México)", "esmx", "es_mx"),
            LocaleRow("sw-KE", "Africa", "Swahili (Kenya)", "Kiswahili", "swke", "sw_ke"),
            LocaleRow("zh-Hans", "Asia", "Chinese (Simplified)", "中文（简体）", "zhhans", "zh_hans"),
            LocaleRow("zh-Hant", "Asia", "Chinese (Traditional)", "中文（繁體）", "zhhant", "zh_hant"),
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
