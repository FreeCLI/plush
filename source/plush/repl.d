module plush.repl;

import std.stdio;

import plush.color;
import plush.components;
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
import plush.reloadcmd;

enum shellVersion = "0.5.1";

enum HitKind
{
    command,
    openDir,
}

struct Hit
{
    int row;
    int col0;
    int col1;
    string[] argv;
    /// Index into `ActiveMenu.painted.spans`, or `-1` for the prompt preamble.
    int spanIdx = -1;
    HitKind kind = HitKind.command;
    string targetPath;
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

struct ActiveComponent
{
    ComponentOutput output;
    string[] visibleLines;
    int renderedCols = 80;
    bool active;
}

struct Session
{
    LocaleCatalog cat;
    PackSet packs;
    UserConfig config;
    string inputLang;
    string outputLang;
    bool clicksEnabled = true;
    bool globe;
    string sessionToken;
    ulong menuSeq;
    int activePreambleRow = -1;
    string activePreambleCode;
    string activePreambleDisplayDir;
    bool dirHovered;
    Hit[] hits;
    /// Arguments printed by the last numbered `lang` list.
    string[] menu;
    /// Currently active interactive `lang` menu (invalidated & dimmed on exit/selection).
    ActiveMenu activeMenu;
    /// Most recent structured component output (eligible for live in-place resize reflow).
    ActiveComponent activeComp;
    /// Rolling history of structured component outputs emitted this session (capped at 32).
    ComponentOutput[] componentHistory;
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
string formatHoveredMenuRow(const Span sp, bool globe, bool osc, bool color, string bgSgr = "") @safe pure
{
    string check = color ? "\x1b[1;32m\u2713\x1b[0m " : (globe ? "\u2713 " : "* ");
    string body = (osc && sp.uri.length) ? osc8(sp.uri, sp.itemText) : sp.itemText;
    string row = (color && !osc) ? (check ~ "\x1b[1m" ~ body ~ "\x1b[0m") : (check ~ body);
    return bgSgr.length ? paintStdoutLine(row, bgSgr) : row;
}

/// Formats an expired menu line (NO OSC 8 link): selected option gets a blended
/// dim checkmark in the 2-col gutter; unselected rows fade softly into history.
string formatExpiredMenuLine(string visibleLine, bool isSelected, bool globe, bool color, string bgSgr = "") @safe pure
{
    string row;
    if (isSelected)
    {
        string body = visibleLine.length >= 2 && visibleLine[0 .. 2] == "  "
            ? visibleLine[2 .. $]
            : visibleLine;
        string mark = globe ? "\u2713 " : "+ ";
        row = !color ? (mark ~ body) : ("\x1b[2m" ~ mark ~ body ~ "\x1b[0m");
    }
    else
    {
        row = !color ? visibleLine : ("\x1b[2m" ~ visibleLine ~ "\x1b[0m");
    }
    return bgSgr.length ? paintStdoutLine(row, bgSgr) : row;
}

private PlushColorDepth currentColorDepth()
{
    return detectColorDepth(stdinIsTty());
}

private string currentSurfaceBgSgr(string bgHex = plushSurfaceBg)
{
    return bgSgrForHex(bgHex, currentColorDepth(), detectLightTheme());
}

private bool shouldColorUi()
{
    return detectColorDepth(stdinIsTty()) != PlushColorDepth.none;
}

private void writelnPainted(string line, string bgSgr)
{
    writeln(bgSgr.length ? paintStdoutLine(line, bgSgr) : line);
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
    auto bgSgr = currentSurfaceBgSgr();
    if (color)
    {
        writelnPainted("\x1b[1;36mPlush Shell\x1b[0m \x1b[2m(plush " ~ shellVersion ~ ")\x1b[0m — " ~ ui.welcomeTagline, bgSgr);
        writelnPainted("\x1b[2m" ~ ui.welcomeHint ~ "\x1b[0m", bgSgr);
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
            makeExpiredPreamble(s.activePreambleCode, s.globe, shouldColorUi(),
                s.activePreambleDisplayDir, s.clicksEnabled));
    }
    s.activePreambleRow = -1;
    s.dirHovered = false;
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
        auto bgSgr = currentSurfaceBgSgr();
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
            ed.rewriteRowInPlace(row, formatExpiredMenuLine(line, isSelected, s.globe, color, bgSgr));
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
                ed.rewriteRowInPlace(row, paintStdoutLine(s.activeMenu.painted.raw[sp.line], currentSurfaceBgSgr()));
        }
    }
    s.activeMenu.hoveredSpan = -1;
}

