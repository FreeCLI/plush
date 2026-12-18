module plush.packs;

/// One input pack maps localized words to canonical English tokens.
/// Words that are not in the pack pass through, so English always works.
/// Input pack (KDL): `pack "es" { word "salir" token="exit" }`.

struct Pack
{
    string id;
    string[string] toCanonical;

    string mapWord(string word) const
    {
        if (auto p = word in toCanonical)
            return *p;
        return word;
    }

    string[] mapLine(string[] words) const
    {
        auto r = words.dup;
        foreach (ref w; r)
            w = mapWord(w);
        return r;
    }
}

struct PackSet
{
    Pack[string] byLang;

    Pack forLanguage(string canonical)
    {
        import plush.locale : primaryLanguage;

        auto id = primaryLanguage(canonical);
        if (auto p = id in byLang)
            return *p;
        if (auto p = "en" in byLang)
            return *p;
        return Pack("en");
    }
}

Pack parsePack(string src)
{
    import kdl : parseKdl, KdlValueKind;

    Pack pack;
    auto doc = parseKdl(src);
    foreach (ref node; doc.nodes)
    {
        if (node.name != "pack")
            continue;
        if (node.arguments.length && node.arguments[0].kind == KdlValueKind.string_)
            pack.id = node.arguments[0].asString;
        foreach (ref child; node.children)
        {
            if (child.name != "word")
                continue;
            string word;
            string token;
            if (child.arguments.length && child.arguments[0].kind == KdlValueKind.string_)
                word = child.arguments[0].asString;
            if (auto tp = child.property("token"))
            {
                if (tp.value.kind == KdlValueKind.string_)
                    token = tp.value.asString;
            }
            if (word.length && token.length)
                pack.toCanonical[word] = token;
        }
    }
    return pack;
}

PackSet loadPacks()
{
    PackSet set_;
    auto en = parsePack(enPackText);
    auto es = parsePack(esPackText);
    overlayFromExeDir(en, "en.kdl");
    overlayFromExeDir(es, "es.kdl");
    if (en.id.length == 0)
        en.id = "en";
    if (es.id.length == 0)
        es.id = "es";
    set_.byLang[en.id] = en;
    set_.byLang[es.id] = es;
    return set_;
}

private void overlayFromExeDir(ref Pack pack, string fileName)
{
    import std.file : exists, readText;
    import std.path : buildPath, dirName;
    import std.file : thisExePath;

    string dir;
    try
        dir = dirName(thisExePath());
    catch (Exception)
        return;
    auto path = buildPath(dir, "packs", fileName);
    if (!exists(path))
        return;
    try
    {
        auto over = parsePack(readText(path));
        if (over.id.length)
            pack.id = over.id;
        foreach (k, v; over.toCanonical)
            pack.toCanonical[k] = v;
    }
    catch (Exception)
    {
    }
}

enum enPackText = import("en.kdl");
enum esPackText = import("es.kdl");

unittest
{
    auto es = parsePack(q{
pack "es" {
  word "idioma" token="lang"
  word "salir" token="exit"
  word "ayuda" token="help"
}
});
    assert(es.id == "es");
    assert(es.mapWord("salir") == "exit");
    assert(es.mapWord("exit") == "exit");
    assert(es.mapLine(["idioma", "africa"]) == ["lang", "africa"]);

    auto en = parsePack("pack \"en\" {\n}\n");
    assert(en.mapWord("lang") == "lang");

    PackSet set_;
    set_.byLang["en"] = en;
    set_.byLang["es"] = es;
    assert(set_.forLanguage("es-MX").mapWord("ayuda") == "help");
    assert(set_.forLanguage("fr-FR").mapWord("help") == "help");
}
