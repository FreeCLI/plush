module openshell.repl;

import std.stdio;

import openshell.configstore;
import openshell.helptext;
import openshell.hints;
import openshell.keys;
import openshell.langcmd;
import openshell.linebuf;
import openshell.lineedit;
import openshell.locale;
import openshell.packs;
import openshell.parser;
import openshell.preamble;

enum shellVersion = "0.2.0";

struct Hit
{
    int row;
    int col0;
    int col1;
    string[] argv;
}

struct Session
{
    LocaleCatalog cat;
    PackSet packs;
    UserConfig config;
    string inputLang;
    string outputLang;
    bool globe;
    Hit[] hits;
    /// Arguments printed by the last numbered `lang` list.
    string[] menu;
}

int runRepl(string outputLang, LocaleCatalog cat)
{
    Session s;
    s.cat = cat;
    s.packs = loadPacks();
    s.config = UserConfig.loadDefault();
    s.inputLang = resolveInitial(cat, s.config.inputLang, osLocaleName());
    s.outputLang = outputLang;
    s.globe = globeOk();
    if (!stdinIsTty())
        return runBatch(s);
    LineEditor ed;
    if (!ed.start())
        return runBatch(s);
    scope (exit)
        ed.stop();
    bool quit;
    while (!quit)
    {
        ed.preamble = makePreamble(s.inputLang, s.globe);
        refreshHint(ed, s);
        ed.drawBlock();
        auto inputRow = ed.queryRow();
        if (inputRow > 1)
            replacePreambleHit(s, inputRow - 1, ed.preamble.cols);
        bool next;
        while (!next && !quit)
        {
            auto key = ed.readKey();
            if (key.kind == KeyKind.eof)
            {
                quit = true;
                break;
            }
            if (key.kind == KeyKind.position)
            {
                if (key.row > 1)
                    replacePreambleHit(s, key.row - 1, ed.preamble.cols);
                continue;
            }
            if (key.kind == KeyKind.click)
            {
                if (!key.press)
                    continue;
                string[] argv;
                if (matchHit(s.hits, key, argv))
                {
                    auto st = stashLine(ed.buf);
                    ed.buf.clear();
                    ed.hint = null;
                    ed.redraw();
                    ed.commitLine();
                    s.hits = null;
                    auto cooked = needsCooked(argv);
                    if (cooked)
                        ed.leaveRaw();
                    runWords(s, argv, quit, &ed);
                    if (cooked)
                        ed.enterRaw();
                    restoreLine(ed.buf, st);
                    next = true;
                }
                continue;
            }
            if (key.kind == KeyKind.ctrlC)
            {
                ed.buf.clear();
                refreshHint(ed, s);
                ed.redraw();
                continue;
            }
            if (key.kind == KeyKind.ctrlD)
            {
                if (ed.buf.empty)
                {
                    stdout.write("\n");
                    stdout.flush();
                    quit = true;
                }
                else
                {
                    ed.buf.deleteForward();
                    refreshHint(ed, s);
                    ed.redraw();
                }
                continue;
            }
            if (key.kind == KeyKind.enter)
            {
                auto raw = ed.buf.text;
                ed.buf.clear();
                ed.hint = null;
                ed.redraw();
                ed.commitLine();
                ed.history.reset();
                auto parsed = parseLine(raw);
                if (parsed.error.length)
                {
                    stderr.writeln("open-shell: ", parsed.error);
                    next = true;
                    continue;
                }
                auto words = s.packs.forLanguage(s.inputLang).mapLine(parsed.words);
                if (words.length)
                    ed.history.push(formatCanonical(words));
                s.hits = null;
                auto cooked = needsCooked(words);
                if (cooked)
                    ed.leaveRaw();
                runWords(s, words, quit, &ed);
                if (cooked)
                    ed.enterRaw();
                next = true;
                continue;
            }
            if (applyEdit(ed, key))
            {
                refreshHint(ed, s);
                ed.redraw();
            }
        }
    }
    return 0;
}

