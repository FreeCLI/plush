module openshell.packs;

/// One input pack maps localized words to canonical English tokens.
/// Words that are not in the pack pass through, so English always works.
/// Provisional SDL: `pack "es" { word "salir" token "exit" }`.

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
        import openshell.locale : primaryLanguage;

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
    import std.string : strip;

    Pack pack;
    foreach (raw; src.splitLines())
    {
        auto line = strip(raw);
        if (line.length == 0 || (line.length >= 2 && line[0 .. 2] == "//"))
            continue;
        if (startsWithToken(line, "pack"))
        {
            pack.id = quotedAfter(line, "pack");
            continue;
        }
        if (startsWithToken(line, "word"))
        {
            auto word = quotedAfter(line, "word");
            auto token = quotedAfter(line, "token");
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
    overlayFromExeDir(en, "en.sdl");
    overlayFromExeDir(es, "es.sdl");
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

enum enPackText = import("en.sdl");
enum esPackText = import("es.sdl");

private string[] splitLines(string s) @safe pure
{
    import std.string : lineSplitter;

    string[] rows;
    foreach (line; lineSplitter(s))
        rows ~= line;
    return rows;
}

private bool startsWithToken(string line, string token) @safe pure
{
    import std.string : startsWith;

    return line == token || line.startsWith(token ~ " ");
}

private string quotedAfter(string line, string key) @safe pure
{
    import std.string : indexOf;

    auto at = line.indexOf(key);
    if (at < 0)
        return null;
    auto q = line.indexOf('"', at + key.length);
    if (q < 0)
        return null;
    auto end = line.indexOf('"', q + 1);
    if (end < 0)
        return null;
    return line[q + 1 .. end];
}

unittest
{
    auto es = parsePack(q{
pack "es" {
  word "idioma" token "lang"
  word "salir" token "exit"
  word "ayuda" token "help"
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