private void updateHover(ref Session s, LineEditor* ed, Key key)
{
    if (!ed || !ed.active)
        return;

    // Hover-only underline + file:/// link on the active preamble directory span.
    bool onDir = s.activePreambleRow >= 1
        && ed.preamble.dirCol0 > 0
        && key.row == s.activePreambleRow
        && key.col >= ed.preamble.dirCol0
        && key.col <= ed.preamble.dirCol1;
    if (onDir != s.dirHovered)
    {
        s.dirHovered = onDir;
        ed.rewriteRowInPlace(s.activePreambleRow,
            onDir ? ed.preamble.renderedDirHovered : ed.preamble.rendered);
    }

    if (!s.activeMenu.active)
        return;
    int next = -1;
    if (s.clicksEnabled)
    {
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
            ed.rewriteRowInPlace(row, formatHoveredMenuRow(sp, s.globe, osc, shouldColorUi(), currentSurfaceBgSgr()));
        }
        s.activeMenu.hoveredSpan = next;
    }
}

private string currentDirSafe()
{
    import std.file : FileException, getcwd;

    try
        return getcwd();
    catch (FileException)
        return "";
}

private void openInFileExplorer(string path)
{
    import std.process : ProcessException, spawnProcess;

    if (!path.length)
        return;
    try
    {
        version (Windows)
            spawnProcess(["explorer.exe", path]);
        else version (OSX)
            spawnProcess(["open", path]);
        else
            spawnProcess(["xdg-open", path]);
    }
    catch (ProcessException e)
    {
        stderr.writeln("plush: could not open folder: ", e.msg);
    }
}

private void runCd(ref Session s, string[] args)
{
    import std.file : FileException, chdir;
    import std.process : environment;

    string target;
    if (args.length == 0 || args[0] == "~")
    {
        version (Windows)
            target = environment.get("USERPROFILE", environment.get("HOME", ""));
        else
            target = environment.get("HOME", "");
    }
    else
    {
        target = args[0];
        if (target.length >= 2 && target[0] == '~' && (target[1] == '/' || target[1] == '\\'))
        {
            version (Windows)
                auto home = environment.get("USERPROFILE", environment.get("HOME", ""));
            else
                auto home = environment.get("HOME", "");
            if (home.length)
                target = home ~ target[1 .. $];
        }
    }
    if (!target.length)
        return;
    try
        chdir(target);
    catch (FileException e)
        stderr.writeln("plush: cd: ", e.msg);
}