private int runBatch(Session s)
{
    bool quit;
    foreach (line; stdin.byLineCopy)
    {
        import std.string : chomp;

        auto parsed = parseLine(chomp(line));
        if (parsed.error.length)
        {
            stderr.writeln("open-shell: ", parsed.error);
            continue;
        }
        auto words = s.packs.forLanguage(s.inputLang).mapLine(parsed.words);
        runWords(s, words, quit, null);
        if (quit)
            break;
    }
    return 0;
}

private bool needsCooked(string[] words)
{
    import prohelp.intercept : classifyHelpArgs;

    if (words.length == 0)
        return false;
    if (words[0] == "exit" || words[0] == "lang" || words[0] == "L")
        return false;
    if (words[0] == "-version" || words[0] == "-lang")
        return false;
    if (classifyHelpArgs(["open-shell"] ~ words).matched)
        return false;
    return true;
}

private void runWords(ref Session s, string[] words, ref bool quit, LineEditor* ed)
{
    if (words.length == 0)
        return;
    if (words[0] == "exit")
    {
        if (words.length > 1)
            stderr.writeln("open-shell: exit takes no arguments");
        else
            quit = true;
        return;
    }
    if (words[0] == "lang" || words[0] == "L")
    {
        runLang(s, words[1 .. $], ed);
        return;
    }
    if (words[0] == "-version")
    {
        writeln("open-shell ", shellVersion);
        return;
    }
    if (words[0] == "-lang" && words.length >= 2)
    {
        auto choice = chooseOutputLang(s.cat, words[1], null);
        if (choice.notice.length)
            stderr.writeln(choice.notice);
        s.outputLang = choice.code;
        return;
    }
    import prohelp.intercept : classifyHelpArgs;

    if (classifyHelpArgs(["open-shell"] ~ words).matched)
    {
        runHelpWords(s, words, ed);
        return;
    }
    runExternal(words);
}

private void runLang(ref Session s, string[] args, LineEditor* ed)
{
    import prohelp.intercept : classifyHelpArgs;

    auto full = ["lang"] ~ args;
    if (classifyHelpArgs(full).matched)
    {
        presentSessionHelp(full, langHelpText, "lang.sdl", ed);
        return;
    }
    auto plan = planLang(args, s.cat, s.menu);
    if (plan.kind == LangKind.usageError)
    {
        stderr.writeln(plan.message);
        return;
    }
    if (plan.kind == LangKind.switched)
    {
        s.inputLang = plan.code;
        s.config.inputLang = plan.code;
        try
            s.config.save();
        catch (Exception e)
            stderr.writeln("open-shell: could not save the input language: ", e.msg);
    }
    if (plan.picks.length)
        s.menu = plan.picks;
    int row = -1;
    if (ed)
        row = ed.queryRow();
    bool osc = s.globe && stdinIsTty();
    auto painted = renderLang(plan, s.cat, s.inputLang, s.globe, osc);
    foreach (i, line; painted.lines)
        writeln(stdinIsTty() ? painted.raw[i] : line);
    stdout.flush();
    bindMenuHits(s, painted, row);
}

private void runHelpWords(ref Session s, string[] words, LineEditor* ed)
{
    import prohelp.intercept : HelpMode, classifyHelpArgs;

    auto cls = classifyHelpArgs(["open-shell"] ~ words);
    if (cls.error.length == 0 && cls.path.length && cls.path[0] == "lang")
    {
        string[] args;
        switch (cls.mode)
        {
        case HelpMode.interact:
            args ~= "-help/interact";
            break;
        case HelpMode.pane:
            args ~= "-help/pane";
            break;
        case HelpMode.text:
            args ~= "-help/text";
            break;
        case HelpMode.json:
            args ~= "-help/json";
            break;
        default:
            args ~= "-help";
            break;
        }
        if (cls.lang.length)
        {
            args ~= "-lang";
            args ~= cls.lang;
        }
        else if (s.outputLang.length && s.outputLang != "en")
        {
            args ~= "-lang";
            args ~= s.outputLang;
        }
        if (cls.path.length > 1)
            args ~= cls.path[1 .. $];
        presentSessionHelp(["lang"] ~ args, langHelpText, "lang.sdl", ed);
        return;
    }
    auto shellArgs = ["open-shell"] ~ words;
    if (cls.lang.length == 0 && s.outputLang.length && s.outputLang != "en")
    {
        shellArgs ~= "-lang";
        shellArgs ~= s.outputLang;
    }
    presentSessionHelp(shellArgs, shellHelpText, "open-shell.sdl", ed);
}

