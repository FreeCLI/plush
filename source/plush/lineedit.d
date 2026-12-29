module plush.lineedit;

import plush.keys;
import plush.linebuf;
import plush.preamble;

/// Raw line editor. Windows uses the console API with VT processing.
/// POSIX uses termios. Mouse clicks are SGR (DECSET 1000 + 1006).
/// Hover motion tracking (DECSET 1003) is enabled ONLY while an interactive
/// menu is open, and wheel events release ALL mouse capture immediately so
/// native terminal scrollback and text selection keep working smoothly.

struct LineEditor
{
    LineBuffer buf;
    History history;
    string hint;
    string prompt = "> ";
    Preamble preamble;
    Key[] queued;
    KeyDecoder decoder;
    ubyte[] ahead;
    bool active;
    bool mouseEnabled = true;
    bool mouseActive = false;
    bool hoverActive = false;
    bool colorUi = true;
    bool dividerUnicode = true;
    int lastWidth;

    version (Windows)
    {
        void* hin;
        void* hout;
        bool savedOrigWindows;
        uint origIn;
        uint origOut;
        uint origOutCp;
        uint origInCp;
        uint oldIn;
        uint oldOut;
        uint oldOutCp;
        uint oldInCp;
    }
    else
    {
        import core.sys.posix.termios : termios;

        termios oldTerm;
        bool haveTerm;
    }

    bool start()
    {
        if (active)
            return true;
        version (Windows)
            return startWindows();
        else
            return startPosix();
    }

    void stop()
    {
        if (active)
            leaveRaw(false);
        version (Windows)
        {
            if (savedOrigWindows && hout)
            {
                SetConsoleMode(hout, origOut);
                SetConsoleOutputCP(origOutCp);
                SetConsoleCP(origInCp);
                savedOrigWindows = false;
            }
        }
        active = false;
    }

    void enterRaw()
    {
        if (active)
            return;
        version (Windows)
            startWindows();
        else
            startPosix();
    }

    void leaveRaw(bool keepVtForChild = false)
    {
        if (!active)
            return;
        import std.stdio : stdout;

        stdout.write("\x1b[?1003l\x1b[?1000l\x1b[?1006l");
        stdout.flush();
        hoverActive = false;
        mouseActive = false;
        version (Windows)
            stopWindows(keepVtForChild);
        else
            stopPosix();
        active = false;
    }

    void enableMouse()
    {
        if (!active || !mouseEnabled || mouseActive)
            return;
        import std.stdio : stdout;

        stdout.write("\x1b[?1000h\x1b[?1006h");
        stdout.flush();
        mouseActive = true;
    }

    void disableMouse()
    {
        if (!mouseActive && !hoverActive)
            return;
        import std.stdio : stdout;

        stdout.write("\x1b[?1003l\x1b[?1000l\x1b[?1006l");
        stdout.flush();
        hoverActive = false;
        mouseActive = false;
    }

    /// Enable or disable SGR hover motion reporting (DECSET 1003).
    /// Scoped strictly to open interactive menus so normal shell idle stays quiet.
    void setHoverTracking(bool on)
    {
        if (!active)
            return;
        if (on && mouseEnabled && mouseActive && !hoverActive)
        {
            import std.stdio : stdout;

            stdout.write("\x1b[?1003h");
            stdout.flush();
            hoverActive = true;
        }
        else if (!on && hoverActive)
        {
            import std.stdio : stdout;

            stdout.write("\x1b[?1003l");
            stdout.flush();
            hoverActive = false;
        }
    }

    /// Scroll the Windows console viewport natively when backed by a scrollback
    /// buffer (legacy ConHost). Safe no-op in Windows Terminal ConPTY where
    /// the host emulator manages scrollback once mouse tracking is released.
    void tryNativeScroll(int deltaLines)
    {
        version (Windows)
        {
            if (!hout || deltaLines == 0)
                return;
            WinCsbi csbi;
            if (!GetConsoleScreenBufferInfo(hout, &csbi))
                return;
            int winH = cast(int)(csbi.srWindow.Bottom - csbi.srWindow.Top + 1);
            int bufH = cast(int) csbi.dwSize.Y;
            if (bufH <= winH)
                return;
            int newTop = cast(int) csbi.srWindow.Top + deltaLines;
            if (newTop < 0)
                newTop = 0;
            int maxTop = bufH - winH;
            if (newTop > maxTop)
                newTop = maxTop;
            if (newTop == csbi.srWindow.Top)
                return;
            WinSmallRect rect;
            rect.Left = csbi.srWindow.Left;
            rect.Right = csbi.srWindow.Right;
            rect.Top = cast(short) newTop;
            rect.Bottom = cast(short)(newTop + winH - 1);
            SetConsoleWindowInfo(hout, 1, &rect);
        }
    }

