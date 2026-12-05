module openshell.launch;

import openshell.helptext;
import openshell.locale;

struct Launch
{
    bool repl_ = true;
    bool versionOnly;
    bool help;
    HelpMode helpMode;
    string syntaxMode = "oso";
    string syntaxWarning;
    string outputLang;
    string warning;
    string error;
}

Launch parseLaunch(string[] args)
{
    Launch launch;
    string[] kept;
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
        kept ~= a;
    }
    auto help = parseHelp(kept);
    launch.warning = help.warning;
    launch.outputLang = help.outputLang;
    if (help.error.length)
    {
        launch.error = help.error;
        launch.repl_ = false;
        return launch;
    }
    if (help.isHelp)
    {
        if (help.rest.length)
        {
            launch.error = "open-shell: unexpected argument '" ~ help.rest[0] ~ "'";
            launch.repl_ = false;
            return launch;
        }
        launch.help = true;
        launch.helpMode = help.mode;
        launch.repl_ = false;
        return launch;
    }
    if (help.rest.length)
    {
        launch.error = "open-shell: unexpected argument '" ~ help.rest[0]
            ~ "'. A bare invocation starts the shell.";
        launch.repl_ = false;
        return launch;
    }
    if (launch.versionOnly)
        launch.repl_ = false;
    return launch;
}

void warnEnglishHelp(string requested)
{
    import std.stdio : stderr;
    import std.string : replace;

    auto dashed = tidyOsLocale(requested).replace("_", "-");
    if (dashed.length == 0 || primaryLanguage(dashed) == "en")
        return;
    stderr.writeln("open-shell: help is not shipped for ", requested, "; showing English.");
}

unittest
{
    auto bare = parseLaunch(null);
    assert(bare.repl_ && bare.error is null && !bare.help);

    auto help = parseLaunch(["-help"]);
    assert(help.help && !help.repl_);

    auto inter = parseLaunch(["-help/interact"]);
    assert(inter.help && inter.helpMode == HelpMode.interact);

    auto ver = parseLaunch(["-version"]);
    assert(ver.versionOnly && !ver.repl_);

    auto lang = parseLaunch(["-lang", "de"]);
    assert(lang.repl_ && lang.outputLang == "de");

    auto eq = parseLaunch(["-syntax-mode=oso"]);
    assert(eq.error.length);

    auto nu = parseLaunch(["-syntax-mode", "nu"]);
    assert(nu.repl_ && nu.syntaxWarning.length);

    auto bad = parseLaunch(["echo"]);
    assert(!bad.repl_ && bad.error.length);

    auto colon = parseLaunch(["?:i"]);
    assert(colon.help && colon.warning.length);
}
