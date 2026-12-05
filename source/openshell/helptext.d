module openshell.helptext;

/// Help text lives in help/*.sdl. This module only parses and prints it.
/// Namespace-form modes follow CH-27. The compatibility section is the CH-28 page.
/// `?:` is accepted for this release and warns on stderr.
/// Glued `?i` warns too; that warning is provisional (the standard marks it PROPOSED).

enum HelpMode
{
    text,
    interact,
    json,
}

struct HelpRequest
{
    bool isHelp;
    HelpMode mode;
    string outputLang;
    string warning;
    string error;
    string[] rest;
    int status;
}

struct HelpDoc
{
    string command;
    string summary;
    string description;

    static struct Section
    {
        string id;
        string title;
        string[] lines;
    }

    Section[] sections;
}

HelpRequest parseHelp(string[] args)
{
    HelpRequest req;
    bool sawMode;
    size_t i;
    while (i < args.length)
    {
        auto a = args[i];
        if (a.length >= 6 && a[0 .. 6] == "-lang=")
        {
            req.error = "open-shell: -lang takes the next word as its value (no '=')";
            req.status = 2;
            return req;
        }
        if (a == "-lang")
        {
            if (i + 1 >= args.length)
            {
                req.error = "open-shell: -lang needs a language code";
                req.status = 2;
                return req;
            }
            i++;
            req.outputLang = args[i];
            i++;
            continue;
        }
        if (a.length >= 3 && a[0 .. 3] == "-h/")
        {
            req.error = "open-shell: " ~ a
                ~ " is not a help mode. Git Bash rewrites a one-letter switch with '/'. Use -help/interact.";
            req.status = 2;
            return req;
        }
        if (a.length >= 2 && a[0 .. 2] == "--")
        {
            req.error = "open-shell: '" ~ a
                ~ "' uses a repeated dash, which is reserved. Use a single dash.";
            req.status = 2;
            return req;
        }
        if (a.length >= 2 && a[0 .. 2] == "?:")
        {
            if (sawMode)
                return doubleMode(req);
            applyColon(req, a);
            sawMode = true;
            req.isHelp = true;
            i++;
            continue;
        }
        if (a.length > 1 && a[0] == '?' )
        {
            if (sawMode)
                return doubleMode(req);
            // Provisional: glued ?i / ?json warn and map to the namespace form.
            req.isHelp = true;
            sawMode = true;
            auto key = a[1 .. $];
            HelpMode mode;
            string err;
            if (!modeOf(key, mode, err))
            {
                req.error = err;
                req.status = 2;
                return req;
            }
            req.mode = mode;
            req.warning = "warning: '" ~ a
                ~ "' is deprecated and will be removed in the next release\nuse: "
                ~ modeFlag(mode);
            i++;
            continue;
        }
        HelpMode mode;
        string err;
        if (a == "?" || a == "??" || a == "help" || a == "-help" || a == "-h")
        {
            if (sawMode)
                return doubleMode(req);
            req.isHelp = true;
            req.mode = HelpMode.text;
            sawMode = true;
            i++;
            continue;
        }
        if (isNamespaceHelp(a) && modeOf(keyOf(a), mode, err))
        {
            if (sawMode)
                return doubleMode(req);
            req.isHelp = true;
            req.mode = mode;
            sawMode = true;
            i++;
            continue;
        }
        if (isNamespaceHelp(a))
        {
            req.error = err.length ? err : unknownMode(keyOf(a));
            req.status = 2;
            return req;
        }
        if (a.length && a[0] == '-')
        {
            req.error = "open-shell: unknown option '" ~ a ~ "'";
            req.status = 2;
            return req;
        }
        req.rest ~= a;
        i++;
    }
    return req;
}

string renderHelp(HelpDoc doc, HelpMode mode)
{
    if (mode == HelpMode.json)
        return renderJson(doc);
    string r;
    if (mode == HelpMode.interact)
        r ~= "interact viewer is not shipped in this build. Showing text help.\n\n";
    r ~= doc.command ~ ": " ~ doc.summary ~ "\n";
    if (doc.description.length)
        r ~= "\n" ~ doc.description ~ "\n";
    foreach (s; doc.sections)
    {
        r ~= "\n" ~ s.title ~ "\n";
        foreach (line; s.lines)
            r ~= "  " ~ line ~ "\n";
    }
    return r;
}

