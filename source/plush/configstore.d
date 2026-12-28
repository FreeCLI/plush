module plush.configstore;

/// User config for the input language. This file is outside the repo.
/// Windows: %APPDATA%\plush\config.kdl
/// POSIX: $XDG_CONFIG_HOME/plush/config.kdl or ~/.config/plush/config.kdl
/// Provisional keys: `input-lang`, `clicks`.

struct UserConfig
{
    string path;
    string inputLang;
    bool clicksEnabled = true;

    static UserConfig loadDefault()
    {
        import std.file : exists, readText;
        import std.path : buildPath;

        UserConfig c;
        c.path = buildPath(configDir(), "config.kdl");
        migrateLegacyConfig(buildPath(configDir(), "config.sdl"), c.path);
        migrateLegacyConfig(buildPath(legacyConfigDir(), "config.sdl"), c.path);
        if (exists(c.path))
        {
            try
            {
                auto parsed = parseConfig(readText(c.path));
                c.inputLang = parsed.inputLang;
                c.clicksEnabled = parsed.clicksEnabled;
            }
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
        write(path, serializeConfig(inputLang, clicksEnabled));
    }
}

UserConfig parseConfig(string src)
{
    import std.string : strip, toLower;
    import kdl : parseKdl, KdlValueKind;

    UserConfig c;
    auto doc = parseKdl(src);
    foreach (ref node; doc.nodes)
    {
        if (node.name == "input-lang" && node.arguments.length
            && node.arguments[0].kind == KdlValueKind.string_)
        {
            c.inputLang = node.arguments[0].asString;
        }
        else if (node.name == "clicks" && node.arguments.length)
        {
            if (node.arguments[0].kind == KdlValueKind.bool_)
                c.clicksEnabled = node.arguments[0].asBool;
            else if (node.arguments[0].kind == KdlValueKind.string_)
            {
                auto low = node.arguments[0].asString.strip().toLower();
                if (low == "off" || low == "false" || low == "0" || low == "no")
                    c.clicksEnabled = false;
                else if (low == "on" || low == "true" || low == "1" || low == "yes")
                    c.clicksEnabled = true;
            }
        }
    }
    return c;
}

string serializeConfig(string inputLang, bool clicksEnabled = true) @safe pure
{
    return "// Plush Shell user config. Provisional.\n"
        ~ "input-lang \"" ~ inputLang ~ "\"\n"
        ~ "clicks " ~ (clicksEnabled ? "#true" : "#false") ~ "\n";
}

/// Precedence: `--no-mouse` > `PLUSH_CLICKS` env var > `config.kdl`.
bool resolveStartupClicks(bool configClicks, bool noMouseFlag, string envValue) @safe pure
{
    import std.string : strip, toLower;

    if (noMouseFlag)
        return false;
    auto low = envValue.strip().toLower();
    if (low == "0" || low == "false" || low == "off" || low == "no")
        return false;
    if (low == "1" || low == "true" || low == "on" || low == "yes")
        return true;
    return configClicks;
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

version (Windows)
{
    extern (Windows) int GetUserDefaultLocaleName(wchar* name, int cch);
}

unittest
{
    auto c = parseConfig("// note\ninput-lang \"es-MX\"\n");
    assert(c.inputLang == "es-MX" && c.clicksEnabled);
    auto off = parseConfig("input-lang \"en-US\"\nclicks #false\n");
    assert(off.inputLang == "en-US" && !off.clicksEnabled);
    auto strOff = parseConfig("clicks \"off\"\n");
    assert(!strOff.clicksEnabled);
    auto again = parseConfig(serializeConfig("en", false));
    assert(again.inputLang == "en" && !again.clicksEnabled);
    auto againOn = parseConfig(serializeConfig("de", true));
    assert(againOn.inputLang == "de" && againOn.clicksEnabled);

    assert(!resolveStartupClicks(true, true, "1"));
    assert(!resolveStartupClicks(true, false, "0"));
    assert(!resolveStartupClicks(true, false, "off"));
    assert(resolveStartupClicks(false, false, "on"));
    assert(!resolveStartupClicks(false, false, ""));
    assert(resolveStartupClicks(true, false, ""));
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
    auto newPath = buildPath(root, "plush", "config.kdl");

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
