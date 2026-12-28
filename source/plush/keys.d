module plush.keys;

/// Byte decoder for raw console input: UTF-8, C0 controls, and xterm CSI
/// (arrows, home/end, delete, SGR mouse, cursor-position report).

enum KeyKind
{
    none,
    eof,
    character,
    enter,
    backspace,
    delete_,
    left,
    right,
    home,
    end,
    up,
    down,
    ctrlC,
    ctrlD,
    click,
    hover,
    wheelUp,
    wheelDown,
    /// CPR answer: `\e[<row>;<col>R`
    position,
    /// Terminal viewport width changed (`row` = height, `col` = new width).
    resize,
    unknown,
}

struct Key
{
    KeyKind kind;
    dchar ch;
    int row;
    int col;
    /// True when a mouse report is a press (`M`), false for a release (`m`).
    bool press;
}

struct KeyDecoder
{
    ubyte[] pending;

    Key[] feed(const(ubyte)[] more)
    {
        pending ~= more;
        return drain(false);
    }

    /// End a short wait. A lone Escape is dropped. A half-finished sequence
    /// becomes `unknown`.
    Key[] flush()
    {
        return drain(true);
    }

private:
    Key[] drain(bool force)
    {
        Key[] out_;
        while (pending.length)
        {
            if (pending[0] != 0x1b)
            {
                if (!popChar(out_))
                    break;
            }
            else if (!popEsc(out_, force))
            {
                break;
            }
        }
        return out_;
    }

    bool popChar(ref Key[] out_)
    {
        ubyte b = pending[0];
        if (b < 0x20 || b == 0x7f)
        {
            pending = pending[1 .. $];
            Key k;
            switch (b)
            {
            case 3:
                k.kind = KeyKind.ctrlC;
                break;
            case 4:
                k.kind = KeyKind.ctrlD;
                break;
            case 8:
            case 0x7f:
                k.kind = KeyKind.backspace;
                break;
            case '\r':
                k.kind = KeyKind.enter;
                if (pending.length && pending[0] == '\n')
                    pending = pending[1 .. $];
                break;
            case '\n':
                k.kind = KeyKind.enter;
                break;
            case '\t':
                k.kind = KeyKind.character;
                k.ch = '\t';
                break;
            default:
                k.kind = KeyKind.unknown;
                break;
            }
            out_ ~= k;
            return true;
        }
        size_t need = utf8Length(b);
        if (need == 0)
        {
            pending = pending[1 .. $];
            return true;
        }
        if (pending.length < need)
            return false;
        dchar ch = decodeUtf8(pending[0 .. need]);
        pending = pending[need .. $];
        if (ch == dchar.init)
            return true;
        out_ ~= Key(KeyKind.character, ch);
        return true;
    }

    bool popEsc(ref Key[] out_, bool force)
    {
        if (pending.length < 2)
        {
            if (!force)
                return false;
            pending = null;
            return true;
        }
        if (pending[1] == '[')
        {
            size_t i = 2;
            while (i < pending.length && (pending[i] < 0x40 || pending[i] > 0x7e))
                i++;
            if (i >= pending.length)
            {
                if (!force && pending.length < 64)
                    return false;
                pending = null;
                out_ ~= Key(KeyKind.unknown);
                return true;
            }
            string body = cast(string) pending[2 .. i].dup;
            char fin = cast(char) pending[i];
            pending = pending[i + 1 .. $];
            out_ ~= parseCsi(body, fin);
            return true;
        }
        if (pending[1] == 'O')
        {
            if (pending.length < 3)
            {
                if (!force)
                    return false;
                pending = null;
                out_ ~= Key(KeyKind.unknown);
                return true;
            }
            char fin = cast(char) pending[2];
            pending = pending[3 .. $];
            out_ ~= arrow(fin);
            return true;
        }
        pending = pending[2 .. $];
        out_ ~= Key(KeyKind.unknown);
        return true;
    }
}

Key parseCsi(string body, char fin) @safe pure
{
    if (fin == 'R')
    {
        int row, col;
        if (splitPair(body, row, col))
            return Key(KeyKind.position, 0, row, col, false);
    }
    if ((fin == 'M' || fin == 'm') && body.length && body[0] == '<')
    {
        int button, col, row;
        if (splitTriple(body[1 .. $], button, col, row))
        {
            if ((button & 64) != 0)
            {
                if (fin == 'M')
                    return Key((button & 1) == 0 ? KeyKind.wheelUp : KeyKind.wheelDown, 0, row, col, true);
                return Key(KeyKind.unknown);
            }
            if ((button & 32) != 0)
            {
                if (fin == 'M')
                    return Key(KeyKind.hover, 0, row, col, false);
                return Key(KeyKind.unknown);
            }
            if (button >= 32)
                return Key(KeyKind.unknown);
            if ((button & 3) != 0)
                return Key(KeyKind.unknown);
            return Key(KeyKind.click, 0, row, col, fin == 'M');
        }
    }
    if (fin == '~')
    {
        int n = leadingNumber(body);
        if (n == 3)
            return Key(KeyKind.delete_);
        if (n == 1 || n == 7)
            return Key(KeyKind.home);
        if (n == 4 || n == 8)
            return Key(KeyKind.end);
        return Key(KeyKind.unknown);
    }
    return arrow(fin);
}

