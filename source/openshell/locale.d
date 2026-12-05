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
}

/// Builtin command names. The langcodes collision check must reject a
/// shipped locale whose hyphenless form equals one of these.
enum string[] builtinNames = ["lang", "L", "exit", "help"];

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
    assert(builtinNames.length == 4);
}
