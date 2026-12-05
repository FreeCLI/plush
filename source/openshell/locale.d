module openshell.locale;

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

/// `-lang`, else the OS locale, else English. A missing regional tag
/// falls back to the language, then to English. The notice is empty when
/// the requested tag was installed.
OutputChoice chooseOutputLang(LocaleCatalog cat, string explicitLang, string osName)
{
    bool explicit = explicitLang.length > 0;
    string requested = explicit ? explicitLang : tidyOsLocale(osName);
    if (requested.length == 0)
        requested = "en";
    auto exact = cat.canonicalOf(requested);
    if (exact.length)
        return OutputChoice(exact, null);
    import std.string : replace;

    auto dashed = requested.replace("_", "-");
    auto primary = primaryLanguage(dashed);
    if (primary.length && primary != dashed && primary != requested)
    {
        auto via = cat.canonicalOf(primary);
        if (via.length)
        {
            string notice;
            if (explicit)
                notice = "open-shell: output language '" ~ explicitLang ~ "' is not installed; using "
                    ~ via ~ ".";
            return OutputChoice(via, notice);
        }
    }
    auto en = cat.canonicalOf("en");
    if (en.length == 0)
        en = "en";
    string notice;
    if (explicit)
        notice = "open-shell: output language '" ~ explicitLang ~ "' is not installed; using " ~ en ~ ".";
    return OutputChoice(en, notice);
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
    import std.string : indexOf;

    auto s = raw;
    auto dot = s.indexOf('.');
    if (dot >= 0)
        s = s[0 .. dot];
    auto at = s.indexOf('@');
    if (at >= 0)
        s = s[0 .. at];
    return s;
}

/// Saved choice, else the OS locale, else `en`. A bare language is used when
/// the OS region is not shipped. Several regions are not guessed.
string resolveInitial(LocaleCatalog cat, string configured, string osName)
{
    if (configured.length)
    {
        auto c = cat.canonicalOf(configured);
        if (c.length)
            return c;
    }
    auto os = tidyOsLocale(osName);
    if (os.length)
    {
        auto c = cat.canonicalOf(os);
        if (c.length)
            return c;
        import std.string : replace;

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
    auto en = cat.canonicalOf("en");
    if (en.length)
        return en;
    return "en";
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
}
