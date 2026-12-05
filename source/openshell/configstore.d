module openshell.configstore;

/// User config for the input language. This file is outside the repo.
/// Windows: %APPDATA%\open-shell\config.sdl
/// POSIX: $XDG_CONFIG_HOME/open-shell/config.sdl or ~/.config/open-shell/config.sdl
/// Provisional keys: `input-lang` only.

struct UserConfig
{
    string path;
    string inputLang;

    static UserConfig loadDefault()
    {
        import std.file : exists, readText;
        import std.path : buildPath;

        UserConfig c;
        c.path = buildPath(configDir(), "config.sdl");
        if (exists(c.path))
        {
            try
                c.inputLang = parseConfig(readText(c.path)).inputLang;
            catch (Exception)
            {
            }
        }
        return c;
    }

    void save() const
    {
        import std.file : mkdirRecurse, write;
        import std.path : dirName;

        mkdirRecurse(dirName(path));
        write(path, serializeConfig(inputLang));
    }
}

UserConfig parseConfig(string src) @safe pure
{
    import std.string : strip;

    UserConfig c;
    foreach (raw; src.splitLines())
    {
        auto line = strip(raw);
        if (line.length == 0 || (line.length >= 2 && line[0 .. 2] == "//"))
            continue;
        if (line.length >= 10 && line[0 .. 10] == "input-lang")
            c.inputLang = quoted(line);
    }
    return c;
}

string serializeConfig(string inputLang) @safe pure
{
    return "// Open Shell user config. Provisional.\ninput-lang \"" ~ inputLang ~ "\"\n";
}

string configDir()
{
    import std.path : buildPath;
    import std.process : environment;

    version (Windows)
    {
        auto base = environment.get("APPDATA", ".");
        return buildPath(base, "open-shell");
    }
    else
    {
        auto xdg = environment.get("XDG_CONFIG_HOME");
        if (xdg.length == 0)
            xdg = buildPath(environment.get("HOME", "."), ".config");
        return buildPath(xdg, "open-shell");
    }
}

string osLocaleName()
{
    version (Windows)
    {
        import std.conv : to;

        wchar[85] buf;
        auto n = GetUserDefaultLocaleName(buf.ptr, cast(int) buf.length);
        if (n <= 1)
            return "en";
        return to!string(buf[0 .. n - 1]);
    }
    else
    {
        import std.process : environment;

        auto s = environment.get("LC_ALL");
        if (s.length == 0)
            s = environment.get("LC_MESSAGES");
        if (s.length == 0)
            s = environment.get("LANG", "en");
        return s;
    }
}

private string[] splitLines(string s) @safe pure
{
    import std.string : lineSplitter;

    string[] rows;
    foreach (line; lineSplitter(s))
        rows ~= line;
    return rows;
}

version (Windows)
{
    extern (Windows) int GetUserDefaultLocaleName(wchar* name, int cch);
}

private string quoted(string line) @safe pure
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

unittest
{
    auto c = parseConfig("// note\ninput-lang \"es-MX\"\n");
    assert(c.inputLang == "es-MX");
    auto again = parseConfig(serializeConfig("en"));
    assert(again.inputLang == "en");
}