private void presentSessionHelp(string[] args, string sdl, string label, LineEditor* ed)
{
    bool resume;
    if (ed && ed.active)
    {
        ed.leaveRaw();
        resume = true;
    }
    scope (exit)
    {
        if (resume)
            ed.enterRaw();
    }
    presentHelp(args, sdl, label);
}

/// Attach menu hits using a cursor row measured before the first printed line.
void bindMenuHits(ref Session s, Painted painted, int firstRow)
{
    if (firstRow < 1)
        return;
    foreach (sp; painted.spans)
        s.hits ~= Hit(firstRow + sp.line, sp.col0, sp.col1, sp.argv);
}

private void refreshHint(ref LineEditor ed, Session s)
{
    auto parsed = parseLine(ed.buf.text);
    if (parsed.error.length)
    {
        ed.hint = null;
        return;
    }
    auto words = s.packs.forLanguage(s.inputLang).mapLine(parsed.words);
    ed.hint = firstHint(words, s.inputLang, s.globe);
}

private bool applyEdit(ref LineEditor ed, Key key)
{
    switch (key.kind)
    {
    case KeyKind.character:
        ed.buf.insert(key.ch);
        return true;
    case KeyKind.backspace:
        ed.buf.backspace();
        return true;
    case KeyKind.delete_:
        ed.buf.deleteForward();
        return true;
    case KeyKind.left:
        ed.buf.moveLeft();
        return true;
    case KeyKind.right:
        ed.buf.moveRight();
        return true;
    case KeyKind.home:
        ed.buf.moveHome();
        return true;
    case KeyKind.end:
        ed.buf.moveEnd();
        return true;
    case KeyKind.up:
        return ed.history.up(ed.buf);
    case KeyKind.down:
        return ed.history.down(ed.buf);
    default:
        return false;
    }
}

private bool matchHit(Hit[] hits, Key key, out string[] argv)
{
    foreach (h; hits)
    {
        if (key.row == h.row && key.col >= h.col0 && key.col <= h.col1)
        {
            argv = h.argv;
            return true;
        }
    }
    return false;
}

private void replacePreambleHit(ref Session s, int row, int cols)
{
    Hit[] next;
    foreach (h; s.hits)
    {
        if (h.argv.length == 1 && h.argv[0] == "lang")
            continue;
        next ~= h;
    }
    next ~= Hit(row, 1, cols, ["lang"]);
    s.hits = next;
}

bool stdinIsTty()
{
    version (Windows)
    {
        uint mode;
        auto h = GetStdHandle(cast(uint)-10);
        return h !is null && GetConsoleMode(h, &mode) != 0;
    }
    else
    {
        import core.sys.posix.unistd : STDIN_FILENO, isatty;

        return isatty(STDIN_FILENO) != 0;
    }
}

version (Windows)
{
    extern (Windows) void* GetStdHandle(uint n);
    extern (Windows) int GetConsoleMode(void* h, uint* mode);
}

private void runExternal(string[] words)
{
    import std.process : ProcessException, spawnProcess, wait;

    try
    {
        auto pid = spawnProcess(words);
        wait(pid);
    }
    catch (ProcessException e)
    {
        stderr.writeln("open-shell: ", e.msg);
    }
}

bool globeOk()
{
    import std.algorithm.searching : canFind;
    import std.process : environment;

    version (Windows)
    {
        if (environment.get("WT_SESSION").length)
            return true;
        if (environment.get("TERM_PROGRAM") == "vscode")
            return true;
        return false;
    }
    else
    {
        auto lang = environment.get("LC_ALL");
        if (lang.length == 0)
            lang = environment.get("LANG");
        if (lang.canFind("UTF-8") || lang.canFind("utf8") || lang.canFind("UTF8"))
            return true;
        auto term = environment.get("TERM");
        return term.length > 0 && term != "dumb";
    }
}
