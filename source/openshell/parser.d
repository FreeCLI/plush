module openshell.parser;

/// Provisional line split (NS-15 shape, not the full grammar).
/// Bare words split on space and tab. Double quotes are literal; the only
/// escapes inside them are `\\` and `\"`. Single quotes are ordinary
/// characters. A `-name` option and its value stay two words.

struct ParsedLine
{
    string[] words;
    /// Non-empty means the line must not run.
    string error;
}

ParsedLine parseLine(string line) @safe pure
{
    string[] words;
    size_t i;
    while (i < line.length)
    {
        while (i < line.length && isSpace(line[i]))
            i++;
        if (i >= line.length)
            break;
        if (line[i] == '"')
        {
            i++;
            string acc;
            bool closed;
            while (i < line.length)
            {
                if (line[i] == '\\' && i + 1 < line.length
                    && (line[i + 1] == '\\' || line[i + 1] == '"'))
                {
                    acc ~= line[i + 1];
                    i += 2;
                    continue;
                }
                if (line[i] == '"')
                {
                    closed = true;
                    i++;
                    break;
                }
                acc ~= line[i];
                i++;
            }
            if (!closed)
                return ParsedLine(null, "unclosed double quote");
            words ~= acc;
        }
        else
        {
            size_t start = i;
            while (i < line.length && !isSpace(line[i]))
                i++;
            words ~= line[start .. i];
        }
    }
    return ParsedLine(words, null);
}

/// Join canonical words so a later edit round-trips through `parseLine`.
string formatCanonical(string[] words) @safe pure
{
    string r;
    foreach (i, w; words)
    {
        if (i)
            r ~= " ";
        if (needsQuotes(w))
        {
            r ~= "\"";
            foreach (char ch; w)
            {
                if (ch == '"' || ch == '\\')
                    r ~= '\\';
                r ~= ch;
            }
            r ~= "\"";
        }
        else
        {
            r ~= w;
        }
    }
    return r;
}

private bool isSpace(char c) @safe pure nothrow @nogc
{
    return c == ' ' || c == '\t';
}

private bool needsQuotes(string w) @safe pure nothrow
{
    if (w.length == 0)
        return true;
    foreach (char c; w)
    {
        if (c == ' ' || c == '\t' || c == '"')
            return true;
    }
    return false;
}

unittest
{
    auto p = parseLine(`echo hello`);
    assert(p.error is null);
    assert(p.words == ["echo", "hello"]);

    p = parseLine(`echo "hello world"`);
    assert(p.words == ["echo", "hello world"]);

    p = parseLine(`echo "say \"hi\""`);
    assert(p.words == ["echo", "say \"hi\""]);

    p = parseLine(`tool -name value`);
    assert(p.words == ["tool", "-name", "value"]);

    p = parseLine(`echo "unterminated`);
    assert(p.error == "unclosed double quote");

    p = parseLine(`   `);
    assert(p.words.length == 0);

    auto round = parseLine(formatCanonical(["echo", "hello world", `a\b`]));
    assert(round.words == ["echo", "hello world", `a\b`]);
}