HelpDoc parseHelpDoc(string src)
{
    import std.string : strip;

    HelpDoc doc;
    HelpDoc.Section* cur;
    foreach (raw; src.splitLines())
    {
        auto line = strip(raw);
        if (line.length == 0 || (line.length >= 2 && line[0 .. 2] == "//"))
            continue;
        if (line.length >= 8 && line[0 .. 8] == "command ")
        {
            doc.command = firstQuoted(line);
            continue;
        }
        if (line.length >= 8 && line[0 .. 8] == "summary ")
        {
            doc.summary = firstQuoted(line);
            continue;
        }
        if (line.length >= 12 && line[0 .. 12] == "description ")
        {
            doc.description = firstQuoted(line);
            continue;
        }
        if (line.length >= 8 && line[0 .. 8] == "section ")
        {
            doc.sections ~= HelpDoc.Section(firstQuoted(line));
            cur = &doc.sections[$ - 1];
            continue;
        }
        if (line.length >= 6 && line[0 .. 6] == "title ")
        {
            if (cur)
                cur.title = firstQuoted(line);
            continue;
        }
        if (line.length >= 5 && line[0 .. 5] == "line ")
        {
            if (cur)
                cur.lines ~= firstQuoted(line);
            continue;
        }
    }
    return doc;
}

HelpDoc shellHelpDoc()
{
    return parseHelpDoc(import("open-shell.sdl"));
}

HelpDoc langHelpDoc()
{
    return parseHelpDoc(import("lang.sdl"));
}

private HelpRequest doubleMode(HelpRequest req)
{
    req.error = "open-shell: only one help mode is allowed";
    req.status = 2;
    req.isHelp = true;
    return req;
}

private void applyColon(ref HelpRequest req, string token)
{
    auto suffix = token.length > 2 ? token[2 .. $] : "";
    string modeSpell;
    string lang;
    if (suffix.length)
    {
        import std.string : split;

        foreach (part; suffix.split(','))
        {
            HelpMode mode;
            string err;
            if (modeOf(part, mode, err))
            {
                req.mode = mode;
                modeSpell = modeFlag(mode);
            }
            else if (looksLikeLang(part))
            {
                lang = part;
                req.outputLang = part;
            }
        }
    }
    string use = "use: ";
    if (modeSpell.length && lang.length)
        use ~= modeSpell ~ " -lang " ~ lang;
    else if (modeSpell.length)
        use ~= modeSpell;
    else if (lang.length)
        use ~= "-help -lang " ~ lang;
    else
        use ~= "-help";
    req.warning = "warning: '" ~ token
        ~ "' is deprecated and will be removed in the next release\n" ~ use;
    req.mode = modeSpell.length ? req.mode : HelpMode.text;
}

private bool isNamespaceHelp(string a)
{
    import std.string : startsWith;

    return a.startsWith("help/") || a.startsWith("-help/");
}

private string keyOf(string a)
{
    import std.string : indexOf;

    auto i = a.indexOf('/');
    if (i < 0 || i + 1 >= a.length)
        return null;
    return a[i + 1 .. $];
}

private bool modeOf(string key, out HelpMode mode, out string err)
{
    import std.string : toLower;

    auto k = key.toLower;
    if (k == "i" || k == "interact")
    {
        mode = HelpMode.interact;
        return true;
    }
    if (k == "text")
    {
        mode = HelpMode.text;
        return true;
    }
    if (k == "json")
    {
        mode = HelpMode.json;
        return true;
    }
    err = unknownMode(key);
    return false;
}

private string modeFlag(HelpMode mode)
{
    final switch (mode)
    {
    case HelpMode.text:
        return "-help/text";
    case HelpMode.interact:
        return "-help/i";
    case HelpMode.json:
        return "-help/json";
    }
}

