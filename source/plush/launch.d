module plush.launch;

import prohelp.intercept : classifyHelpArgs;

struct Launch
{
    bool repl_ = true;
    bool versionOnly;
    bool help;
    bool noMouse;
    string[] helpArgs;
    string deprecation;
    string syntaxMode = "frontier";
    string syntaxWarning;
    string outputLang;
    string error;
}

Launch parseLaunch(string[] rawArgs)
{
    import std.string : indexOf;

    Launch launch;
    // NS-15 (2026-12-12): `--name` is the long option `name` (same as `-name`),
    // `--name=value` and `-name=value` carry a value, a bare `--` ends options,
    // and three or more dashes are a usage error.
    string[] args;
    foreach (idx, a; rawArgs)
    {
        if (a == "--")
        {
            if (idx + 1 < rawArgs.length)
            {
                launch.error = "plush: unexpected argument '" ~ rawArgs[idx + 1]
                    ~ "'. A bare invocation starts the shell.";
                launch.repl_ = false;
                return launch;
            }
            break;
        }
        if (a.length >= 3 && a[0 .. 3] == "---")
        {
            launch.error = "plush: invalid option '" ~ a ~ "': three or more dashes are not an option";
            launch.repl_ = false;
            return launch;
        }
        auto norm = (a.length > 2 && a[0 .. 2] == "--") ? a[1 .. $] : a;
        auto eq = norm.indexOf('=');
        if (eq > 1 && norm[0] == '-' && (norm[0 .. eq] == "-lang" || norm[0 .. eq] == "-syntax-mode"))
        {
            if (eq + 1 >= norm.length)
            {
                launch.error = "plush: " ~ norm[0 .. eq] ~ " needs a value";
                launch.repl_ = false;
                return launch;
            }
            args ~= norm[0 .. eq];
            args ~= norm[eq + 1 .. $];
            continue;
        }
        args ~= norm;
    }
    string[] rest;
    for (size_t i = 0; i < args.length; i++)
    {
        auto a = args[i];
        if (a == "-version")
        {
            launch.versionOnly = true;
            continue;
        }
        if (a == "-no-mouse")
        {
            launch.noMouse = true;
            continue;
        }
        if (a == "-syntax-mode")
        {
            if (i + 1 >= args.length)
            {
                launch.error = "plush: -syntax-mode needs frontier, basic, nu, or bash";
                launch.repl_ = false;
                return launch;
            }
            i++;
            auto mode = args[i];
            if (mode == "sos")
            {
                // Pre-0.5 name for the native mode. Accepted for 0.5.x only.
                mode = "frontier";
                launch.syntaxWarning = "plush: --syntax-mode sos is now frontier (or basic for cross-shell mode). sos still works in 0.5.x.";
            }
            if (mode == "oso")
            {
                launch.error = "plush: syntax mode 'oso' has been retired; use 'frontier' or 'basic'";
                launch.repl_ = false;
                return launch;
            }
            if (mode != "frontier" && mode != "basic" && mode != "nu" && mode != "bash")
            {
                launch.error = "plush: unknown syntax mode '" ~ mode ~ "'";
                launch.repl_ = false;
                return launch;
            }
            launch.syntaxMode = mode;
            if (mode != "frontier")
                launch.syntaxWarning = "plush: " ~ mode
                    ~ " mode is not implemented in this build; starting the line editor.";
            continue;
        }
        rest ~= a;
    }

    auto cls = classifyHelpArgs(["plush"] ~ rest);
    if (cls.matched)
    {
        launch.help = true;
        launch.repl_ = false;
        launch.helpArgs = rest;
        launch.deprecation = cls.deprecation;
        launch.outputLang = cls.lang;
        launch.error = cls.error;
        return launch;
    }

    bool sawLang;
    for (size_t i = 0; i < rest.length; i++)
    {
        auto a = rest[i];
        if (a == "-lang")
        {
            if (sawLang)
            {
                launch.error = "plush: -lang was given more than once";
                launch.repl_ = false;
                return launch;
            }
            if (i + 1 >= rest.length)
            {
                launch.error = "plush: -lang needs a language code";
                launch.repl_ = false;
                return launch;
            }
            i++;
            auto code = rest[i];
            if (hasCodeset(code))
            {
                launch.error = "plush: invalid language code '" ~ code
                    ~ "': no codeset or modifier";
                launch.repl_ = false;
                return launch;
            }
            launch.outputLang = code;
            sawLang = true;
            continue;
        }
        if (a.length && a[0] == '-')
        {
            launch.error = "plush: unknown option '" ~ a ~ "'";
            launch.repl_ = false;
            return launch;
        }
        launch.error = "plush: unexpected argument '" ~ a
            ~ "'. A bare invocation starts the shell.";
        launch.repl_ = false;
        return launch;
    }
    if (launch.versionOnly)
        launch.repl_ = false;
    return launch;
}

