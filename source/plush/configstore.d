module plush.configstore;

/// User config for the input language. This file is outside the repo.
/// Windows: %APPDATA%\plush\config.sdl
/// POSIX: $XDG_CONFIG_HOME/plush/config.sdl or ~/.config/plush/config.sdl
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
        migrateLegacyConfig(buildPath(legacyConfigDir(), "config.sdl"), c.path);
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
    return "// Plus Shell user config. Provisional.\ninput-lang \"" ~ inputLang ~ "\"\n";
}

string configDir()
{
    return configDirNamed("plush");
}

/// The folder releases up to v0.2.1 used, when the program was named `open-shell`.
string legacyConfigDir()
{
    return configDirNamed("open-shell");
}

private string configDirNamed(string name)
{
    import std.path : buildPath;
    import std.process : environment;

    version (Windows)
    {
        auto base = environment.get("APPDATA", ".");
        return buildPath(base, name);
    }
    else
    {
        auto xdg = environment.get("XDG_CONFIG_HOME");
        if (xdg.length == 0)
            xdg = buildPath(environment.get("HOME", "."), ".config");
        return buildPath(xdg, name);
    }
}

/// One-time migration from the `open-shell` config. Copies `oldPath` to
/// `newPath` only when `newPath` does not exist and `oldPath` does. The old
/// file is left in place, so an older release keeps working. Returns true
/// when a file was copied. Never throws; a failed copy just means no migration.
bool migrateLegacyConfig(string oldPath, string newPath)
{
    import std.file : copy, exists, mkdirRecurse;
    import std.path : dirName;

    try
    {
        if (exists(newPath) || !exists(oldPath))
            return false;
        mkdirRecurse(dirName(newPath));
        copy(oldPath, newPath);
        return true;
    }
    catch (Exception)
    {
        return false;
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

unittest
{
    import std.file : exists, mkdirRecurse, readText, rmdirRecurse, tempDir, write;
    import std.path : buildPath;
    import std.conv : to;
    import std.process : thisProcessID;

    auto root = buildPath(tempDir(), "plush-config-migration-" ~ thisProcessID.to!string);
    if (exists(root))
        rmdirRecurse(root);
    scope (exit)
    {
        if (exists(root))
            rmdirRecurse(root);
    }
    auto oldPath = buildPath(root, "open-shell", "config.sdl");
    auto newPath = buildPath(root, "plush", "config.sdl");

    // No old file: nothing happens.
    assert(!migrateLegacyConfig(oldPath, newPath));
    assert(!exists(newPath));

    // Old file, no new file: copied once, old file kept.
    mkdirRecurse(buildPath(root, "open-shell"));
    write(oldPath, "input-lang \"es-MX\"\n");
    assert(migrateLegacyConfig(oldPath, newPath));
    assert(readText(newPath) == "input-lang \"es-MX\"\n");
    assert(exists(oldPath));

    // A later choice in the new file is never overwritten.
    write(newPath, "input-lang \"de\"\n");
    assert(!migrateLegacyConfig(oldPath, newPath));
    assert(readText(newPath) == "input-lang \"de\"\n");
}
