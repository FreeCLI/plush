module openshell.parser;

/// Provisional line split (NS-15 shape, not the full grammar).
/// Bare words split on space and tab. Double quotes are literal; the only
/// escapes inside them are `\\` and `\"`. Single quotes are ordinary
/// characters.
/// A level switch's value stays a separate word (`-clean 2`, `-clean high`,
/// `-clean Makefile`). The program that declares the switch decides whether
/// the next word is a level. `/` stays inside the word (`-video/codec`).
/// A repeated dash is not special here: the shell's own command line rejects
/// it, except `--help` and `--?`, which open help. A child process still
/// receives the words the user typed.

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

    p = parseLine(`tool -clean 2`);
    assert(p.words == ["tool", "-clean", "2"]);

    p = parseLine(`tool -clean high`);
    assert(p.words == ["tool", "-clean", "high"]);

    p = parseLine(`tool -clean Makefile`);
    assert(p.words == ["tool", "-clean", "Makefile"]);

    p = parseLine(`tool -video/codec x264`);
    assert(p.words == ["tool", "-video/codec", "x264"]);

    p = parseLine(`tool --help`);
    assert(p.words == ["tool", "--help"]);

    p = parseLine(`echo "unterminated`);
    assert(p.error == "unclosed double quote");

    p = parseLine(`   `);
    assert(p.words.length == 0);

    auto round = parseLine(formatCanonical(["echo", "hello world", `a\b`]));
    assert(round.words == ["echo", "hello world", `a\b`]);
}