    int consoleWidth()
    {
        version (Windows)
        {
            if (hout)
            {
                WinCsbi csbi;
                if (GetConsoleScreenBufferInfo(hout, &csbi))
                {
                    int w = cast(int)(csbi.srWindow.Right - csbi.srWindow.Left + 1);
                    if (w > 0)
                        return w;
                }
            }
            return 80;
        }
        else
        {
            import core.sys.posix.sys.ioctl : ioctl, TIOCGWINSZ, winsize;
            import core.sys.posix.unistd : STDOUT_FILENO;

            winsize ws;
            if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0 && ws.ws_col > 0)
                return cast(int) ws.ws_col;
            return 80;
        }
    }

    int consoleHeight()
    {
        version (Windows)
        {
            if (hout)
            {
                WinCsbi csbi;
                if (GetConsoleScreenBufferInfo(hout, &csbi))
                {
                    int h = cast(int)(csbi.srWindow.Bottom - csbi.srWindow.Top + 1);
                    if (h > 0)
                        return h;
                }
            }
            return 24;
        }
        else
        {
            import core.sys.posix.sys.ioctl : ioctl, TIOCGWINSZ, winsize;
            import core.sys.posix.unistd : STDOUT_FILENO;

            winsize ws;
            if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0 && ws.ws_row > 0)
                return cast(int) ws.ws_row;
            return 24;
        }
    }

    /// Safely repaint a single visible viewport row without disturbing the cursor.
    /// No-op if `row` is scrolled outside `[1, consoleHeight()]`.
    void rewriteRowInPlace(int row, string content)
    {
        import std.stdio : stdout;

        if (!active || row < 1 || row > consoleHeight())
            return;
        stdout.write("\x1b7\x1b[" ~ colString(cast(size_t) row) ~ ";1H\x1b[2K" ~ content ~ "\x1b8");
        stdout.flush();
    }

    /// Clear from 1-based viewport `row` through the bottom of the screen.
    void clearFromRow(int row)
    {
        import std.stdio : stdout;

        if (!active || row < 1 || row > consoleHeight())
            return;
        stdout.write("\x1b[" ~ colString(cast(size_t) row) ~ ";1H\x1b[J");
        stdout.flush();
    }

    /// Writes the blank separator, hairline divider, preamble, prompt, and hint
    /// without checking prior cursor X (used after `clearFromRow`).
    void drawPromptBlockOnly()
    {
        import std.stdio : stdout;

        lastWidth = consoleWidth();
        if (colorUi)
            stdout.write("\x1b[0m");
        stdout.write("\n");
        stdout.write(formatPromptDivider(lastWidth, dividerUnicode, colorUi));
        stdout.write("\n");
        stdout.write(preamble.rendered);
        stdout.write("\n");
        stdout.write(prompt);
        stdout.write(buf.text);
        stdout.write("\x1b[K\n");
        writeHint();
        stdout.write("\x1b[K\x1b[1A");
        placeCursor();
        stdout.flush();
    }

    void drawBlock()
    {
        import std.stdio : stdout;

        version (Windows)
        {
            if (hout)
            {
                WinCsbi csbi;
                if (GetConsoleScreenBufferInfo(hout, &csbi) && csbi.dwCursorPosition.X > 0)
                    stdout.write("\n");
            }
        }
        drawPromptBlockOnly();
    }

    void redraw()
    {
        import std.stdio : stdout;

        stdout.write("\r");
        stdout.write(prompt);
        stdout.write(buf.text);
        stdout.write("\x1b[K");
        stdout.write("\x1b[1B\r");
        writeHint();
        stdout.write("\x1b[K\x1b[1A");
        placeCursor();
        stdout.flush();
    }

    /// Clear the hint row and move to the line under the command.
    void commitLine()
    {
        import std.stdio : stdout;

        stdout.write("\x1b[1B\r\x1b[K\x1b[1A");
        stdout.write("\r\x1b[" ~ colString(prompt.length + buf.columnsBeforeCursor() + 1) ~ "G");
        stdout.write("\n");
        stdout.flush();
    }

    /// Returns the 1-based viewport row of the cursor.
    /// On Windows, reads `GetConsoleScreenBufferInfo` directly (instant, zero
    /// stdin race with mouse-release reports!). On POSIX, falls back to CPR `\e[6n`.
    int queryRow()
    {
        version (Windows)
        {
            if (hout)
            {
                WinCsbi csbi;
                if (GetConsoleScreenBufferInfo(hout, &csbi))
                {
                    int row = cast(int)(csbi.dwCursorPosition.Y - csbi.srWindow.Top) + 1;
                    if (row >= 1)
                        return row;
                }
            }
        }
        import std.stdio : stdout;

        stdout.write("\x1b[6n");
        stdout.flush();
        int row = -1;
        foreach (_; 0 .. 8)
        {
            if (!waitReady(40))
                break;
            auto keys = pullReady();
            foreach (k; keys)
            {
                if (k.kind == KeyKind.position)
                    row = k.row;
                else
                    queued ~= k;
            }
            if (row != -1)
                break;
        }
        if (decoder.pending.length)
        {
            foreach (k; decoder.flush())
            {
                if (k.kind == KeyKind.position)
                    row = k.row;
                else
                    queued ~= k;
            }
        }
        return row;
    }

    Key readKey()
    {
        if (queued.length)
        {
            auto k = queued[0];
            queued = queued[1 .. $];
            return k;
        }
        for (;;)
        {
            if (ahead.length == 0 && decoder.pending.length == 0 && !waitReady(150))
            {
                int w = consoleWidth();
                if (w > 0 && lastWidth > 0 && w != lastWidth)
                {
                    lastWidth = w;
                    return Key(KeyKind.resize, 0, consoleHeight(), w, false);
                }
                continue;
            }
            ubyte b;
            if (!readByte(true, b))
                return Key(KeyKind.eof);
            auto keys = decoder.feed([b]);
            if (keys.length == 0 && decoder.pending.length && decoder.pending[0] == 0x1b)
            {
                if (waitReady(30))
                {
                    while (readByte(false, b))
                        keys ~= decoder.feed([b]);
                }
                keys ~= decoder.flush();
            }
            if (keys.length == 0)
                continue;
            if (keys.length > 1)
                queued ~= keys[1 .. $];
            return keys[0];
        }
    }

