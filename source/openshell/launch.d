module openshell.launch;

import prohelp.intercept : classifyHelpArgs;

struct Launch
{
    bool repl_ = true;
    bool versionOnly;
    bool help;
    string[] helpArgs;
    string deprecation;
    string syntaxMode = "oso";
    string syntaxWarning;
    string outputLang;
    string error;
}

Launch parseLaunch(string[] args)
{
    Launch launch;
    string[] rest;
    for (size_t i = 0; i < args.length; i++)
    {
        auto a = args[i];
        if (a == "-version")
        {
            launch.versionOnly = true;
            continue;
        }
        if (a.length >= 13 && a[0 .. 13] == "-syntax-mode=")
        {
            launch.error = "open-shell: -syntax-mode takes the next word as its value (no '=')";
            launch.repl_ = false;
            return launch;
        }
        if (a == "-syntax-mode")
        {
            if (i + 1 >= args.length)
            {
                launch.error = "open-shell: -syntax-mode needs oso, nu, or bash";
                launch.repl_ = false;
                return launch;
            }
            i++;
            auto mode = args[i];
            if (mode != "oso" && mode != "nu" && mode != "bash")
            {
                launch.error = "open-shell: unknown syntax mode '" ~ mode ~ "'";
                launch.repl_ = false;
                return launch;
            }
            launch.syntaxMode = mode;
            if (mode != "oso")
                launch.syntaxWarning = "open-shell: " ~ mode
                    ~ " mode is not implemented in this build; starting the line editor.";
            continue;
        }
        rest ~= a;
    }

    auto cls = classifyHelpArgs(["open-shell"] ~ rest);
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
        if (a.length >= 6 && a[0 .. 6] == "-lang=")
        {
            launch.error = "open-shell: -lang takes the next word as its value (no '=')";
            launch.repl_ = false;
            return launch;
        }
        if (a == "-lang")
        {
            if (sawLang)
            {
                launch.error = "open-shell: -lang was given more than once";
                launch.repl_ = false;
                return launch;
            }
            if (i + 1 >= rest.length)
            {
                launch.error = "open-shell: -lang needs a language code";
                launch.repl_ = false;
                return launch;
            }
            i++;
            auto code = rest[i];
            if (hasCodeset(code))
            {
                launch.error = "open-shell: invalid language code '" ~ code
                    ~ "': no codeset or modifier";
                launch.repl_ = false;
                return launch;
            }
            launch.outputLang = code;
            sawLang = true;
            continue;
        }
        if (a.length >= 2 && a[0] == '-' && a[1] == '-')
        {
            launch.error = "open-shell: '" ~ a
                ~ "' uses a repeated dash, which is retired. Use a single dash. --help and --? still open help.";
            launch.repl_ = false;
            return launch;
        }
        if (a.length && a[0] == '-')
        {
            launch.error = "open-shell: unknown option '" ~ a ~ "'";
            launch.repl_ = false;
            return launch;
        }
        launch.error = "open-shell: unexpected argument '" ~ a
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

    auto legacy = parseLaunch(["--help"]);
    assert(legacy.help && legacy.error.length == 0);

    auto shortHelp = parseLaunch(["-h"]);
    assert(shortHelp.help && shortHelp.error.length == 0);

    auto glued = parseLaunch(["?i"]);
    assert(glued.help && glued.error.length == 0);
    assert(glued.deprecation.indexOf("-help/i") > 0);

    auto colon = parseLaunch(["?:i"]);
    assert(colon.help && colon.deprecation.indexOf("-help/i") > 0);
    assert(colon.error.length == 0);

    auto ver = parseLaunch(["-version"]);
    assert(ver.versionOnly && !ver.repl_ && !ver.help);

    auto lang = parseLaunch(["-lang", "de"]);
    assert(lang.repl_ && lang.outputLang == "de" && !lang.help);

    auto eq = parseLaunch(["-syntax-mode=oso"]);
    assert(eq.error.length);

    auto langEq = parseLaunch(["-lang=de"]);
    assert(langEq.error.length);

    auto nu = parseLaunch(["-syntax-mode", "nu"]);
    assert(nu.repl_ && nu.syntaxWarning.length);

    auto bad = parseLaunch(["echo"]);
    assert(!bad.repl_ && bad.error.length);

    auto retired = parseLaunch(["--version"]);
    assert(!retired.help && retired.error.indexOf("retired") > 0);

    auto slash = parseLaunch(["-h/i"]);
    assert(slash.help && slash.error.length);
}
