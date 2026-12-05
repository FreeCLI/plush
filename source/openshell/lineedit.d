module openshell.lineedit;

import openshell.keys;
import openshell.linebuf;
import openshell.preamble;

/// Raw line editor. Windows uses the console API with VT processing.
/// POSIX uses termios. Mouse clicks are SGR (DECSET 1000 + 1006).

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

    version (Windows)
    {
        void* hin;
        void* hout;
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
        if (!active)
            return;
        leaveRaw();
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

    void leaveRaw()
    {
        if (!active)
            return;
        import std.stdio : stdout;

        stdout.write("\x1b[?1000l\x1b[?1006l");
        stdout.flush();
        version (Windows)
            stopWindows();
        else
            stopPosix();
        active = false;
    }

    void drawBlock()
    {
        import std.stdio : stdout;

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
        stdout.write("\r\x1b[" ~ colString(prompt.length + buf.text.length + 1) ~ "G");
        stdout.write("\n");
        stdout.flush();
    }

    /// Ask the terminal which row the cursor is on. -1 if it does not answer.
    int queryRow()
    {
        import std.stdio : stdout;

        stdout.write("\x1b[6n");
        stdout.flush();
        int row = -1;
        foreach (_; 0 .. 6)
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
        if (decoder.pending.length)
        {
            while (readByte(false, b))
                keys ~= decoder.feed([b]);
            keys ~= decoder.flush();
        }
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
            mouseOn();
            return true;
        }

        void stopWindows()
        {
            SetConsoleMode(hin, oldIn);
            SetConsoleMode(hout, oldOut);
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
            mouseOn();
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

    void mouseOn()
    {
        import std.stdio : stdout;

        stdout.write("\x1b[?1000h\x1b[?1006h");
        stdout.flush();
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
    extern (Windows) nothrow @nogc
    {
        void* GetStdHandle(uint n);
        int GetConsoleMode(void* h, uint* mode);
        int SetConsoleMode(void* h, uint mode);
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
