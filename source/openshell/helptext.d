module openshell.helptext;

/// Help rendering is prohelp. These strings are the schemas it reads.
/// `interceptHelp` carries the exit status: a usage error is 2.

enum shellHelpText = import("open-shell.sdl");
enum langHelpText = import("lang.sdl");

int presentHelp(string[] args, string sdl, string label)
{
    import prohelp.config : InterceptConfig;
    import prohelp.intercept : interceptHelp;

    auto result = interceptHelp(args, InterceptConfig.fromContent(sdl, label));
    if (!result.consumed)
        return -1;
    return result.exitCode;
}

unittest
{
    import prohelp.intercept : HelpMode, classifyHelpArgs;
    import std.string : indexOf;

    auto legacy = classifyHelpArgs(["open-shell", "--help"]);
    assert(legacy.matched && legacy.error.length == 0);
    assert(legacy.mode == HelpMode.none);

    auto shortHelp = classifyHelpArgs(["open-shell", "-h"]);
    assert(shortHelp.matched && shortHelp.error.length == 0);

    auto interact = classifyHelpArgs(["open-shell", "-help/interactive"]);
    assert(interact.matched && interact.mode == HelpMode.interact);
    assert(interact.error.length == 0 && interact.deprecation.length == 0);

    auto pane = classifyHelpArgs(["open-shell", "help/pane"]);
    assert(pane.matched && pane.mode == HelpMode.pane);

    auto glued = classifyHelpArgs(["open-shell", "?i"]);
    assert(glued.matched && glued.error.length == 0);
    assert(glued.mode == HelpMode.interact);
    assert(glued.deprecation.indexOf("-help/i") > 0);

    auto colon = classifyHelpArgs(["open-shell", "?:i"]);
    assert(colon.matched && colon.mode == HelpMode.interact);
    assert(colon.deprecation.indexOf("-help/i") > 0);

    auto both = classifyHelpArgs(["lang", "?:de,i"]);
    assert(both.lang == "de" && both.mode == HelpMode.interact);
    assert(both.deprecation.indexOf("-help/i -lang de") > 0);

    assert(shellHelpText.indexOf("compatibility") > 0);
    assert(langHelpText.indexOf("en-US : enus / en_us") > 0);
    assert(langHelpText.indexOf("-lang") > 0);
    assert(shellHelpText.indexOf("viewer is not shipped") < 0);
}
