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
    /// Index into `ActiveMenu.painted.spans`, or `-1` for the prompt preamble.
    int spanIdx = -1;
}

struct ActiveMenu
{
    Painted painted;
    int[] lineRows;
    int hoveredSpan = -1;
    int termCols = 80;
    ulong seq;
    bool active;
}

struct Session
{
    LocaleCatalog cat;
    PackSet packs;
    UserConfig config;
    string inputLang;
    string outputLang;
    bool globe;
    string sessionToken;
    ulong menuSeq;
    int activePreambleRow = -1;
    string activePreambleCode;
    Hit[] hits;
    /// Arguments printed by the last numbered `lang` list.
    string[] menu;
    /// Currently active interactive `lang` menu (invalidated & dimmed on exit/selection).
    ActiveMenu activeMenu;
}

/// Number of terminal rows occupied by `visibleLine` wrapped at `termCols`.
int wrappedRowCount(string visibleLine, int termCols) @safe pure
{
    if (termCols < 1)
        termCols = 80;
    int cols = displayWidth(visibleLine);
    if (cols <= 0)
        return 1;
    return (cols + termCols - 1) / termCols;
}

/// Computes exact 1-based starting viewport row for every line of `painted`
/// immediately above the prompt separator (`gapRows` blank + divider rows above
/// `preambleRow`), working backward so terminal scrolling never shifts them.
int[] computeMenuLineRows(const Painted painted, int preambleRow, int termCols, int gapRows = promptSeparatorRows) @safe pure
{
    int cursor = preambleRow - gapRows;
    if (cursor <= 1 || painted.lines.length == 0)
        return null;
    auto lineStartRow = new int[painted.lines.length];
    for (ptrdiff_t i = cast(ptrdiff_t) painted.lines.length - 1; i >= 0; i--)
    {
        int rows = wrappedRowCount(painted.lines[i], termCols);
        cursor -= rows;
        lineStartRow[i] = cursor;
    }
    return lineStartRow;
}

/// Computes click targets for `painted` immediately above the prompt separator.
Hit[] computeMenuHits(const Painted painted, int preambleRow, int termCols, int gapRows = promptSeparatorRows) @safe pure
{
    if (painted.spans.length == 0)
        return null;
    auto lineStartRow = computeMenuLineRows(painted, preambleRow, termCols, gapRows);
    if (lineStartRow.length == 0)
        return null;
    Hit[] hits;
    foreach (idx, sp; painted.spans)
    {
        if (sp.line < 0 || sp.line >= cast(int) lineStartRow.length)
            continue;
        int row = lineStartRow[sp.line];
        if (row < 1)
            continue;
        hits ~= Hit(row, sp.col0, sp.col1, sp.argv.dup, cast(int) idx);
    }
    return hits;
}

/// Formats a menu option row while hovered: bold green checkmark in the 2-col gutter.
string formatHoveredMenuRow(const Span sp, bool globe, bool osc, bool color) @safe pure
{
    string check = color ? "\x1b[1;32m\u2713\x1b[0m " : (globe ? "\u2713 " : "* ");
    string body = (osc && sp.uri.length) ? osc8(sp.uri, sp.itemText) : sp.itemText;
    if (color && !osc)
        return check ~ "\x1b[1m" ~ body ~ "\x1b[0m";
    return check ~ body;
}

/// Formats an expired menu line (NO OSC 8 link): selected option gets a blended
/// dim checkmark in the 2-col gutter; unselected rows fade softly into history.
string formatExpiredMenuLine(string visibleLine, bool isSelected, bool globe, bool color) @safe pure
{
    if (isSelected)
    {
        string body = visibleLine.length >= 2 && visibleLine[0 .. 2] == "  "
            ? visibleLine[2 .. $]
            : visibleLine;
        string mark = globe ? "\u2713 " : "+ ";
        if (!color)
            return mark ~ body;
        return "\x1b[2m" ~ mark ~ body ~ "\x1b[0m";
    }
    if (!color)
        return visibleLine;
    return "\x1b[2m" ~ visibleLine ~ "\x1b[0m";
}

private bool shouldColorUi()
{
    import std.process : environment;

    if (environment.get("NO_COLOR", "").length > 0)
        return false;
    if (environment.get("TERM", "") == "dumb")
        return false;
    return true;
}

private string makeSessionToken()
{
    import std.format : format;
    import std.process : thisProcessID;
    import core.time : MonoTime;

    auto t = cast(ulong) MonoTime.currTime.ticks & 0xFFFF;
    return format("%x%04x", thisProcessID & 0xFFFF, t);
}