private string unknownMode(string key)
{
    import std.string : toLower;

    auto k = key.toLower;
    if (looksLikeLang(k))
        return "open-shell: unknown help mode '" ~ key ~ "'\nuse: -lang " ~ key;
    if (k.length && "interact".length > k.length && "interact"[0 .. k.length] == k)
        return "open-shell: unknown help mode '" ~ key ~ "'\nuse: -help/interact";
    return "open-shell: unknown help mode '" ~ key ~ "'";
}

private bool looksLikeLang(string key)
{
    import std.string : indexOf;

    if (key.length == 0)
        return false;
    if (key.indexOf('-') > 0 || key.indexOf('_') > 0)
        return true;
    if (key.length >= 2 && key.length <= 3)
    {
        foreach (char c; key)
        {
            if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')))
                return false;
        }
        return true;
    }
    return false;
}

private string firstQuoted(string line)
{
    import std.string : indexOf;

    auto q = line.indexOf('"');
    if (q < 0)
        return null;
    auto end = line.indexOf('"', q + 1);
    if (end < 0)
        return null;
    return line[q + 1 .. end];
}

private string renderJson(HelpDoc doc)
{
    string r = "{\"command\":\"" ~ esc(doc.command) ~ "\",\"summary\":\"" ~ esc(doc.summary)
        ~ "\",\"description\":\"" ~ esc(doc.description) ~ "\",\"sections\":[";
    foreach (i, s; doc.sections)
    {
        if (i)
            r ~= ",";
        r ~= "{\"id\":\"" ~ esc(s.id) ~ "\",\"title\":\"" ~ esc(s.title) ~ "\",\"lines\":[";
        foreach (j, line; s.lines)
        {
            if (j)
                r ~= ",";
            r ~= "\"" ~ esc(line) ~ "\"";
        }
        r ~= "]}";
    }
    r ~= "]}\n";
    return r;
}

private string esc(string s)
{
    string r;
    foreach (char c; s)
    {
        if (c == '\\' || c == '"')
            r ~= '\\';
        if (c == '\n')
            r ~= "\\n";
        else
            r ~= c;
    }
    return r;
}

private string[] splitLines(string s)
{
    import std.string : lineSplitter;

    string[] rows;
    foreach (line; lineSplitter(s))
        rows ~= line;
    return rows;
}

unittest
{
    auto h = parseHelp(["-help/interact"]);
    assert(h.isHelp && h.mode == HelpMode.interact && h.error is null);

    h = parseHelp(["?:i"]);
    assert(h.isHelp && h.mode == HelpMode.interact);
    assert(h.warning.length);
    import std.string : indexOf;

    assert(h.warning.indexOf("use: -help/i") > 0);
    assert(h.warning.indexOf("deprecated") > 0);

    h = parseHelp(["?:de,i"]);
    assert(h.outputLang == "de");
    assert(h.mode == HelpMode.interact);
    assert(h.warning.indexOf("use: -help/i -lang de") > 0);

    h = parseHelp(["?:de"]);
    assert(h.warning.indexOf("use: -help -lang de") > 0);

    h = parseHelp(["-help/de"]);
    assert(h.status == 2);
    assert(h.error.indexOf("-lang de") > 0);

    h = parseHelp(["-help/i", "-help/json"]);
    assert(h.status == 2);

    h = parseHelp(["-lang=de"]);
    assert(h.status == 2);

    h = parseHelp(["--help"]);
    assert(h.status == 2);

    h = parseHelp(["-h/i"]);
    assert(h.status == 2);

    h = parseHelp(["?i"]);
    assert(h.isHelp && h.mode == HelpMode.interact);
    assert(h.warning.indexOf("use: -help/i") > 0);

    auto doc = parseHelpDoc(q{
command "lang" {
  summary "Switch the input language."
  description "English names always work."
  section "start" {
    title "Switch or list"
    line "lang africa"
  }
}
});
    assert(doc.command == "lang");
    assert(doc.sections.length == 1);
    assert(doc.sections[0].lines == ["lang africa"]);
    auto text = renderHelp(doc, HelpMode.text);
    assert(text.indexOf("Switch or list") > 0);
    auto js = renderHelp(doc, HelpMode.json);
    assert(js[0] == '{');
}