Key arrow(char fin) @safe pure nothrow
{
    Key k;
    switch (fin)
    {
    case 'A':
        k.kind = KeyKind.up;
        break;
    case 'B':
        k.kind = KeyKind.down;
        break;
    case 'C':
        k.kind = KeyKind.right;
        break;
    case 'D':
        k.kind = KeyKind.left;
        break;
    case 'H':
        k.kind = KeyKind.home;
        break;
    case 'F':
        k.kind = KeyKind.end;
        break;
    default:
        k.kind = KeyKind.unknown;
        break;
    }
    return k;
}

private bool splitPair(string s, out int a, out int b) @safe pure
{
    import std.conv : to;
    import std.string : indexOf;

    auto i = s.indexOf(';');
    if (i <= 0 || i + 1 >= s.length)
        return false;
    try
    {
        a = to!int(s[0 .. i]);
        b = to!int(s[i + 1 .. $]);
    }
    catch (Exception)
    {
        return false;
    }
    return true;
}

private bool splitTriple(string s, out int a, out int b, out int c) @safe pure
{
    import std.array : split;
    import std.conv : to;

    auto p = s.split(';');
    if (p.length != 3)
        return false;
    try
    {
        a = to!int(p[0]);
        b = to!int(p[1]);
        c = to!int(p[2]);
    }
    catch (Exception)
    {
        return false;
    }
    return true;
}

private int leadingNumber(string s) @safe pure
{
    import std.conv : to;

    size_t i;
    while (i < s.length && s[i] >= '0' && s[i] <= '9')
        i++;
    if (i == 0)
        return -1;
    try
        return to!int(s[0 .. i]);
    catch (Exception)
        return -1;
}

private size_t utf8Length(ubyte b) @safe pure nothrow
{
    if (b < 0x80)
        return 1;
    if ((b & 0xE0) == 0xC0)
        return 2;
    if ((b & 0xF0) == 0xE0)
        return 3;
    if ((b & 0xF8) == 0xF0)
        return 4;
    return 0;
}

private dchar decodeUtf8(const(ubyte)[] s) @safe pure
{
    if (s.length == 0)
        return dchar.init;
    if (s[0] < 0x80)
        return s[0];
    if (s.length == 2 && (s[0] & 0xE0) == 0xC0 && (s[1] & 0xC0) == 0x80)
        return (s[0] & 0x1F) << 6 | (s[1] & 0x3F);
    if (s.length == 3 && (s[0] & 0xF0) == 0xE0 && (s[1] & 0xC0) == 0x80 && (s[2] & 0xC0) == 0x80)
        return (s[0] & 0x0F) << 12 | (s[1] & 0x3F) << 6 | (s[2] & 0x3F);
    if (s.length == 4 && (s[0] & 0xF8) == 0xF0 && (s[1] & 0xC0) == 0x80
        && (s[2] & 0xC0) == 0x80 && (s[3] & 0xC0) == 0x80)
        return (s[0] & 0x07) << 18 | (s[1] & 0x3F) << 12 | (s[2] & 0x3F) << 6 | (s[3] & 0x3F);
    return dchar.init;
}

unittest
{
    KeyDecoder d;
    auto keys = d.feed(cast(const(ubyte)[]) "a\r");
    assert(keys.length == 2);
    assert(keys[0].kind == KeyKind.character && keys[0].ch == 'a');
    assert(keys[1].kind == KeyKind.enter);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b[D\x1b[3~");
    assert(keys.length == 2);
    assert(keys[0].kind == KeyKind.left);
    assert(keys[1].kind == KeyKind.delete_);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b[1;5C");
    assert(keys.length == 1 && keys[0].kind == KeyKind.right);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b[<0;4;2M");
    assert(keys.length == 1);
    assert(keys[0].kind == KeyKind.click && keys[0].press);
    assert(keys[0].col == 4 && keys[0].row == 2);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b[<0;4;2m");
    assert(keys[0].kind == KeyKind.click && !keys[0].press);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b[<64;10;5M");
    assert(keys.length == 1 && keys[0].kind == KeyKind.wheelUp);
    assert(keys[0].col == 10 && keys[0].row == 5);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b[<65;10;5M");
    assert(keys.length == 1 && keys[0].kind == KeyKind.wheelDown);
    assert(keys[0].col == 10 && keys[0].row == 5);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b[<35;8;4M");
    assert(keys.length == 1 && keys[0].kind == KeyKind.hover);
    assert(keys[0].col == 8 && keys[0].row == 4);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b[9;1R");
    assert(keys[0].kind == KeyKind.position);
    assert(keys[0].row == 9 && keys[0].col == 1);

    d = KeyDecoder.init;
    keys = d.feed(cast(const(ubyte)[]) "\x1b");
    assert(keys.length == 0);
    keys = d.flush();
    assert(keys.length == 0);
    assert(d.pending.length == 0);

    d = KeyDecoder.init;
    keys = d.feed([3, 4, 8]);
    assert(keys[0].kind == KeyKind.ctrlC);
    assert(keys[1].kind == KeyKind.ctrlD);
    assert(keys[2].kind == KeyKind.backspace);
}
