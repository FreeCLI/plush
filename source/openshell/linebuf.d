module openshell.linebuf;

/// Editable command line and the push-line stash (zsh push-line).
/// The cursor is a dchar index, so a multibyte character is one cell to edit.

struct LineBuffer
{
    dchar[] data;
    size_t cursor;

    this(string text)
    {
        setText(text);
    }

    void setText(string text)
    {
        import std.utf : byDchar;

        data = null;
        foreach (dchar c; text.byDchar)
            data ~= c;
        cursor = data.length;
    }

    void clear()
    {
        data = null;
        cursor = 0;
    }

    bool empty() const
    {
        return data.length == 0;
    }

    string text() const
    {
        import std.conv : to;

        return data.to!string;
    }

    void insert(dchar c)
    {
        data = data[0 .. cursor] ~ c ~ data[cursor .. $];
        cursor++;
    }

    void backspace()
    {
        if (cursor == 0)
            return;
        data = data[0 .. cursor - 1] ~ data[cursor .. $];
        cursor--;
    }

    void deleteForward()
    {
        if (cursor >= data.length)
            return;
        data = data[0 .. cursor] ~ data[cursor + 1 .. $];
    }

    void moveLeft()
    {
        if (cursor > 0)
            cursor--;
    }

    void moveRight()
    {
        if (cursor < data.length)
            cursor++;
    }

    void moveHome()
    {
        cursor = 0;
    }

    void moveEnd()
    {
        cursor = data.length;
    }

    /// Display columns before the cursor. ASCII is 1. The globe and other
    /// non-BMP characters are 2 (provisional width).
    int columnsBeforeCursor() const
    {
        int n;
        foreach (i, dchar c; data)
        {
            if (i >= cursor)
                break;
            n += charColumns(c);
        }
        return n;
    }
}

int charColumns(dchar c) @safe pure nothrow
{
    if (c == '\t')
        return 1;
    if (c > 0xFFFF)
        return 2;
    return 1;
}

struct LineStash
{
    string text;
    size_t cursor;
}

LineStash stashLine(LineBuffer buf)
{
    if (buf.cursor > buf.data.length)
        buf.cursor = buf.data.length;
    return LineStash(buf.text, buf.cursor);
}

void restoreLine(ref LineBuffer buf, LineStash stash)
{
    buf.setText(stash.text);
    if (stash.cursor <= buf.data.length)
        buf.cursor = stash.cursor;
}

/// Up/down history. `pos == items.length` means the live draft.
struct History
{
    string[] items;
    string draft;
    size_t pos;

    void reset()
    {
        pos = items.length;
        draft = null;
    }

    void push(string line)
    {
        if (line.length == 0)
            return;
        if (items.length && items[$ - 1] == line)
        {
            pos = items.length;
            return;
        }
        items ~= line;
        pos = items.length;
    }

    bool up(ref LineBuffer buf)
    {
        if (items.length == 0)
            return false;
        if (pos == items.length)
            draft = buf.text;
        if (pos == 0)
            return false;
        pos--;
        buf.setText(items[pos]);
        return true;
    }

    bool down(ref LineBuffer buf)
    {
        if (pos >= items.length)
            return false;
        pos++;
        if (pos == items.length)
            buf.setText(draft);
        else
            buf.setText(items[pos]);
        return true;
    }
}

unittest
{
    LineBuffer buf;
    buf.insert('e');
    buf.insert('c');
    buf.insert('h');
    buf.insert('o');
    assert(buf.text == "echo");
    buf.moveLeft();
    buf.backspace();
    assert(buf.text == "eco");
    buf.moveHome();
    buf.deleteForward();
    assert(buf.text == "co");
    buf.moveEnd();
    buf.insert('k');
    assert(buf.text == "cok");
    assert(buf.cursor == 3);

    buf.setText("echo hi");
    buf.cursor = 5;
    auto st = stashLine(buf);
    buf.clear();
    assert(buf.text == "");
    assert(buf.cursor == 0);
    restoreLine(buf, st);
    assert(buf.text == "echo hi");
    assert(buf.cursor == 5);

    History h;
    h.push("one");
    h.push("two");
    buf.setText("dra");
    assert(h.up(buf));
    assert(buf.text == "two");
    assert(h.up(buf));
    assert(buf.text == "one");
    assert(!h.up(buf));
    assert(h.down(buf));
    assert(buf.text == "two");
    assert(h.down(buf));
    assert(buf.text == "dra");
}