int runRepl(string outputLang, LocaleCatalog cat, string explicitLang = null, bool noMouse = false)
{
    import std.process : environment;

    Session s;
    s.cat = cat;
    s.packs = loadPacks();
    s.config = UserConfig.loadDefault();
    s.clicksEnabled = resolveStartupClicks(s.config.clicksEnabled, noMouse, environment.get("PLUSH_CLICKS", ""));
    s.sessionToken = makeSessionToken();
    syncStartupLocale(s, explicitLang, osLocaleName());
    if (explicitLang.length)
        s.outputLang = outputLang;
    s.globe = globeOk();
    if (!stdinIsTty())
        return runBatch(s);
    LineEditor ed;
    ed.mouseEnabled = s.clicksEnabled;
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
    int prevPromptCols = ed.consoleWidth();
    while (!quit)
    {
        s.menuSeq++;
        ed.enableMouse();
        auto cwd = currentDirSafe();
        prevPromptCols = ed.consoleWidth();
        ed.preamble = makePreamble(s.inputLang, s.globe, s.sessionToken, s.menuSeq, cwd, prevPromptCols, ed.colorUi, s.clicksEnabled);
        s.activePreambleDisplayDir = ed.preamble.displayDir;
        s.dirHovered = false;
        refreshHint(ed, s);
        ed.drawBlock();
        auto inputRow = ed.queryRow();
        if (inputRow > 1)
        {
            s.activePreambleRow = inputRow - 1;
            s.activePreambleCode = s.inputLang;
            rebuildHits(s, inputRow - 1, ed.preamble, prevPromptCols);
        }
        ed.setHoverTracking(s.clicksEnabled && (s.activeMenu.active || ed.preamble.dirCol0 > 0));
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
                    rebuildHits(s, key.row - 1, ed.preamble, ed.consoleWidth());
                }
                continue;
            }
            if (key.kind == KeyKind.resize)
            {
                import std.array : replicate;

                int newW = key.col > 1 ? key.col : ed.consoleWidth();
                int curRow = ed.queryRow();
                int prevPromptRows = wrappedRowCount(ed.prompt ~ ed.buf.text, newW) - 1;
                if (prevPromptRows < 0)
                    prevPromptRows = 0;
                int prevPreambleRows = wrappedRowCount(ed.preamble.visible, newW);
                int prevDivLen = prevPromptCols > 1 ? prevPromptCols - 1 : 1;
                int prevDividerRows = wrappedRowCount(replicate("-", cast(size_t) prevDivLen), newW);
                enum int sepBlankRows = 1;
                int promptSpanRows = prevPromptRows + prevPreambleRows + prevDividerRows + sepBlankRows;

                ed.preamble = makePreamble(s.inputLang, s.globe, s.sessionToken, s.menuSeq,
                    currentDirSafe(), newW, ed.colorUi, s.clicksEnabled);
                s.activePreambleDisplayDir = ed.preamble.displayDir;
                s.dirHovered = false;

                if (s.activeComp.active && !s.activeMenu.active)
                {
                    int compRows = 0;
                    foreach (ln; s.activeComp.visibleLines)
                        compRows += wrappedRowCount(ln, newW);
                    int topRow = curRow - (promptSpanRows + compRows);
                    auto nextRendered = renderComponents(s.activeComp.output.blocks, newW, ed.dividerUnicode,
                        currentColorDepth(),
                        s.activeComp.output.backgroundColor.length ? s.activeComp.output.backgroundColor : plushSurfaceBg,
                        detectLightTheme());
                    if (topRow >= 1 && cast(int) nextRendered.raw.length + 5 < ed.consoleHeight())
                    {
                        ed.clearFromRow(topRow);
                        foreach (ln; nextRendered.raw)
                            writeln(ln);
                        stdout.flush();
                        s.activeComp.visibleLines = nextRendered.visible;
                        s.activeComp.renderedCols = newW;
                        ed.drawPromptBlockOnly();
                        auto r = ed.queryRow();
                        if (r > 1)
                        {
                            s.activePreambleRow = r - 1;
                            s.activePreambleCode = s.inputLang;
                            rebuildHits(s, r - 1, ed.preamble, newW);
                        }
                    }
                    else
                    {
                        s.activeComp.active = false;
                        int promptTopRow = curRow - promptSpanRows;
                        if (promptTopRow >= 1)
                        {
                            ed.clearFromRow(promptTopRow);
                            ed.drawPromptBlockOnly();
                            auto r = ed.queryRow();
                            if (r > 1)
                            {
                                s.activePreambleRow = r - 1;
                                s.activePreambleCode = s.inputLang;
                                rebuildHits(s, r - 1, ed.preamble, newW);
                            }
                        }
                    }
                }
                else if (!s.activeMenu.active)
                {
                    int promptTopRow = curRow - promptSpanRows;
                    if (promptTopRow >= 1)
                    {
                        ed.clearFromRow(promptTopRow);
                        ed.drawPromptBlockOnly();
                        auto r = ed.queryRow();
                        if (r > 1)
                        {
                            s.activePreambleRow = r - 1;
                            s.activePreambleCode = s.inputLang;
                            rebuildHits(s, r - 1, ed.preamble, newW);
                        }
                    }
                }
                prevPromptCols = newW;
                ed.setHoverTracking(s.clicksEnabled && (s.activeMenu.active || ed.preamble.dirCol0 > 0));
                continue;
            }
            if (key.kind == KeyKind.hover)
            {
                updateHover(s, &ed, key);
                continue;
            }
            if (key.kind == KeyKind.wheelUp || key.kind == KeyKind.wheelDown)
            {
                restoreHoveredRow(s, &ed);
                if (s.dirHovered && s.activePreambleRow >= 1)
                {
                    s.dirHovered = false;
                    ed.rewriteRowInPlace(s.activePreambleRow, ed.preamble.rendered);
                }
                ed.disableMouse();
                ed.tryNativeScroll(key.kind == KeyKind.wheelUp ? -3 : 3);
                continue;
            }
            if (key.kind == KeyKind.click)
            {
                if (!key.press)
                    continue;
                Hit matched;
                if (matchHit(s.hits, key, matched))
                {
                    if (matched.kind == HitKind.openDir)
                    {
                        openInFileExplorer(matched.targetPath);
                        continue;
                    }
                    string[] argv = matched.argv;
                    int spanIdx = matched.spanIdx;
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
                        ed.leaveRaw(true);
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
            ed.setHoverTracking(s.clicksEnabled && (s.activeMenu.active || ed.preamble.dirCol0 > 0));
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
                    ed.leaveRaw(true);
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
    if (words[0] == "exit" || words[0] == "lang" || words[0] == "L" || words[0] == "cd"
        || words[0] == "ui" || words[0] == "settings" || words[0] == "clicks" || words[0] == "click"
        || words[0] == "reload" || isEnvReloadInvocation(words))
        return false;
    if (canHandleStructuredLs(words))
        return false;
    if (words[0] == "-version" || words[0] == "-lang")
        return false;
    if (classifyHelpArgs(["plush"] ~ words).matched)
        return false;
    return true;
}

private void emitComponentOutput(ref Session s, ComponentOutput comp, LineEditor* ed)
{
    if (s.componentHistory.length >= 32)
        s.componentHistory = s.componentHistory[1 .. $];
    s.componentHistory ~= comp;
    if (!stdinIsTty())
    {
        write(comp.plainFallback);
        stdout.flush();
        s.activeComp = ActiveComponent.init;
        return;
    }
    int width = ed ? ed.consoleWidth() : 80;
    auto depth = currentColorDepth();
    string bgHex = comp.backgroundColor.length ? comp.backgroundColor : plushSurfaceBg;
    auto rc = renderComponents(comp.blocks, width, dividerUnicodeOk(), depth, bgHex, detectLightTheme());
    foreach (ln; rc.raw)
        writeln(ln);
    stdout.flush();
    s.activeComp = ActiveComponent(comp, rc.visible, width, true);
}

private void runReloadBuiltin(ref Session s, string[] args, LineEditor* ed)
{
    auto opts = parseReloadArgs(args);
    if (opts.error.length)
    {
        stderr.writeln(opts.error);
        return;
    }
    auto res = executeInProcessReload(opts);
    if (opts.asJson)
    {
        s.activeComp.active = false;
        writeln(reloadResultToJson(res, opts.diffOnly));
        stdout.flush();
        return;
    }
    if (opts.quiet && !opts.diffOnly)
        return;
    emitComponentOutput(s, buildReloadComponent(res, opts.diffOnly), ed);
}

private void runUi(ref Session s, string[] args, LineEditor* ed)
{
    if (args.length == 0 || args[0] == "demo")
    {
        emitComponentOutput(s, buildDemoComponent(), ed);
        return;
    }
    if (args[0] == "reflow")
    {
        if (s.componentHistory.length == 0)
        {
            ComponentOutput emptyOut;
            emptyOut.command = "ui reflow";
            ComponentBlock n;
            n.kind = ComponentKind.notice;
            n.tone = "info";
            n.body = "No structured outputs recorded yet. Run ls or ui demo.";
            emptyOut.blocks = [n];
            emptyOut.plainFallback = renderPlainFallback(emptyOut.blocks);
            emitComponentOutput(s, emptyOut, ed);
            return;
        }
        emitComponentOutput(s, s.componentHistory[$ - 1], ed);
        return;
    }
    if (args[0] == "raw")
    {
        s.activeComp.active = false;
        if (s.componentHistory.length == 0)
        {
            stderr.writeln("plush: ui raw: no component output recorded yet");
            return;
        }
        write(s.componentHistory[$ - 1].plainFallback);
        stdout.flush();
        return;
    }
    if (args[0] == "json")
    {
        s.activeComp.active = false;
        if (s.componentHistory.length == 0)
        {
            stderr.writeln("plush: ui json: no component output recorded yet");
            return;
        }
        write(serializeComponentJsonl(s.componentHistory[$ - 1].blocks));
        stdout.flush();
        return;
    }
    if (args[0] == "history")
    {
        emitComponentOutput(s, buildHistoryComponent(s.componentHistory), ed);
        return;
    }
    s.activeComp.active = false;
    stderr.writeln("plush: ui: expected demo, reflow, raw, json, or history");
}

private void runWords(ref Session s, string[] words, ref bool quit, LineEditor* ed, bool alreadyExpiredMenu)
{
    if (words.length == 0)
        return;
    if (words[0] == "exit")
    {
        s.activeComp.active = false;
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
        s.activeComp.active = false;
        runLang(s, words[1 .. $], ed, alreadyExpiredMenu);
        return;
    }
    if (words[0] == "settings")
    {
        runSettings(s, words[1 .. $], ed, alreadyExpiredMenu);
        return;
    }
    if (words[0] == "clicks" || words[0] == "click")
    {
        runClicks(s, words[1 .. $], ed);
        return;
    }
    if (!alreadyExpiredMenu)
        expireActiveMenu(s, ed);
    if (words[0] == "reload")
    {
        runReloadBuiltin(s, words[1 .. $], ed);
        return;
    }
    if (isEnvReloadInvocation(words))
    {
        runReloadBuiltin(s, words[2 .. $], ed);
        return;
    }
    if (words[0] == "ui")
    {
        runUi(s, words[1 .. $], ed);
        return;
    }
    if (canHandleStructuredLs(words))
    {
        emitComponentOutput(s, buildLsComponent(words), ed);
        return;
    }
    s.activeComp.active = false;
    if (words[0] == "cd")
    {
        runCd(s, words[1 .. $]);
        return;
    }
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
    runExternal(s, words, ed);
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
    bool osc = s.globe && stdinIsTty() && s.clicksEnabled;
    auto painted = renderLang(plan, s.cat, s.inputLang, s.globe, osc, s.sessionToken, s.menuSeq);
    auto bgSgr = stdinIsTty() ? currentSurfaceBgSgr() : "";
    foreach (i, line; painted.lines)
        writeln(stdinIsTty() ? paintStdoutLine(painted.raw[i], bgSgr) : line);
    stdout.flush();
    if (plan.kind == LangKind.root || plan.kind == LangKind.region)
    {
        s.activeMenu = ActiveMenu(painted, null, -1, ed ? ed.consoleWidth() : 80, s.menuSeq, true);
    }
}

Painted renderSettingsMenu(string activeLang, bool clicksEnabled, bool globe, bool osc,
    string sessionToken, ulong seq) @safe pure
{
    import std.conv : to;

    Painted p;
    string langIcon = globe ? "\U0001F310 " : "";
    string clickIcon = globe ? "\U0001F5B1 " : "";
    string langLabel = "  1  " ~ langIcon ~ "Language   " ~ activeLang;
    string clickState = clicksEnabled ? "On" : "Off";
    string clickLabel = "  2  " ~ clickIcon ~ "Clicks     " ~ clickState;

    p.lines = [
        "Plush Shell Settings:",
        "",
        langLabel,
        clickLabel,
        "",
        clicksEnabled
            ? "Click a setting, or type: settings <number>, lang, or clicks on|off."
            : "Type: settings <number>, lang, or clicks on|off (env: PLUSH_CLICKS=0|1).",
    ];
    p.raw = p.lines.dup;

    if (osc && clicksEnabled)
    {
        string base = sessionToken.length
            ? ("sos-settings:s=" ~ sessionToken ~ "&m=" ~ seq.to!string)
            : "sos-settings:";
        string langItem = langLabel[2 .. $];
        string langUri = base ~ "&cmd=lang";
        p.raw[2] = "  " ~ osc8(langUri, langItem);
        p.spans ~= Span(2, 3, displayWidth(langLabel), ["lang"], langItem, "language", langUri);

        string clickItem = clickLabel[2 .. $];
        string clickUri = base ~ "&cmd=clicks";
        p.raw[3] = "  " ~ osc8(clickUri, clickItem);
        p.spans ~= Span(3, 3, displayWidth(clickLabel), ["clicks", "toggle"], clickItem, "clicks", clickUri);
    }
    return p;
}

private void runSettings(ref Session s, string[] args, LineEditor* ed, bool alreadyExpiredMenu)
{
    import std.string : toLower;

    if (args.length > 0)
    {
        string choice = args[0].toLower();
        if (choice == "1" || choice == "lang" || choice == "language")
        {
            if (!alreadyExpiredMenu)
                expireActiveMenu(s, ed, "language");
            runLang(s, null, ed, true);
            return;
        }
        if (choice == "2" || choice == "clicks" || choice == "click")
        {
            if (!alreadyExpiredMenu)
                expireActiveMenu(s, ed, "clicks");
            runClicks(s, ["toggle"], ed);
            return;
        }
        if (!alreadyExpiredMenu)
            expireActiveMenu(s, ed);
        stderr.writeln("plush: settings: expected 1, 2, lang, or clicks");
        return;
    }
    if (!alreadyExpiredMenu)
        expireActiveMenu(s, ed);
    bool osc = s.globe && stdinIsTty() && s.clicksEnabled;
    auto painted = renderSettingsMenu(s.inputLang, s.clicksEnabled, s.globe, osc, s.sessionToken, s.menuSeq);
    auto bgSgr = stdinIsTty() ? currentSurfaceBgSgr() : "";
    foreach (i, line; painted.lines)
        writeln(stdinIsTty() ? paintStdoutLine(painted.raw[i], bgSgr) : line);
    stdout.flush();
    if (s.clicksEnabled)
        s.activeMenu = ActiveMenu(painted, null, -1, ed ? ed.consoleWidth() : 80, s.menuSeq, true);
}

private void runClicks(ref Session s, string[] args, LineEditor* ed)
{
    import std.string : toLower;

    if (args.length == 0 || args[0].toLower() == "status")
    {
        auto bgSgr = stdinIsTty() ? currentSurfaceBgSgr() : "";
        writelnPainted("Clickable links: " ~ (s.clicksEnabled ? "On" : "Off"), bgSgr);
        writelnPainted("Use: clicks on | clicks off | clicks toggle  (env: PLUSH_CLICKS=0|1)", bgSgr);
        stdout.flush();
        return;
    }
    string arg = args[0].toLower();
    if (arg == "on" || arg == "true" || arg == "1" || arg == "enable")
        s.clicksEnabled = true;
    else if (arg == "off" || arg == "false" || arg == "0" || arg == "disable")
        s.clicksEnabled = false;
    else if (arg == "toggle")
        s.clicksEnabled = !s.clicksEnabled;
    else
    {
        stderr.writeln("plush: clicks: expected on, off, toggle, or status");
        return;
    }
    s.config.clicksEnabled = s.clicksEnabled;
    try
        s.config.save();
    catch (Exception e)
        stderr.writeln("plush: could not save clicks setting: ", e.msg);
    if (ed && ed.active)
    {
        ed.mouseEnabled = s.clicksEnabled;
        if (s.clicksEnabled)
            ed.enableMouse();
        else
            ed.disableMouse();
    }
    writelnPainted("Clickable links: " ~ (s.clicksEnabled ? "On" : "Off"), stdinIsTty() ? currentSurfaceBgSgr() : "");
    stdout.flush();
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
        ed.leaveRaw(true);
        resume = true;
    }
    scope (exit)
    {
        if (resume)
            ed.enterRaw();
    }
    presentHelp(args, sdl, label);
}

