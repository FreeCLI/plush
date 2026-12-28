module plush.app;

import std.stdio;

import plush.configstore;
import plush.helptext;
import plush.langcodes_catalog;
import plush.launch;
import plush.locale;
import plush.repl;

int main(string[] args)
{
    version (unittest)
        return 0;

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