private void printWelcomeBanner(string localeCode)
{
    auto ui = uiFor(localeCode);
    bool color = shouldColorUi();
    if (color)
    {
        writeln("\x1b[1;36mPlush Shell\x1b[0m \x1b[2m(plush " ~ shellVersion ~ ")\x1b[0m — " ~ ui.welcomeTagline);
        writeln("\x1b[2m" ~ ui.welcomeHint ~ "\x1b[0m");
    }
    else
    {
        writeln("Plush Shell (plush " ~ shellVersion ~ ") — " ~ ui.welcomeTagline);
        writeln(ui.welcomeHint);
    }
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

private void expireActivePreamble(ref Session s, LineEditor* ed)
{
    if (ed && ed.active && s.activePreambleRow >= 1)
    {
        ed.rewriteRowInPlace(s.activePreambleRow,
            makeExpiredPreamble(s.activePreambleCode, s.globe, shouldColorUi()));
    }
    s.activePreambleRow = -1;
}

private void expireActiveMenu(ref Session s, LineEditor* ed, string selectedChoice = null)
{
    import std.string : toLower;

    if (ed && ed.active)
        ed.setHoverTracking(false);
    if (!s.activeMenu.active)
        return;
    if (ed && ed.active && ed.consoleWidth() == s.activeMenu.termCols
        && s.activeMenu.lineRows.length == s.activeMenu.painted.lines.length)
    {
        bool color = shouldColorUi();
        string selLow = selectedChoice.toLower();
        foreach (i, line; s.activeMenu.painted.lines)
        {
            int row = s.activeMenu.lineRows[i];
            if (row < 1)
                continue;
            bool isSelected = false;
            if (selLow.length)
            {
                foreach (sp; s.activeMenu.painted.spans)
                {
                    if (sp.line == cast(int) i && sp.choiceKey.toLower() == selLow)
                    {
                        isSelected = true;
                        break;
                    }
                }
            }
            ed.rewriteRowInPlace(row, formatExpiredMenuLine(line, isSelected, s.globe, color));
        }
    }
    s.activeMenu = ActiveMenu.init;
}

private void restoreHoveredRow(ref Session s, LineEditor* ed)
{
    if (!s.activeMenu.active || s.activeMenu.hoveredSpan < 0 || !ed || !ed.active)
        return;
    int idx = s.activeMenu.hoveredSpan;
    if (idx < cast(int) s.activeMenu.painted.spans.length)
    {
        auto sp = s.activeMenu.painted.spans[idx];
        if (sp.line >= 0 && sp.line < cast(int) s.activeMenu.lineRows.length)
        {
            int row = s.activeMenu.lineRows[sp.line];
            if (row >= 1)
                ed.rewriteRowInPlace(row, s.activeMenu.painted.raw[sp.line]);
        }
    }
    s.activeMenu.hoveredSpan = -1;
}

private void updateMenuHover(ref Session s, LineEditor* ed, Key key)
{
    if (!s.activeMenu.active || !ed || !ed.active)
        return;
    int next = -1;
    foreach (idx, sp; s.activeMenu.painted.spans)
    {
        if (sp.line < 0 || sp.line >= cast(int) s.activeMenu.lineRows.length)
            continue;
        int row = s.activeMenu.lineRows[sp.line];
        if (row == key.row && key.col >= 1 && key.col <= sp.col1)
        {
            next = cast(int) idx;
            break;
        }
    }
    if (next == s.activeMenu.hoveredSpan)
        return;
    restoreHoveredRow(s, ed);
    if (next >= 0)
    {
        auto sp = s.activeMenu.painted.spans[next];
        int row = s.activeMenu.lineRows[sp.line];
        if (row >= 1)
        {
            bool osc = s.globe && stdinIsTty();
            ed.rewriteRowInPlace(row, formatHoveredMenuRow(sp, s.globe, osc, shouldColorUi()));
        }
        s.activeMenu.hoveredSpan = next;
    }
}

int runRepl(string outputLang, LocaleCatalog cat, string explicitLang = null, bool noMouse = false)
{
    Session s;
    s.cat = cat;
    s.packs = loadPacks();
    s.config = UserConfig.loadDefault();
    s.sessionToken = makeSessionToken();
    syncStartupLocale(s, explicitLang, osLocaleName());
    if (explicitLang.length)
        s.outputLang = outputLang;
    s.globe = globeOk();
    if (!stdinIsTty())
        return runBatch(s);
    LineEditor ed;
    ed.mouseEnabled = !noMouse;
    ed.colorUi = shouldColorUi();
    ed.dividerUnicode = dividerUnicodeOk();
    if (!ed.start())
        return runBatch(s);
    scope (exit)
    {
        expireActiveMenu(s, &ed);
        expireActivePreamble(s, &ed);
        ed.stop();
    }
    printWelcomeBanner(s.inputLang);
    bool quit;
    while (!quit)
    {
        s.menuSeq++;
        ed.enableMouse();
        ed.preamble = makePreamble(s.inputLang, s.globe, s.sessionToken, s.menuSeq);
        refreshHint(ed, s);
        ed.drawBlock();
        auto inputRow = ed.queryRow();
        if (inputRow > 1)
        {
            s.activePreambleRow = inputRow - 1;
            s.activePreambleCode = s.inputLang;
            rebuildHits(s, inputRow - 1, ed.preamble.cols, ed.consoleWidth());
        }
        ed.setHoverTracking(s.activeMenu.active);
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
                {
                    s.activePreambleRow = key.row - 1;
                    s.activePreambleCode = s.inputLang;
                    rebuildHits(s, key.row - 1, ed.preamble.cols, ed.consoleWidth());
                }
                continue;
            }
            if (key.kind == KeyKind.hover)
            {
                updateMenuHover(s, &ed, key);
                continue;
            }
            if (key.kind == KeyKind.wheelUp || key.kind == KeyKind.wheelDown)
            {
                restoreHoveredRow(s, &ed);
                ed.disableMouse();
                ed.tryNativeScroll(key.kind == KeyKind.wheelUp ? -3 : 3);
                continue;
            }
            if (key.kind == KeyKind.click)
            {
                if (!key.press)
                    continue;
                string[] argv;
                int spanIdx = -1;
                if (matchHit(s.hits, key, argv, spanIdx))
                {
                    string selectedChoice = null;
                    if (spanIdx >= 0 && s.activeMenu.active
                        && spanIdx < cast(int) s.activeMenu.painted.spans.length)
                    {
                        selectedChoice = s.activeMenu.painted.spans[spanIdx].choiceKey;
                    }
                    auto st = stashLine(ed.buf);
                    expireActiveMenu(s, &ed, selectedChoice);
                    expireActivePreamble(s, &ed);
                    ed.buf.setText(formatCanonical(argv));
                    ed.hint = null;
                    ed.redraw();
                    ed.commitLine();
                    s.hits = null;
                    auto cooked = needsCooked(argv);
                    if (cooked)
                        ed.leaveRaw();
                    runWords(s, argv, quit, &ed, true);
                    if (cooked)
                        ed.enterRaw();
                    restoreLine(ed.buf, st);
                    next = true;
                }
                continue;
            }
            // Re-enable mouse clicking when the user resumes typing/editing.
            ed.enableMouse();
            ed.setHoverTracking(s.activeMenu.active);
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
                expireActivePreamble(s, &ed);
                s.hits = null;
                auto cooked = needsCooked(words);
                if (cooked)
                    ed.leaveRaw();
                runWords(s, words, quit, &ed, false);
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
        runWords(s, words, quit, null, false);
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

private void runWords(ref Session s, string[] words, ref bool quit, LineEditor* ed, bool alreadyExpiredMenu)
{
    if (words.length == 0)
        return;
    if (words[0] == "exit")
    {
        if (!alreadyExpiredMenu)
            expireActiveMenu(s, ed);
        if (words.length > 1)
            stderr.writeln(uiFor(s.inputLang).exitNoArgs);
        else
            quit = true;
        return;
    }
    if (words[0] == "lang" || words[0] == "L")
    {
        runLang(s, words[1 .. $], ed, alreadyExpiredMenu);
        return;
    }
    if (!alreadyExpiredMenu)
        expireActiveMenu(s, ed);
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

private void runLang(ref Session s, string[] args, LineEditor* ed, bool alreadyExpiredMenu)
{
    import prohelp.intercept : classifyHelpArgs;

    auto full = ["lang"] ~ args;
    if (classifyHelpArgs(full).matched)
    {
        if (!alreadyExpiredMenu)
            expireActiveMenu(s, ed);
        presentSessionHelp(full, langHelpText, "lang.kdl", ed);
        return;
    }
    auto plan = planLang(args, s.cat, s.menu, s.inputLang);
    if (!alreadyExpiredMenu)
    {
        string picked = null;
        if (plan.kind == LangKind.region)
            picked = plan.region;
        else if (plan.kind == LangKind.switched)
            picked = plan.code;
        expireActiveMenu(s, ed, picked);
    }
    if (plan.kind == LangKind.usageError)
    {
        stderr.writeln(plan.message);
        return;
    }
    if (plan.kind == LangKind.switched)
    {
        s.inputLang = plan.code;
        s.outputLang = plan.code;
        s.config.inputLang = plan.code;
        s.menu = null;
        try
            s.config.save();
        catch (Exception e)
            stderr.writeln(uiFor(s.inputLang).couldNotSaveLang, e.msg);
    }
    if (plan.picks.length)
        s.menu = plan.picks;
    bool osc = s.globe && stdinIsTty();
    auto painted = renderLang(plan, s.cat, s.inputLang, s.globe, osc, s.sessionToken, s.menuSeq);
    foreach (i, line; painted.lines)
        writeln(stdinIsTty() ? painted.raw[i] : line);
    stdout.flush();
    if (plan.kind == LangKind.root || plan.kind == LangKind.region)
    {
        s.activeMenu = ActiveMenu(painted, null, -1, ed ? ed.consoleWidth() : 80, s.menuSeq, true);
    }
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
    if (s.activeMenu.active)
    {
        s.activeMenu.termCols = termCols;
        s.activeMenu.lineRows = computeMenuLineRows(s.activeMenu.painted, preambleRow, termCols);
        next ~= computeMenuHits(s.activeMenu.painted, preambleRow, termCols);
    }
    next ~= Hit(preambleRow, 1, preambleCols, ["lang"], -1);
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

private bool matchHit(Hit[] hits, Key key, out string[] argv, out int spanIdx)
{
    foreach (h; hits)
    {
        if (key.row == h.row && key.col >= h.col0 && key.col <= h.col1)
        {
            argv = h.argv;
            spanIdx = h.spanIdx;
            return true;
        }
    }
    spanIdx = -1;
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

private bool dividerUnicodeOk()
{
    import std.process : environment;

    version (Windows)
    {
        return environment.get("TERM", "") != "dumb";
    }
    else
    {
        return globeOk();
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
    import std.string : indexOf;

    assert(wrappedRowCount("", 80) == 1);
    assert(wrappedRowCount("hello", 80) == 1);
    assert(wrappedRowCount("12345678901", 10) == 2);
    assert(wrappedRowCount("中文测试字符串", 10) == 2); // 14 display cols

    Painted p;
    p.lines = ["Active language: en-US", "", "    1  Africa", "    2  Americas", "Click a region"];
    p.spans = [
        Span(2, 3, 13, ["lang", "Africa"], "  1  Africa", "Africa", "sos-lang:s=abc&m=1&cmd=Africa"),
        Span(3, 3, 15, ["lang", "Americas"], "  2  Americas", "Americas", "sos-lang:s=abc&m=1&cmd=Americas"),
    ];
    auto hits = computeMenuHits(p, 20, 80);
    assert(hits.length == 2);
    assert(hits[0].row == 15 && hits[0].argv == ["lang", "Africa"] && hits[0].spanIdx == 0);
    assert(hits[1].row == 16 && hits[1].argv == ["lang", "Americas"] && hits[1].spanIdx == 1);

    auto rows = computeMenuLineRows(p, 20, 80);
    assert(rows == [13, 14, 15, 16, 17]);

    auto clipped = computeMenuHits(p, 5, 80);
    assert(clipped.length == 1);
    assert(clipped[0].row == 1 && clipped[0].argv == ["lang", "Americas"]);

    assert(computeMenuLineRows(p, 3, 80).length == 0);
    assert(computeMenuHits(p, 3, 80).length == 0);

    // Hover row shows bold green checkmark.
    auto hov = formatHoveredMenuRow(p.spans[0], true, true, true);
    assert(hov.indexOf("\x1b[1;32m\u2713\x1b[0m ") == 0);
    assert(hov.indexOf("sos-lang:s=abc&m=1&cmd=Africa") > 0);

    // Expired rows strip OSC 8; selected option gets blended dim checkmark.
    auto expSel = formatExpiredMenuLine("  1  Americas", true, true, true);
    assert(expSel == "\x1b[2m\u2713 1  Americas\x1b[0m");
    assert(expSel.indexOf("\x1b]8;;") < 0);

    auto expUnsel = formatExpiredMenuLine("  2  Asia", false, true, true);
    assert(expUnsel == "\x1b[2m  2  Asia\x1b[0m");
    assert(expUnsel.indexOf("\x1b]8;;") < 0);
}
