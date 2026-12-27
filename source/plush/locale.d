module plush.locale;

/// One shipped locale. The live table comes from the `langcodes` package.
struct LocaleRow
{
    string canonical;
    string region;
    string english;
    string endonym;
    string hyphenless;
    string underscore;
}

/// Catalog the `lang` command reads. Tests supply a fixture; the process
/// uses `LangcodesCatalog`.
interface LocaleCatalog
{
    string canonicalOf(string input);
    LocaleRow[] variantsOf(string language);
    LocaleRow[] inRegion(string region);
    string[] regionNames();
    string mappingLine(string canonical);
    LocaleRow[] all();

    /// True when `input` is a registered tag that this catalog can name
    /// even if no pack for it is installed. The live table installs every
    /// tag it knows, so this matches a successful `canonicalOf` there.
    bool registeredCode(string input);
}

struct OutputChoice
{
    string code;
    string notice;
}

private string defaultLocaleCode(LocaleCatalog cat)
{
    if (cat !is null)
    {
        auto us = cat.canonicalOf("en-US");
        if (us.length)
            return us;
        auto en = cat.canonicalOf("en");
        if (en.length)
            return en;
    }
    return "en-US";
}

private bool isUnsetOsLocale(string tidy) @safe pure
{
    import std.string : toLower;

    auto low = tidy.toLower();
    return low.length == 0 || low == "c" || low == "posix";
}

/// `-lang`, else the OS locale, else `en-US`. A missing regional tag
/// falls back to the language, then to `en-US`. The notice is empty when
/// the requested tag was installed.
OutputChoice chooseOutputLang(LocaleCatalog cat, string explicitLang, string osName)
{
    import std.string : replace;

    bool explicit = explicitLang.length > 0;
    string requested = explicit ? explicitLang : tidyOsLocale(osName);
    if (!explicit && isUnsetOsLocale(requested))
        requested = "en-US";
    auto exact = cat.canonicalOf(requested);
    if (exact.length)
        return OutputChoice(exact, null);
    auto dashed = requested.replace("_", "-");
    exact = cat.canonicalOf(dashed);
    if (exact.length)
        return OutputChoice(exact, null);
    auto primary = primaryLanguage(dashed);
    if (primary.length && primary != dashed && primary != requested)
    {
        auto via = cat.canonicalOf(primary);
        if (via.length)
        {
            string notice;
            if (explicit)
                notice = "plush: output language '" ~ explicitLang ~ "' is not installed; using "
                    ~ via ~ ".";
            return OutputChoice(via, notice);
        }
    }
    auto fb = defaultLocaleCode(cat);
    string notice;
    if (explicit)
        notice = "plush: output language '" ~ explicitLang ~ "' is not installed; using " ~ fb ~ ".";
    return OutputChoice(fb, notice);
}

/// Poll-first startup locale resolver: explicit `-lang` wins, otherwise the
/// live OS locale is always polled and matched, falling back to `en-US`.
/// Does NOT let a stale saved config override the current OS locale.
string resolveStartupLocale(LocaleCatalog cat, string explicitLang, string osName)
{
    import std.string : replace;

    if (explicitLang.length)
        return chooseOutputLang(cat, explicitLang, osName).code;
    auto os = tidyOsLocale(osName);
    if (!isUnsetOsLocale(os))
    {
        auto c = cat.canonicalOf(os);
        if (c.length)
            return c;
        auto dashed = os.replace("_", "-");
        c = cat.canonicalOf(dashed);
        if (c.length)
            return c;
        auto lang = primaryLanguage(dashed);
        auto vars = cat.variantsOf(lang);
        if (vars.length == 1)
            return vars[0].canonical;
        auto bare = cat.canonicalOf(lang);
        if (bare.length)
            return bare;
    }
    return defaultLocaleCode(cat);
}

/// Builtin command names. The langcodes collision check must reject a
/// shipped locale whose hyphenless form equals one of these.
enum string[] builtinNames = [
    "lang", "L", "exit", "help", "and", "or", "not",
    "africa", "americas", "asia", "europe", "oceania", "other", "global"
];

