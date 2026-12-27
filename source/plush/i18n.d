module plush.i18n;

import plush.locale : primaryLanguage;

/// Localized UI strings for Plush's own chrome and built-in `lang` command.
/// Keyed by primary language subtag (`en`, `es`, ...). Unsupported languages
/// fall back to English.
struct UiStrings
{
    string langCode;
    string welcomeTagline;
    string welcomeHint;
    string activeLanguageLabel;
    string langRootHint;
    string langRegionHint;
    string langSwitchedLabel;
    string langHintBar;
    string exitNoArgs;
    string unexpectedArgFmt;
    string couldNotSaveLang;
    string noEntryPrefix;
    string noEntrySuffix;
    string seeLang;
    string seeLangHelp;
    string unknownLangOrRegion;
    string didYouMean;
    string regionalVariants;
    string noPackFor;
    string installedLabel;
    string codesetRejected;
    string writeForms;
}

UiStrings uiFor(string localeCode) @safe pure
{
    auto lang = primaryLanguage(localeCode);
    if (lang == "es")
    {
        return UiStrings(
            "es",
            "shell interactiva de FreeCLI",
            "Escribe help para uso, lang para cambiar idioma o exit para salir.",
            "Idioma activo: ",
            "Haz clic en una región, o escribe: lang <región|código> o lang <número>.",
            "Haz clic en un idioma, o escribe: lang <código> o lang <número>.",
            "Idioma cambiado a: ",
            "lang [<región>|<code>]  cambiar idioma (actual ",
            "plush: exit no acepta argumentos",
            "error: argumento inesperado '",
            "plush: no se pudo guardar el idioma: ",
            "error: no hay entrada ",
            " en la última lista",
            "  ver: lang",
            "  ver: lang -help",
            "error: idioma o región desconocida '",
            "  ¿quisiste decir: ",
            "' tiene variantes regionales; elige una",
            "error: no hay paquete de idioma para '",
            "  instalados: ",
            "': sin codificación ni modificador",
            "  escribe: en_us, en-US o enus",
        );
    }
    return UiStrings(
        "en",
        "FreeCLI interactive shell",
        "Type help for usage, lang to switch language, or exit to quit.",
        "Active language: ",
        "Click a region, or type: lang <region|code>, or lang <number>.",
        "Click a language, or type: lang <code>, or lang <number>.",
        "Language set to: ",
        "lang [<region>|<code>]  set the language (now ",
        "plush: exit takes no arguments",
        "error: unexpected argument '",
        "plush: could not save the language: ",
        "error: no entry ",
        " in the last list",
        "  see: lang",
        "  see: lang -help",
        "error: unknown language or region '",
        "  did you mean: ",
        "' has regional variants; pick one",
        "error: no language pack for '",
        "  installed: ",
        "': no codeset or modifier",
        "  write: en_us, en-US or enus",
    );
}

string localizedRegion(string canonicalRegion, string localeCode) @safe pure
{
    import std.string : toLower;

    auto key = canonicalRegion.toLower();
    auto lang = primaryLanguage(localeCode);
    if (lang == "es")
    {
        switch (key)
        {
        case "africa":
            return "África";
        case "americas":
            return "Américas";
        case "asia":
            return "Asia";
        case "europe":
            return "Europa";
        case "oceania":
            return "Oceanía";
        case "other":
            return "Otros";
        default:
            return canonicalRegion;
        }
    }
    switch (key)
    {
    case "africa":
        return "Africa";
    case "americas":
        return "Americas";
    case "asia":
        return "Asia";
    case "europe":
        return "Europe";
    case "oceania":
        return "Oceania";
    case "other":
        return "Other";
    default:
        return canonicalRegion;
    }
}

/// Maps a localized region name (e.g. Spanish "Américas" / "americas", "África",
/// "Europa", "Oceanía", "Otros") back to its canonical catalog region name.
string normalizeRegionQuery(string input) @safe pure
{
    import std.string : toLower;

    switch (input.toLower())
    {
    case "africa":
    case "áfrica":
        return "Africa";
    case "americas":
    case "américas":
        return "Americas";
    case "asia":
        return "Asia";
    case "europe":
    case "europa":
        return "Europe";
    case "oceania":
    case "oceanía":
        return "Oceania";
    case "other":
    case "otros":
        return "Other";
    default:
        return input;
    }
}

string hintLangSuffix(string localeCode) @safe pure
{
    if (primaryLanguage(localeCode) == "es")
        return "). Idioma de salida: -lang.";
    return "). Output language is -lang.";
}

unittest
{
    auto en = uiFor("en-US");
    assert(en.langCode == "en");
    assert(en.activeLanguageLabel == "Active language: ");
    assert(localizedRegion("americas", "en-US") == "Americas");

    auto es = uiFor("es-MX");
    assert(es.langCode == "es");
    assert(es.activeLanguageLabel == "Idioma activo: ");
    assert(es.langSwitchedLabel == "Idioma cambiado a: ");
    assert(localizedRegion("Africa", "es-MX") == "África");
    assert(localizedRegion("Americas", "es-MX") == "Américas");
    assert(localizedRegion("Europe", "es-MX") == "Europa");
    assert(localizedRegion("Oceania", "es-MX") == "Oceanía");
    assert(localizedRegion("Other", "es-MX") == "Otros");

    assert(normalizeRegionQuery("África") == "Africa");
    assert(normalizeRegionQuery("américas") == "Americas");
    assert(normalizeRegionQuery("Europa") == "Europe");
    assert(normalizeRegionQuery("Otros") == "Other");
    assert(normalizeRegionQuery("Asia") == "Asia");

    auto fb = uiFor("fr-FR");
    assert(fb.langCode == "en");
}