private bool hasCodeset(string code)
{
    import std.string : indexOf;

    return code.indexOf('.') >= 0 || code.indexOf('@') >= 0;
}

unittest
{
    import std.string : indexOf;

    auto bare = parseLaunch(null);
    assert(bare.repl_ && bare.error is null && !bare.help);

    auto help = parseLaunch(["-help"]);
    assert(help.help && !help.repl_ && help.error.length == 0);

    auto inter = parseLaunch(["-help/interact"]);
    assert(inter.help && inter.error.length == 0);

    auto dblHelp = parseLaunch(["--help"]);
    assert(dblHelp.help && dblHelp.error.length == 0);

    auto shortHelp = parseLaunch(["-h"]);
    assert(shortHelp.help && shortHelp.error.length == 0);

    // prohelp 0.4: glued ?i is not a help trigger, and ?:i is a usage error naming -help/i.
    auto glued = parseLaunch(["?i"]);
    assert(!glued.help);

    auto colon = parseLaunch(["?:i"]);
    assert(colon.error.indexOf("-help/i") >= 0 && !colon.repl_);

    auto ver = parseLaunch(["-version"]);
    assert(ver.versionOnly && !ver.repl_ && !ver.help);

    auto lang = parseLaunch(["-lang", "de"]);
    assert(lang.repl_ && lang.outputLang == "de" && !lang.help);

    auto eq = parseLaunch(["-syntax-mode=frontier"]);
    assert(eq.repl_ && eq.syntaxMode == "frontier" && !eq.error.length);

    auto langEq = parseLaunch(["--lang=de"]);
    assert(!langEq.error.length && langEq.outputLang == "de");

    auto modeEq = parseLaunch(["--syntax-mode=frontier"]);
    assert(modeEq.repl_ && modeEq.syntaxMode == "frontier");

    auto old = parseLaunch(["-syntax-mode", "sos"]);
    assert(old.repl_ && old.syntaxMode == "frontier" && old.syntaxWarning.length);

    auto retired = parseLaunch(["-syntax-mode", "oso"]);
    assert(!retired.repl_ && retired.error.indexOf("retired") > 0);

    auto native = parseLaunch(["-syntax-mode", "frontier"]);
    assert(native.repl_ && native.syntaxMode == "frontier" && !native.syntaxWarning.length);

    auto basic = parseLaunch(["-syntax-mode", "basic"]);
    assert(basic.repl_ && basic.syntaxMode == "basic" && basic.syntaxWarning.length);

    auto nu = parseLaunch(["-syntax-mode", "nu"]);
    assert(nu.repl_ && nu.syntaxWarning.length);

    auto bad = parseLaunch(["echo"]);
    assert(!bad.repl_ && bad.error.length);

    auto dbl = parseLaunch(["--version"]);
    assert(dbl.versionOnly && !dbl.error.length);

    auto tripled = parseLaunch(["---version"]);
    assert(!tripled.repl_ && tripled.error.indexOf("three or more dashes") > 0);

    auto ended = parseLaunch(["--"]);
    assert(ended.repl_ && !ended.error.length);

    auto operand = parseLaunch(["--", "-version"]);
    assert(!operand.repl_ && operand.error.length);

    auto slash = parseLaunch(["-h/i"]);
    assert(slash.help && slash.error.length);

    auto nm = parseLaunch(["--no-mouse"]);
    assert(nm.repl_ && nm.noMouse && !nm.error.length);
}
