module plush.repl;

import std.stdio;

import plush.configstore;
import plush.helptext;
import plush.hints;
import plush.i18n;
import plush.keys;
import plush.langcmd;
import plush.linebuf;
import plush.lineedit;
import plush.locale;
import plush.packs;
import plush.parser;
import plush.preamble;

enum shellVersion = "0.4.0";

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
    /// Last rendered interactive `lang` menu, re-anchored after every prompt
    /// draw so scrolling cannot shift click hit targets.
    Painted lastMenu;
}

/// Number of terminal rows occupied by `visibleLine` wrapped at `termCols`.
int wrappedRowCount(string visibleLine, int termCols) @safe pure
{
    import std.utf : byDchar;

    if (termCols < 1)
        termCols = 80;
    int cols = 0;
    foreach (dchar c; visibleLine.byDchar)
        cols += charColumns(c);
    if (cols <= 0)
        return 1;
    return (cols + termCols - 1) / termCols;
}

/// Computes exact screen-row click targets for a `Painted` menu immediately
/// above `preambleRow`, working backward so terminal scrolling never shifts them.
Hit[] computeMenuHits(const Painted painted, int preambleRow, int termCols) @safe pure
{
    if (preambleRow <= 1 || painted.lines.length == 0 || painted.spans.length == 0)
        return null;
    auto lineStartRow = new int[painted.lines.length];
    int cursor = preambleRow;
    for (ptrdiff_t i = cast(ptrdiff_t) painted.lines.length - 1; i >= 0; i--)
    {
        int rows = wrappedRowCount(painted.lines[i], termCols);
        cursor -= rows;
        lineStartRow[i] = cursor;
    }
    Hit[] hits;
    foreach (sp; painted.spans)
    {
        if (sp.line < 0 || sp.line >= cast(int) lineStartRow.length)
            continue;
        int row = lineStartRow[sp.line];
        if (row < 1)
            continue;
        hits ~= Hit(row, sp.col0, sp.col1, sp.argv.dup);
    }
    return hits;
}

private bool shouldColorWelcome()
{
    import std.process : environment;

    if (environment.get("NO_COLOR", "").length > 0)
        return false;
    if (environment.get("TERM", "") == "dumb")
        return false;
    return true;
}

private void printWelcomeBanner(string localeCode)
{
    auto ui = uiFor(localeCode);
    bool color = shouldColorWelcome();
    if (color)
    {
        writeln("\x1b[1;36mPlus Shell\x1b[0m \x1b[2m(plush " ~ shellVersion ~ ")\x1b[0m — " ~ ui.welcomeTagline);
        writeln("\x1b[2m" ~ ui.welcomeHint ~ "\x1b[0m");
    }
    else
    {
        writeln("Plus Shell (plush " ~ shellVersion ~ ") — " ~ ui.welcomeTagline);
        writeln(ui.welcomeHint);
    }
    writeln();
    stdout.flush();
}

private void syncStartupLocale(ref Session s, string explicitLang, string osName)
{
    auto resolved = resolveStartupLocale(s.cat, explicitLang, osName);
    s.inputLang = resolved;
    s.outputLang = resolved;
    if (s.config.inputLang != resolved)
    {
        s.config.inputLang = resolved;
        try
            s.config.save();
        catch (Exception)
        {
        }
    }
}

