module openshell.app;

import std.stdio;

import openshell.configstore;
import openshell.langcodes_catalog;
import openshell.launch;
import openshell.locale;
import openshell.repl;

int main(string[] args)
{
    version (unittest)
        return 0;

    auto launch = parseLaunch(args[1 .. $]);
    if (launch.error.length)
    {
        stderr.writeln(launch.error);
        return 2;
    }
    if (launch.warning.length)
        stderr.writeln(launch.warning);
    if (launch.versionOnly && !launch.help)
    {
        writeln("open-shell ", shellVersion);
        return 0;
    }
    auto cat = new LangcodesCatalog();
    if (launch.help)
    {
        auto requested = launch.outputLang.length ? launch.outputLang : osLocaleName();
        warnEnglishHelp(requested);
        showShellHelp(launch.helpMode);
        return 0;
    }
    if (launch.syntaxWarning.length)
        stderr.writeln(launch.syntaxWarning);
    auto outLang = launch.outputLang.length ? launch.outputLang : tidyOsLocale(osLocaleName());
    return runRepl(outLang, cat);
}