string primaryLanguage(string canonical) @safe pure
{
    import std.string : indexOf;

    auto i = canonical.indexOf('-');
    if (i < 0)
        return canonical;
    return canonical[0 .. i];
}

string tidyOsLocale(string raw) @safe pure
{
    import std.string : indexOf, strip;

    auto s = raw.strip();
    auto dot = s.indexOf('.');
    if (dot >= 0)
        s = s[0 .. dot];
    auto at = s.indexOf('@');
    if (at >= 0)
        s = s[0 .. at];
    return s;
}

/// Saved choice, else the OS locale, else `en-US`. Kept for callers that
/// explicitly want saved-config precedence; startup uses `resolveStartupLocale`.
string resolveInitial(LocaleCatalog cat, string configured, string osName)
{
    import std.string : replace;

    if (configured.length)
    {
        auto c = cat.canonicalOf(configured);
        if (c.length)
            return c;
    }
    auto os = tidyOsLocale(osName);
    if (!isUnsetOsLocale(os))
    {
        auto c = cat.canonicalOf(os);
        if (c.length)
            return c;
        auto dashed = os.replace("_", "-");
        c = cat.canonicalOf(dashed);
        if (c.length)
            return c;
        auto lang = primaryLanguage(dashed);
        auto vars = cat.variantsOf(lang);
        if (vars.length == 1)
            return vars[0].canonical;
        auto bare = cat.canonicalOf(lang);
        if (bare.length)
            return bare;
    }
    return defaultLocaleCode(cat);
}

/// Regions that currently have at least one locale, in catalog order.
string[] listedRegions(LocaleCatalog cat)
{
    string[] r;
    foreach (name; cat.regionNames())
    {
        if (cat.inRegion(name).length)
            r ~= name;
    }
    return r;
}

unittest
{
    assert(primaryLanguage("en-US") == "en");
    assert(primaryLanguage("zh-Hant") == "zh");
    assert(primaryLanguage("en") == "en");
    assert(tidyOsLocale("en_US.UTF-8") == "en_US");
    assert(tidyOsLocale("fr_FR@euro") == "fr_FR");
    assert(builtinNames.length >= 4);

    static class Stub : LocaleCatalog
    {
        override string canonicalOf(string input)
        {
            if (input == "en" || input == "en-US" || input == "en_us" || input == "enus")
                return "en-US";
            if (input == "es-MX")
                return "es-MX";
            if (input == "de")
                return "de";
            return null;
        }

        override LocaleRow[] variantsOf(string)
        {
            return null;
        }

        override LocaleRow[] inRegion(string)
        {
            return null;
        }

        override string[] regionNames()
        {
            return null;
        }

        override string mappingLine(string)
        {
            return null;
        }

        override LocaleRow[] all()
        {
            return null;
        }

        override bool registeredCode(string input)
        {
            return canonicalOf(input).length > 0;
        }
    }

    auto stub = new Stub();
    auto us = chooseOutputLang(stub, "enus", "");
    assert(us.code == "en-US" && us.notice.length == 0);
    auto missing = chooseOutputLang(stub, "fr-CA", "");
    assert(missing.code == "en-US" && missing.notice.length);
    auto os = chooseOutputLang(stub, null, "en_US.UTF-8");
    assert(os.code == "en-US" && os.notice.length == 0);
    auto posixC = chooseOutputLang(stub, null, "C.UTF-8");
    assert(posixC.code == "en-US" && posixC.notice.length == 0);

    // Startup always polls OS locale over stale config.
    assert(resolveStartupLocale(stub, null, "en-US") == "en-US");
    assert(resolveStartupLocale(stub, null, "es-MX") == "es-MX");
    assert(resolveStartupLocale(stub, null, "POSIX") == "en-US");
    assert(resolveStartupLocale(stub, "de", "es-MX") == "de");
}