private:
    void writeHint()
    {
        import std.stdio : stdout;

        if (hint.length)
        {
            stdout.write("\x1b[2m");
            stdout.write(hint);
            stdout.write("\x1b[0m");
        }
    }

    void placeCursor()
    {
        import std.stdio : stdout;

        auto col = prompt.length + buf.columnsBeforeCursor() + 1;
        stdout.write("\r\x1b[" ~ colString(col) ~ "G");
    }

    Key[] pullReady()
    {
        Key[] keys;
        ubyte b;
        while (readByte(false, b))
            keys ~= decoder.feed([b]);
        // Do NOT flush an incomplete ESC sequence here; the outer wait loop
        // may still receive the remaining bytes of a CPR reply.
        return keys;
    }

    version (Windows)
    {
        bool startWindows()
        {
            hin = GetStdHandle(cast(uint)-10);
            hout = GetStdHandle(cast(uint)-11);
            if (!GetConsoleMode(hin, &oldIn) || !GetConsoleMode(hout, &oldOut))
                return false;
            oldOutCp = GetConsoleOutputCP();
            oldInCp = GetConsoleCP();
            if (!savedOrigWindows)
            {
                savedOrigWindows = true;
                origIn = oldIn;
                origOut = oldOut;
                origOutCp = oldOutCp;
                origInCp = oldInCp;
            }
            SetConsoleOutputCP(65001);
            SetConsoleCP(65001);
            uint inMode = oldIn;
            inMode &= ~(0x0001 | 0x0002 | 0x0004);
            inMode |= 0x0200;
            uint outMode = oldOut | 0x0004 | 0x0001 | 0x0002;
            if (!SetConsoleMode(hin, inMode) || !SetConsoleMode(hout, outMode))
            {
                SetConsoleOutputCP(oldOutCp);
                SetConsoleCP(oldInCp);
                return false;
            }
            active = true;
            lastWidth = consoleWidth();
            enableMouse();
            return true;
        }

        void stopWindows(bool keepVtForChild)
        {
            SetConsoleMode(hin, oldIn);
            // Keep ENABLE_VIRTUAL_TERMINAL_PROCESSING active for child CLIs so
            // greater-than-16-color stdout backgrounds render even on ConHost.
            SetConsoleMode(hout, keepVtForChild ? (oldOut | 0x0004) : (savedOrigWindows ? origOut : oldOut));
            SetConsoleOutputCP(oldOutCp);
            SetConsoleCP(oldInCp);
        }

        bool readByte(bool block, out ubyte b)
        {
            if (takeAhead(b))
                return true;
            if (!block && WaitForSingleObject(hin, 0) != 0)
                return false;
            wchar ch;
            uint n;
            if (!ReadConsoleW(hin, &ch, 1, &n, null) || n == 0)
                return false;
            dchar cp = ch;
            if (ch >= 0xD800 && ch <= 0xDBFF)
            {
                wchar low;
                uint n2;
                if (ReadConsoleW(hin, &low, 1, &n2, null) && n2 == 1 && low >= 0xDC00 && low <= 0xDFFF)
                    cp = 0x10000 + (((ch - 0xD800) << 10) | (low - 0xDC00));
            }
            return queueUtf8(cp, b);
        }

        bool waitReady(uint ms)
        {
            return WaitForSingleObject(hin, ms) == 0;
        }
    }
    else
    {
        bool startPosix()
        {
            import core.sys.posix.termios : TCSANOW, tcgetattr, tcsetattr;
            import core.sys.posix.unistd : STDIN_FILENO;

            if (tcgetattr(STDIN_FILENO, &oldTerm) != 0)
                return false;
            haveTerm = true;
            auto raw = oldTerm;
            raw.c_lflag &= ~(ECHO | ICANON);
            raw.c_cc[VMIN] = 1;
            raw.c_cc[VTIME] = 0;
            if (tcsetattr(STDIN_FILENO, TCSANOW, &raw) != 0)
                return false;
            active = true;
            lastWidth = consoleWidth();
            enableMouse();
            return true;
        }

        void stopPosix()
        {
            import core.sys.posix.termios : TCSANOW, tcsetattr;
            import core.sys.posix.unistd : STDIN_FILENO;

            if (haveTerm)
                tcsetattr(STDIN_FILENO, TCSANOW, &oldTerm);
        }

        bool readByte(bool block, out ubyte b)
        {
            import core.sys.posix.poll : POLLIN, poll, pollfd;
            import core.sys.posix.unistd : read, STDIN_FILENO;

            if (takeAhead(b))
                return true;
            if (!block)
            {
                pollfd pfd;
                pfd.fd = STDIN_FILENO;
                pfd.events = POLLIN;
                if (poll(&pfd, 1, 0) <= 0)
                    return false;
            }
            ubyte[1] buf;
            if (read(STDIN_FILENO, buf.ptr, 1) != 1)
                return false;
            b = buf[0];
            return true;
        }

        bool waitReady(uint ms)
        {
            import core.sys.posix.poll : POLLIN, poll, pollfd;
            import core.sys.posix.unistd : STDIN_FILENO;

            pollfd pfd;
            pfd.fd = STDIN_FILENO;
            pfd.events = POLLIN;
            return poll(&pfd, 1, cast(int) ms) > 0;
        }
    }

    bool takeAhead(out ubyte b)
    {
        if (ahead.length == 0)
            return false;
        b = ahead[0];
        ahead = ahead[1 .. $];
        return true;
    }

    bool queueUtf8(dchar cp, out ubyte b)
    {
        import std.utf : encode;

        char[4] tmp;
        auto len = encode(tmp, cp);
        if (len == 0)
            return false;
        b = cast(ubyte) tmp[0];
        if (len > 1)
            ahead = cast(ubyte[]) tmp[1 .. len].dup;
        return true;
    }
}

