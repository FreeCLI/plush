module plush.app;

import std.stdio;

import plush.configstore;
import plush.helptext;
import plush.langcodes_catalog;
import plush.launch;
import plush.locale;
import plush.repl;
import dui.cli_launch : CliLaunchSpec, launchedFromFileManager;
import dui.window.cli_launch_window : runCliWithLaunchWindow;
import tgc.gcobj;

int main(string[] args)
{
    version (unittest)
        return 0;

    CliLaunchSpec spec;
    spec.toolName = "Plush";
    // The notice relaunches this binary with --dui-cli-notice. Host that before
    // treating the flag as a shell option.
    if (args.length > 1 && args[1] == "--dui-cli-notice")
        return runCliWithLaunchWindow(spec, () => 0);
    auto launch = parseLaunch(args.length > 1 ? args[1 .. $] : []);
    if (launch.help || launch.versionOnly || launch.error.length)
        return runCliWithLaunchWindow(spec, () => runPlushCli(args));
    if (launchedFromFileManager())
    {
        return runCliWithLaunchWindow(spec, () {
            writeln("Plush is an interactive shell. Open a terminal and run plush there.");
            return 0;
        });
    }
    return runPlushCli(args);
}

int runPlushCli(string[] args)
{
    auto launch = parseLaunch(args[1 .. $]);
    if (launch.help)
    {
        auto program = args.length ? args[0] : "plush";
        return presentHelp([program] ~ launch.helpArgs, shellHelpText, "plush.kdl", shellVersion);
    }
    if (launch.error.length)
    {
        stderr.writeln(launch.error);
        return 2;
    }
    if (launch.versionOnly)
    {
        writeln("plush ", shellVersion);
        return 0;
    }
    if (launch.syntaxWarning.length)
        stderr.writeln(launch.syntaxWarning);
    auto cat = new LangcodesCatalog();
    auto choice = chooseOutputLang(cat, launch.outputLang, osLocaleName());
    if (choice.notice.length)
        stderr.writeln(choice.notice);
    return runRepl(choice.code, cat, launch.outputLang, launch.noMouse);
}