int runRepl(string outputLang, LocaleCatalog cat, string explicitLang = null, bool noMouse = false)
{
    Session s;
    s.cat = cat;
    s.packs = loadPacks();
    s.config = UserConfig.loadDefault();
    syncStartupLocale(s, explicitLang, osLocaleName());
    if (explicitLang.length)
        s.outputLang = outputLang;
    s.globe = globeOk();
    if (!stdinIsTty())
        return runBatch(s);
    LineEditor ed;
    ed.mouseEnabled = !noMouse;
    if (!ed.start())
        return runBatch(s);
    scope (exit)
        ed.stop();
    printWelcomeBanner(s.inputLang);
    bool quit;
    while (!quit)
    {
        ed.enableMouse();
        ed.preamble = makePreamble(s.inputLang, s.globe);
        refreshHint(ed, s);
        ed.drawBlock();
        auto inputRow = ed.queryRow();
        if (inputRow > 1)
            rebuildHits(s, inputRow - 1, ed.preamble.cols, ed.consoleWidth());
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
                    rebuildHits(s, key.row - 1, ed.preamble.cols, ed.consoleWidth());
                continue;
            }
            if (key.kind == KeyKind.wheelUp || key.kind == KeyKind.wheelDown)
            {
                // Release mouse capture so the terminal's native scrollback
                // takes over immediately; also scroll legacy ConHost buffers.
                ed.disableMouse();
                ed.tryNativeScroll(key.kind == KeyKind.wheelUp ? -3 : 3);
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
                    // Visibly load and execute the clicked command.
                    ed.buf.setText(formatCanonical(argv));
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
            // Re-enable mouse clicking when the user resumes typing/editing.
            ed.enableMouse();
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
                    stderr.writeln("plush: ", parsed.error);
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
            stderr.writeln("plush: ", parsed.error);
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
    if (classifyHelpArgs(["plush"] ~ words).matched)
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
            stderr.writeln(uiFor(s.inputLang).exitNoArgs);
        else
            quit = true;
        return;
    }
    if (words[0] == "lang" || words[0] == "L")
    {
        runLang(s, words[1 .. $], ed);
        return;
    }
    s.lastMenu = Painted.init;
    if (words[0] == "-version")
    {
        writeln("plush ", shellVersion);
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

    if (classifyHelpArgs(["plush"] ~ words).matched)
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
        s.lastMenu = Painted.init;
        presentSessionHelp(full, langHelpText, "lang.kdl", ed);
        return;
    }
    auto plan = planLang(args, s.cat, s.menu, s.inputLang);
    if (plan.kind == LangKind.usageError)
    {
        s.lastMenu = Painted.init;
        stderr.writeln(plan.message);
        return;
    }
    if (plan.kind == LangKind.switched)
    {
        s.inputLang = plan.code;
        s.outputLang = plan.code;
        s.config.inputLang = plan.code;
        s.lastMenu = Painted.init;
        s.menu = null;
        try
            s.config.save();
        catch (Exception e)
            stderr.writeln(uiFor(s.inputLang).couldNotSaveLang, e.msg);
    }
    if (plan.picks.length)
        s.menu = plan.picks;
    bool osc = s.globe && stdinIsTty();
    auto painted = renderLang(plan, s.cat, s.inputLang, s.globe, osc);
    foreach (i, line; painted.lines)
        writeln(stdinIsTty() ? painted.raw[i] : line);
    stdout.flush();
    if (plan.kind == LangKind.root || plan.kind == LangKind.region)
        s.lastMenu = painted;
    else
        s.lastMenu = Painted.init;
}

private void runHelpWords(ref Session s, string[] words, LineEditor* ed)
{
    import prohelp.intercept : HelpMode, classifyHelpArgs;

    auto cls = classifyHelpArgs(["plush"] ~ words);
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
        else if (s.outputLang.length && s.outputLang != "en" && s.outputLang != "en-US")
        {
            args ~= "-lang";
            args ~= s.outputLang;
        }
        if (cls.path.length > 1)
            args ~= cls.path[1 .. $];
        presentSessionHelp(["lang"] ~ args, langHelpText, "lang.kdl", ed);
        return;
    }
    auto shellArgs = ["plush"] ~ words;
    if (cls.lang.length == 0 && s.outputLang.length && s.outputLang != "en" && s.outputLang != "en-US")
    {
        shellArgs ~= "-lang";
        shellArgs ~= s.outputLang;
    }
    presentSessionHelp(shellArgs, shellHelpText, "plush.kdl", ed);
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

private void rebuildHits(ref Session s, int preambleRow, int preambleCols, int termCols)
{
    Hit[] next;
    if (s.lastMenu.spans.length)
        next ~= computeMenuHits(s.lastMenu, preambleRow, termCols);
    next ~= Hit(preambleRow, 1, preambleCols, ["lang"]);
    s.hits = next;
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
        stderr.writeln("plush: ", e.msg);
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

unittest
{
    assert(wrappedRowCount("", 80) == 1);
    assert(wrappedRowCount("hello", 80) == 1);
    assert(wrappedRowCount("12345678901", 10) == 2);

    Painted p;
    p.lines = ["Active language: en-US", "", "  1  Africa", "  2  Americas", "Click a region"];
    p.spans = [
        Span(2, 3, 11, ["lang", "Africa"]),
        Span(3, 3, 13, ["lang", "Americas"]),
    ];
    // preambleRow = 20 means last line (index 4) is at row 19, index 3 at 18, index 2 at 17.
    auto hits = computeMenuHits(p, 20, 80);
    assert(hits.length == 2);
    assert(hits[0].row == 17 && hits[0].argv == ["lang", "Africa"]);
    assert(hits[1].row == 18 && hits[1].argv == ["lang", "Americas"]);

    // Off-screen top lines are discarded cleanly.
    auto clipped = computeMenuHits(p, 3, 80);
    assert(clipped.length == 1);
    assert(clipped[0].row == 1 && clipped[0].argv == ["lang", "Americas"]);
}