private string colString(size_t col)
{
    import std.conv : to;

    if (col < 1)
        col = 1;
    return to!string(col);
}

version (Windows)
{
    private struct WinCoord
    {
        short X;
        short Y;
    }

    private struct WinSmallRect
    {
        short Left;
        short Top;
        short Right;
        short Bottom;
    }

    private struct WinCsbi
    {
        WinCoord dwSize;
        WinCoord dwCursorPosition;
        ushort wAttributes;
        WinSmallRect srWindow;
        WinCoord dwMaximumWindowSize;
    }

    extern (Windows) nothrow @nogc
    {
        void* GetStdHandle(uint n);
        int GetConsoleMode(void* h, uint* mode);
        int SetConsoleMode(void* h, uint mode);
        int GetConsoleScreenBufferInfo(void* h, WinCsbi* info);
        int SetConsoleWindowInfo(void* h, int absolute, const(WinSmallRect)* rect);
        int ReadConsoleW(void* h, wchar* buf, uint n, uint* read, void* reserved);
        uint GetConsoleOutputCP();
        uint GetConsoleCP();
        int SetConsoleOutputCP(uint cp);
        int SetConsoleCP(uint cp);
        uint WaitForSingleObject(void* h, uint ms);
    }
}
else
{
    import core.sys.posix.termios : ECHO, ICANON, VMIN, VTIME;
}
