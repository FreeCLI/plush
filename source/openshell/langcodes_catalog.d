module openshell.langcodes_catalog;

import langcodes : Region, Tag;
import openshell.locale;

/// Live catalog over `langcodes`. The collision unittest is the build check
/// for shipped locales against open-shell's builtin names.

class LangcodesCatalog : LocaleCatalog
{
    override string canonicalOf(string input)
    {
        import langcodes : canonical;

        return canonical(input).idup;
    }

    override LocaleRow[] variantsOf(string language)
    {
        import langcodes : variantsOf;

        LocaleRow[] rows;
        foreach (t; variantsOf(language))
            rows ~= fromTag(t);
        return rows;
    }

    override LocaleRow[] inRegion(string region)
    {
        import langcodes : lcInRegion = inRegion;

        LocaleRow[] rows;
        foreach (t; lcInRegion(region))
            rows ~= fromTag(t);
        return rows;
    }

    override string[] regionNames()
    {
        import langcodes : regions;

        string[] names;
        foreach (name; regions())
            names ~= name;
        return names;
    }

    override string mappingLine(string canonical)
    {
        import langcodes : mappingLine;

        auto line = mappingLine(canonical);
        if (!line.ok)
            return null;
        return line.text.idup;
    }

    override LocaleRow[] all()
    {
        import langcodes : allTags;

        LocaleRow[] rows;
        foreach (t; allTags())
            rows ~= fromTag(t);
        return rows;
    }

    override bool registeredCode(string input)
    {
        return canonicalOf(input).length > 0;
    }
}

private LocaleRow fromTag(Tag t)
{
    import std.string : replace, toLower;

    auto canon = t.canonical;
    return LocaleRow(
        canon,
        regionLabel(t.region),
        t.english,
        t.endonym,
        canon.toLower.replace("-", ""),
        canon.toLower.replace("-", "_"),
    );
}

private string regionLabel(Region region)
{
    final switch (region)
    {
    case Region.africa:
        return "Africa";
    case Region.americas:
        return "Americas";
    case Region.asia:
        return "Asia";
    case Region.europe:
        return "Europe";
    case Region.oceania:
        return "Oceania";
    case Region.other:
        return "Other";
    }
}

unittest
{
    import langcodes : canonical, checkCollisions, inRegion, mappingLine, variantsOf;

    assert(canonical("en-US") == "en-US");
    assert(canonical("en_us") == "en-US");
    assert(canonical("EN_US") == "en-US");
    assert(canonical("enus") == "en-US");
    assert(inRegion("africa").length > 0);
    assert(variantsOf("en").length > 1);
    auto line = mappingLine("en-US");
    assert(line.ok);
    assert(line.text == "en-US : enus / en_us");
    assert(checkCollisions(builtinNames).length == 0);
}
