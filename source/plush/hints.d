module plush.hints;

/// Hint providers. The first provider that returns text wins.
/// The line editor draws that text faded on the row under the cursor.

alias HintFn = string function(const(string)[] words, string activeCode, bool globe);

struct HintProvider
{
    string name;
    HintFn fn;
}

HintProvider[] hintProviders()
{
    return [HintProvider("lang", &hintLang)];
}

string firstHint(const(string)[] words, string activeCode, bool globe)
{
    foreach (p; hintProviders())
    {
        auto text = p.fn(words, activeCode, globe);
        if (text.length)
            return text;
    }
    return null;
}

/// Shown when the first word is the input-language command.
string hintLang(const(string)[] words, string activeCode, bool globe)
{
    import plush.i18n : hintLangSuffix, uiFor;

    if (words.length == 0)
        return null;
    if (words[0] != "lang" && words[0] != "L")
        return null;
    auto ui = uiFor(activeCode);
    string mark = globe ? "\U0001F310 " ~ activeCode : "[" ~ activeCode ~ "]";
    return ui.langHintBar ~ mark ~ hintLangSuffix(activeCode);
}

unittest
{
    assert(firstHint(null, "en", false) is null);
    assert(firstHint(["echo"], "en", false) is null);
    auto h = firstHint(["lang"], "en", false);
    assert(h.length);
    assert(h == "lang [<region>|<code>]  set the language (now [en]). Output language is -lang.");
    h = firstHint(["L"], "es-MX", true);
    assert(h.length > 10);
    import std.string : indexOf;

    assert(h.indexOf("es-MX") > 0);
    assert(h.indexOf("cambiar idioma") >= 0);
    assert(hintProviders().length >= 1);
    assert(hintProviders()[0].name == "lang");
}