private void rebuildHits(ref Session s, int preambleRow, const Preamble preamble, int termCols)
{
    if (!s.clicksEnabled)
    {
        s.hits = null;
        return;
    }
    Hit[] next;
    if (s.activeMenu.active)
    {
        s.activeMenu.termCols = termCols;
        s.activeMenu.lineRows = computeMenuLineRows(s.activeMenu.painted, preambleRow, termCols);
        next ~= computeMenuHits(s.activeMenu.painted, preambleRow, termCols);
    }
    next ~= Hit(preambleRow, 1, preamble.cols, ["settings"], -1, HitKind.command, null);
    if (preamble.dirCol0 > 0 && preamble.cwd.length)
        next ~= Hit(preambleRow, preamble.dirCol0, preamble.dirCol1, null, -1, HitKind.openDir, preamble.cwd);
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

private bool matchHit(Hit[] hits, Key key, out Hit matched)
{
    foreach (h; hits)
    {
        if (key.row == h.row && key.col >= h.col0 && key.col <= h.col1)
        {
            matched = h;
            return true;
        }
    }
    matched = Hit.init;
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

/// Injects `--color=auto` for well-known color-capable commands (e.g. `ls`
/// from uutils/GNU coreutils) when running interactively with color enabled.
string[] augmentColorArgs(string[] words, bool tty, bool color) @safe pure
{
    import std.algorithm.searching : canFind, endsWith;
    import std.string : toLower;

    if (!tty || !color || words.length == 0)
        return words;

    string name = words[0];
    foreach_reverse (i; 0 .. name.length)
    {
        if (name[i] == '/' || name[i] == '\\')
        {
            name = name[i + 1 .. $];
            break;
        }
    }
    name = name.toLower();
    if (name.endsWith(".exe"))
        name = name[0 .. $ - 4];

    static immutable string[] colorCmds = ["ls", "dir", "vdir", "grep", "egrep", "fgrep", "diff"];
    if (!colorCmds.canFind(name))
        return words;

    foreach (w; words[1 .. $])
    {
        if (w == "--")
            break;
        if (w == "--color" || (w.length > 8 && w[0 .. 8] == "--color=")
            || w == "-f" || w == "-h" || w == "--help" || w == "--version")
            return words;
    }
    return [words[0], "--color=auto"] ~ words[1 .. $];
}

private string[string] externalColorEnv(bool tty, PlushColorDepth depth)
{
    import std.process : environment;

    string[string] env;
    if (!tty || depth == PlushColorDepth.none || environment.get("NO_COLOR", "").length > 0)
        return env;
    if (depth == PlushColorDepth.ansi16)
    {
        // Never fake TrueColor or 256-color in 16-color mode; propagate restriction to ProHelp children.
        if (environment.get("PROHELP_COLOR_MODE", "").length == 0)
            env["PROHELP_COLOR_MODE"] = "16";
        return env;
    }
    auto term = environment.get("TERM", "");
    if (!term.length || term == "dumb")
        env["TERM"] = "xterm-256color";
    if (depth == PlushColorDepth.truecolor && !environment.get("COLORTERM", "").length)
        env["COLORTERM"] = "truecolor";
    if (depth == PlushColorDepth.ansi256 && environment.get("PROHELP_COLOR_MODE", "").length == 0)
        env["PROHELP_COLOR_MODE"] = "256";
    if (!environment.get("CLICOLOR", "").length)
        env["CLICOLOR"] = "1";
    if (!environment.get("LS_COLORS", "").length)
        env["LS_COLORS"] = "di=38;2;118;166;189:ln=38;2;112;174;178:ex=38;2;130;191;158:fi=38;2;207;214;222:or=38;2;196;126;124:mi=38;2;196;126;124:pi=38;2;186;168;122:so=38;2;166;142;184:bd=38;2;186;168;122:cd=38;2;186;168;122";
    return env;
}

private void runExternal(ref Session s, string[] words, LineEditor* ed)
{
    import core.time : MonoTime;
    import std.conv : to;
    import std.file : FileException, exists, readText, remove, tempDir;
    import std.format : format;
    import std.path : buildPath;
    import std.process : Config, ProcessException, spawnProcess, thisProcessID, wait;

    bool tty = stdinIsTty();
    auto depth = detectColorDepth(tty);
    bool color = depth != PlushColorDepth.none;
    auto cmdArgs = augmentColorArgs(words, tty, color);
    auto envOverlay = externalColorEnv(tty, depth);
    envOverlay["PLUSH_SESSION"] = "1";
    string streamPath;
    if (tty)
    {
        streamPath = buildPath(tempDir(), format("plush-ui-%d-%d.jsonl", thisProcessID, MonoTime.currTime.ticks));
        envOverlay["FREECLI_UI_PROTOCOL"] = componentProtocolVersion.to!string;
        envOverlay["FREECLI_UI_STREAM"] = streamPath;
        envOverlay["FREECLI_UI_COLS"] = (ed ? ed.consoleWidth() : 80).to!string;
    }
    void cleanupStream()
    {
        if (streamPath.length)
        {
            try
            {
                if (exists(streamPath))
                    remove(streamPath);
            }
            catch (FileException)
            {
            }
        }
    }
    scope (exit) cleanupStream();
    try
    {
        auto pid = envOverlay.length
            ? spawnProcess(cmdArgs, stdin, stdout, stderr, envOverlay, Config.none)
            : spawnProcess(cmdArgs);
        wait(pid);
    }
    catch (ProcessException e)
    {
        stderr.writeln("plush: ", e.msg);
        return;
    }
    if (tty && color)
    {
        stdout.write("\x1b[0m");
        stdout.flush();
    }
    if (streamPath.length && exists(streamPath))
    {
        try
        {
            string surfaceBg;
            auto blocks = parseComponentStream(readText(streamPath), surfaceBg);
            if (blocks.length > 0)
            {
                ComponentOutput comp;
                comp.command = formatCanonical(words);
                comp.backgroundColor = surfaceBg;
                comp.blocks = blocks;
                comp.plainFallback = renderPlainFallback(blocks);
                emitComponentOutput(s, comp, ed);
            }
        }
        catch (Exception)
        {
        }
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

    // Color protocol augmentation for `ls` and friends.
    assert(augmentColorArgs(["ls"], true, true) == ["ls", "--color=auto"]);
    assert(augmentColorArgs(["ls", "-la"], true, true) == ["ls", "--color=auto", "-la"]);
    assert(augmentColorArgs([`C:\Program Files\coreutils\bin\ls.exe`, "-l"], true, true)
        == [`C:\Program Files\coreutils\bin\ls.exe`, "--color=auto", "-l"]);
    assert(augmentColorArgs(["ls", "--color=never"], true, true) == ["ls", "--color=never"]);
    assert(augmentColorArgs(["ls", "-f"], true, true) == ["ls", "-f"]);
    assert(augmentColorArgs(["ls", "--help"], true, true) == ["ls", "--help"]);
    assert(augmentColorArgs(["ls"], false, true) == ["ls"]);
    assert(augmentColorArgs(["git", "status"], true, true) == ["git", "status"]);

    // Settings menu: OSC 8 links present when clicksEnabled, omitted when off.
    auto smOn = renderSettingsMenu("en-US", true, true, true, "tok", 3);
    assert(smOn.lines[2].indexOf("Language") > 0 && smOn.lines[2].indexOf("en-US") > 0);
    assert(smOn.lines[3].indexOf("Clicks") > 0 && smOn.lines[3].indexOf("On") > 0);
    assert(smOn.spans.length == 2);
    assert(smOn.raw[2].indexOf("sos-settings:s=tok&m=3&cmd=lang") > 0);
    assert(smOn.raw[3].indexOf("sos-settings:s=tok&m=3&cmd=clicks") > 0);

    auto smOff = renderSettingsMenu("en-US", false, true, true, "tok", 3);
    assert(smOff.lines[3].indexOf("Off") > 0);
    assert(smOff.spans.length == 0);
    assert(smOff.raw[2].indexOf("\x1b]8;;") < 0);
    assert(smOff.raw[3].indexOf("\x1b]8;;") < 0);

    // externalColorEnv never leaks COLORTERM=truecolor in 16-color or 256-color mode.
    {
        import std.process : environment;
        auto savedNc = environment.get("NO_COLOR", "");
        auto savedPh = environment.get("PROHELP_COLOR_MODE", "");
        auto savedCt = environment.get("COLORTERM", "");
        auto savedTerm = environment.get("TERM", "");
        scope (exit)
        {
            if (savedNc.length) environment["NO_COLOR"] = savedNc; else environment.remove("NO_COLOR");
            if (savedPh.length) environment["PROHELP_COLOR_MODE"] = savedPh; else environment.remove("PROHELP_COLOR_MODE");
            if (savedCt.length) environment["COLORTERM"] = savedCt; else environment.remove("COLORTERM");
            if (savedTerm.length) environment["TERM"] = savedTerm; else environment.remove("TERM");
        }
        environment.remove("NO_COLOR");
        environment.remove("PROHELP_COLOR_MODE");
        environment.remove("COLORTERM");
        environment["TERM"] = "vt100";
        auto env16 = externalColorEnv(true, PlushColorDepth.ansi16);
        assert(("COLORTERM" in env16) is null);
        assert(("TERM" in env16) is null);
        assert(("PROHELP_COLOR_MODE" in env16) !is null && env16["PROHELP_COLOR_MODE"] == "16");
        auto env256 = externalColorEnv(true, PlushColorDepth.ansi256);
        assert(("COLORTERM" in env256) is null);
        assert(("PROHELP_COLOR_MODE" in env256) !is null && env256["PROHELP_COLOR_MODE"] == "256");
        assert(externalColorEnv(true, PlushColorDepth.none).length == 0);
    }
}
