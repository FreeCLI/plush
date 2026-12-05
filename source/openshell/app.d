module openshell.app;

import std.stdio;

import openshell.configstore;
import openshell.helptext;
import openshell.langcodes_catalog;
import openshell.launch;
import openshell.locale;
import openshell.repl;

int main(string[] args)
{
    version (unittest)
        return 0;

    auto launch = parseLaunch(args[1 .. $]);
    if (launch.help)
    {
        auto program = args.length ? args[0] : "open-shell";
        return presentHelp([program] ~ launch.helpArgs, shellHelpText, "open-shell.sdl");
    }
    if (launch.error.length)
    {
        stderr.writeln(launch.error);
        return 2;
    }
    if (launch.versionOnly)
    {
        writeln("open-shell ", shellVersion);
        return 0;
    }
    if (launch.syntaxWarning.length)
        stderr.writeln(launch.syntaxWarning);
    auto cat = new LangcodesCatalog();
    auto choice = chooseOutputLang(cat, launch.outputLang, osLocaleName());
    if (choice.notice.length)
        stderr.writeln(choice.notice);
    return runRepl(choice.code, cat);
}
