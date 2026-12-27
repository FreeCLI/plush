module plush.i18n;

import std.string : replace, startsWith, toLower;
import plush.locale : primaryLanguage;

/// Localized UI strings for Plush Shell's chrome and built-in `lang` command.
/// Covers all 163 shipped BCP 47 tags in `langcodes` via 60 UI buckets
/// (57 primary languages + script splits `zh-Hans`/`zh-Hant`,
/// `sr-Latn`/`sr-Cyrl`, and `pa-Guru`/`pa-Arab`).
/// Regional dialects (e.g. `es-MX`, `es-AR`, `es-CO`, `es-ES`) share one
/// primary bucket to avoid duplicate translation maintenance.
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
    string langHintSuffix;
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

/// Maps any BCP 47 locale tag to one of the 60 shipped UI buckets.
string resolveUiBucket(string localeCode) @safe pure
{
    auto norm = localeCode.replace("_", "-").toLower();
    if (!norm.length)
        return "en";
    if (norm == "zh-hant" || norm == "zh-tw" || norm == "zh-hk"
        || norm.startsWith("zh-hant-") || norm.startsWith("zh-tw-") || norm.startsWith("zh-hk-"))
        return "zh-Hant";
    if (norm == "zh" || norm.startsWith("zh-"))
        return "zh-Hans";
    if (norm == "sr-cyrl" || norm == "sr-rs" || norm.startsWith("sr-cyrl-") || norm.startsWith("sr-rs-"))
        return "sr-Cyrl";
    if (norm == "sr" || norm.startsWith("sr-"))
        return "sr-Latn";
    if (norm == "pa-arab" || norm.startsWith("pa-arab-"))
        return "pa-Arab";
    if (norm == "pa" || norm.startsWith("pa-"))
        return "pa-Guru";
    auto prim = primaryLanguage(norm);
    if (prim == "no")
        return "nb";
    return prim;
}

/// Non-flag continent/global icon for terminals that support emoji/UTF-8.
/// Returns empty string on ConHost/ASCII fallback so no tofu boxes appear.
string regionIcon(string canonicalRegion, bool globe) @safe pure
{
    if (!globe)
        return "";
    switch (canonicalRegion.toLower())
    {
    case "africa":
    case "europe":
        return "\U0001F30D"; // 🌍
    case "americas":
        return "\U0001F30E"; // 🌎
    case "asia":
    case "oceania":
        return "\U0001F30F"; // 🌏
    case "other":
    default:
        return "\U0001F310"; // 🌐
    }
}

private UiStrings makeUi(
    string code,
    string welcomeTagline,
    string welcomeHint,
    string activeLanguageLabel,
    string langRootHint,
    string langRegionHint,
    string langSwitchedLabel,
    string langHintBar,
    string langHintSuffix,
    string exitNoArgs,
    string unexpectedArgFmt,
    string couldNotSaveLang,
    string noEntryPrefix,
    string noEntrySuffix,
    string seeLang,
    string seeLangHelp,
    string unknownLangOrRegion,
    string didYouMean,
    string regionalVariants,
    string noPackFor,
    string installedLabel,
    string codesetRejected,
    string writeForms
) @safe pure
{
    return UiStrings(
        code, welcomeTagline, welcomeHint, activeLanguageLabel, langRootHint,
        langRegionHint, langSwitchedLabel, langHintBar, langHintSuffix,
        exitNoArgs, unexpectedArgFmt, couldNotSaveLang, noEntryPrefix,
        noEntrySuffix, seeLang, seeLangHelp, unknownLangOrRegion,
        didYouMean, regionalVariants, noPackFor, installedLabel,
        codesetRejected, writeForms
    );
}

UiStrings uiFor(string localeCode) @safe pure
{
    switch (resolveUiBucket(localeCode))
    {
    case "es":
        return makeUi("es",
            "shell interactiva de interfaz de FreeCLI",
            "Escribe help para uso, lang para cambiar idioma o exit para salir.",
            "Idioma activo: ",
            "Haz clic en una región, o escribe: lang <región|código> o lang <número> (p. ej. lang en-US).",
            "Haz clic en un idioma, o escribe: lang <código> o lang <número>.",
            "Idioma cambiado a: ",
            "lang [<región>|<code>]  cambiar idioma (actual ",
            "). Idioma de salida: -lang.",
            "plush: exit no acepta argumentos",
            "error: argumento inesperado '",
            "plush: no se pudo guardar el idioma: ",
            "error: no hay entrada ", " en la última lista",
            "  ver: lang", "  ver: lang -help",
            "error: idioma o región desconocida '", "  ¿quisiste decir: ",
            "' tiene variantes regionales; elige una",
            "error: no hay paquete de idioma para '", "  instalados: ",
            "': sin codificación ni modificador", "  escribe: en_us, en-US o enus");
    case "fr":
        return makeUi("fr",
            "shell interactive d'interface FreeCLI",
            "Tapez help pour l'aide, lang pour changer de langue ou exit pour quitter.",
            "Langue active : ",
            "Cliquez sur une région, ou tapez : lang <région|code> ou lang <numéro> (ex. lang en-US).",
            "Cliquez sur une langue, ou tapez : lang <code> ou lang <numéro>.",
            "Langue définie sur : ",
            "lang [<région>|<code>]  changer la langue (actuelle ",
            "). Langue de sortie : -lang.",
            "plush: exit n'accepte aucun argument",
            "erreur : argument inattendu '",
            "plush: impossible d'enregistrer la langue : ",
            "erreur : aucune entrée ", " dans la dernière liste",
            "  voir : lang", "  voir : lang -help",
            "erreur : langue ou région inconnue '", "  vouliez-vous dire : ",
            "' possède des variantes régionales ; choisissez-en une",
            "erreur : aucun pack linguistique pour '", "  installés : ",
            "': sans encodage ni modificateur", "  écrivez : en_us, en-US ou enus");
    case "de":
        return makeUi("de",
            "interaktive FreeCLI-UI-Shell",
            "Gib help für Hilfe, lang zum Sprachwechsel oder exit zum Beenden ein.",
            "Aktive Sprache: ",
            "Region anklicken oder eingeben: lang <Region|Code> oder lang <Nummer> (z. B. lang en-US).",
            "Sprache anklicken oder eingeben: lang <Code> oder lang <Nummer>.",
            "Sprache gesetzt auf: ",
            "lang [<Region>|<code>]  Sprache festlegen (aktuell ",
            "). Ausgabesprache ist -lang.",
            "plush: exit akzeptiert keine Argumente",
            "Fehler: unerwartetes Argument '",
            "plush: Sprache konnte nicht gespeichert werden: ",
            "Fehler: kein Eintrag ", " in der letzten Liste",
            "  siehe: lang", "  siehe: lang -help",
            "Fehler: unbekannte Sprache oder Region '", "  meintest du: ",
            "' hat regionale Varianten; wähle eine",
            "Fehler: kein Sprachpaket für '", "  installiert: ",
            "': ohne Zeichensatz oder Modifikator", "  schreibe: en_us, en-US oder enus");
    case "pt":
        return makeUi("pt",
            "shell interativa de interface FreeCLI",
            "Digite help para ajuda, lang para mudar o idioma ou exit para sair.",
            "Idioma ativo: ",
            "Clique em uma região ou digite: lang <região|código> ou lang <número> (ex.: lang en-US).",
            "Clique em um idioma ou digite: lang <código> ou lang <número>.",
            "Idioma alterado para: ",
            "lang [<região>|<code>]  definir idioma (atual ",
            "). Idioma de saída: -lang.",
            "plush: exit não aceita argumentos",
            "erro: argumento inesperado '",
            "plush: não foi possível salvar o idioma: ",
            "erro: não há entrada ", " na última lista",
            "  veja: lang", "  veja: lang -help",
            "erro: idioma ou região desconhecida '", "  você quis dizer: ",
            "' possui variantes regionais; escolha uma",
            "erro: nenhum pacote de idioma para '", "  instalados: ",
            "': sem codificação ou modificador", "  escreva: en_us, en-US ou enus");
    case "zh-Hans":
        return makeUi("zh-Hans",
            "FreeCLI 交互式界面 Shell",
            "输入 help 查看用法，lang 切换语言，或 exit 退出。",
            "当前语言：",
            "点击地区，或输入：lang <地区|代码> 或 lang <编号>（例如 lang en-US）。",
            "点击语言，或输入：lang <代码> 或 lang <编号>。",
            "语言已切换为：",
            "lang [<地区>|<code>]  设置语言（当前 ",
            "）。输出语言使用 -lang。",
            "plush: exit 不接受参数",
            "错误：意外参数 '",
            "plush: 无法保存语言设置：",
            "错误：上一列表中没有第 ", " 项",
            "  查看：lang", "  查看：lang -help",
            "错误：未知的语言或地区 '", "  你是不是想输入：",
            "' 有多个地区变体，请选择一个",
            "错误：未安装语言包 '", "  已安装：",
            "': 不能包含编码或修饰符", "  写法：en_us、en-US 或 enus");
    case "zh-Hant":
        return makeUi("zh-Hant",
            "FreeCLI 互動式介面 Shell",
            "輸入 help 查看用法，lang 切換語言，或 exit 離開。",
            "目前語言：",
            "點擊地區，或輸入：lang <地區|代碼> 或 lang <編號>（例如 lang en-US）。",
            "點擊語言，或輸入：lang <代碼> 或 lang <編號>。",
            "語言已切換為：",
            "lang [<地區>|<code>]  設定語言（目前 ",
            "）。輸出語言使用 -lang。",
            "plush: exit 不接受參數",
            "錯誤：非預期參數 '",
            "plush: 無法儲存語言設定：",
            "錯誤：上一份清單中沒有第 ", " 項",
            "  查看：lang", "  查看：lang -help",
            "錯誤：未知的語言或地區 '", "  你是否想輸入：",
            "' 有多個地區變體，請選擇一個",
            "錯誤：未安裝語言包 '", "  已安裝：",
            "': 不可包含編碼或修飾詞", "  寫法：en_us、en-US 或 enus");
    case "ja":
        return makeUi("ja",
            "FreeCLI 対話型 UI シェル",
            "使い方は help、言語変更は lang、終了は exit を入力してください。",
            "現在の言語: ",
            "地域をクリックするか、lang <地域|コード> または lang <番号> を入力（例: lang en-US）。",
            "言語をクリックするか、lang <コード> または lang <番号> を入力してください。",
            "言語を変更しました: ",
            "lang [<地域>|<code>]  言語を設定（現在 ",
            "）。出力言語は -lang。",
            "plush: exit は引数を取りません",
            "エラー: 予期しない引数 '",
            "plush: 言語を保存できませんでした: ",
            "エラー: 前回のリストに ", " 番はありません",
            "  参照: lang", "  参照: lang -help",
            "エラー: 不明な言語または地域 '", "  もしかして: ",
            "' には地域バリアントがあります。1つ選んでください",
            "エラー: 言語パックがありません '", "  インストール済み: ",
            "': 文字セットや修飾子は指定できません", "  例: en_us, en-US, enus");
    case "ko":
        return makeUi("ko",
            "FreeCLI 대화형 UI 셸",
            "사용법은 help, 언어 변경은 lang, 종료는 exit를 입력하세요.",
            "현재 언어: ",
            "지역을 클릭하거나 lang <지역|코드> 또는 lang <번호>를 입력하세요 (예: lang en-US).",
            "언어를 클릭하거나 lang <코드> 또는 lang <번호>를 입력하세요.",
            "언어가 변경되었습니다: ",
            "lang [<지역>|<code>]  언어 설정 (현재 ",
            "). 출력 언어는 -lang.",
            "plush: exit는 인수를 받지 않습니다",
            "오류: 예상치 못한 인수 '",
            "plush: 언어를 저장할 수 없습니다: ",
            "오류: 이전 목록에 항목 ", "번이 없습니다",
            "  보기: lang", "  보기: lang -help",
            "오류: 알 수 없는 언어 또는 지역 '", "  혹시 찾으신 항목: ",
            "'에 지역 변형이 있습니다. 하나를 선택하세요",
            "오류: 언어 팩이 없습니다 '", "  설치됨: ",
            "': 코드셋이나 수정자를 포함할 수 없습니다", "  형식: en_us, en-US 또는 enus");
    case "it":
        return makeUi("it",
            "shell interattiva UI di FreeCLI",
            "Digita help per l'aiuto, lang per cambiare lingua o exit per uscire.",
            "Lingua attiva: ",
            "Fai clic su una regione o digita: lang <regione|codice> o lang <numero> (es. lang en-US).",
            "Fai clic su una lingua o digita: lang <codice> o lang <numero>.",
            "Lingua impostata su: ",
            "lang [<regione>|<code>]  imposta lingua (attuale ",
            "). Lingua di output: -lang.",
            "plush: exit non accetta argomenti",
            "errore: argomento imprevisto '",
            "plush: impossibile salvare la lingua: ",
            "errore: nessuna voce ", " nell'ultimo elenco",
            "  vedi: lang", "  vedi: lang -help",
            "errore: lingua o regione sconosciuta '", "  intendevi: ",
            "' ha varianti regionali; scegline una",
            "errore: nessun pacchetto lingua per '", "  installate: ",
            "': senza codifica né modificatore", "  scrivi: en_us, en-US o enus");
    case "nl":
        return makeUi("nl",
            "interactieve FreeCLI UI-shell",
            "Typ help voor hulp, lang om de taal te wisselen of exit om te stoppen.",
            "Actieve taal: ",
            "Klik op een regio of typ: lang <regio|code> of lang <nummer> (bijv. lang en-US).",
            "Klik op een taal of typ: lang <code> of lang <nummer>.",
            "Taal ingesteld op: ",
            "lang [<regio>|<code>]  taal instellen (nu ",
            "). Uitvoertaal is -lang.",
            "plush: exit accepteert geen argumenten",
            "fout: onverwacht argument '",
            "plush: kon de taal niet opslaan: ",
            "fout: geen item ", " in de laatste lijst",
            "  zie: lang", "  zie: lang -help",
            "fout: onbekende taal of regio '", "  bedoelde je: ",
            "' heeft regionale varianten; kies er een",
            "fout: geen taalpakket voor '", "  geïnstalleerd: ",
            "': geen codering of modifier", "  schrijf: en_us, en-US of enus");
    case "sv":
        return makeUi("sv",
            "interaktiv FreeCLI UI-shell",
            "Skriv help för hjälp, lang för att byta språk eller exit för att avsluta.",
            "Aktivt språk: ",
            "Klicka på en region eller skriv: lang <region|kod> eller lang <nummer> (t.ex. lang en-US).",
            "Klicka på ett språk eller skriv: lang <kod> eller lang <nummer>.",
            "Språk ändrat till: ",
            "lang [<region>|<code>]  välj språk (nu ",
            "). Utdataspråk är -lang.",
            "plush: exit tar inga argument",
            "fel: oväntat argument '",
            "plush: kunde inte spara språket: ",
            "fel: ingen post ", " i senaste listan",
            "  se: lang", "  se: lang -help",
            "fel: okänt språk eller region '", "  menade du: ",
            "' har regionala varianter; välj en",
            "fel: inget språkpaket för '", "  installerade: ",
            "': ingen teckenkodning eller modifierare", "  skriv: en_us, en-US eller enus");
    case "da":
        return makeUi("da",
            "interaktiv FreeCLI UI-shell",
            "Skriv help for hjælp, lang for at skifte sprog eller exit for at afslutte.",
            "Aktivt sprog: ",
            "Klik på en region eller skriv: lang <region|kode> eller lang <nummer> (f.eks. lang en-US).",
            "Klik på et sprog eller skriv: lang <kode> eller lang <nummer>.",
            "Sprog sat til: ",
            "lang [<region>|<code>]  sæt sprog (nu ",
            "). Outputsprog er -lang.",
            "plush: exit tager ingen argumenter",
            "fejl: uventet argument '",
            "plush: kunne ikke gemme sproget: ",
            "fejl: ingen post ", " i den seneste liste",
            "  se: lang", "  se: lang -help",
            "fejl: ukendt sprog eller region '", "  mente du: ",
            "' har regionale varianter; vælg én",
            "fejl: ingen sprogpakke til '", "  installeret: ",
            "': ingen tegnsæt eller modifikator", "  skriv: en_us, en-US eller enus");
    case "nb":
        return makeUi("nb",
            "interaktivt FreeCLI UI-skall",
            "Skriv help for hjelp, lang for å bytte språk eller exit for å avslutte.",
            "Aktivt språk: ",
            "Klikk en region eller skriv: lang <region|kode> eller lang <nummer> (f.eks. lang en-US).",
            "Klikk et språk eller skriv: lang <kode> eller lang <nummer>.",
            "Språk satt til: ",
            "lang [<region>|<code>]  velg språk (nå ",
            "). Utdataspråk er -lang.",
            "plush: exit tar ingen argumenter",
            "feil: uventet argument '",
            "plush: kunne ikke lagre språket: ",
            "feil: ingen oppføring ", " i siste liste",
            "  se: lang", "  se: lang -help",
            "feil: ukjent språk eller region '", "  mente du: ",
            "' har regionale varianter; velg én",
            "feil: ingen språkpakke for '", "  installert: ",
            "': ingen tegnsett eller modifikator", "  skriv: en_us, en-US eller enus");
    case "nn":
        return makeUi("nn",
            "interaktivt FreeCLI UI-skal",
            "Skriv help for hjelp, lang for å byte språk eller exit for å avslutta.",
            "Aktivt språk: ",
            "Klikk ein region eller skriv: lang <region|kode> eller lang <nummer> (t.d. lang en-US).",
            "Klikk eit språk eller skriv: lang <kode> eller lang <nummer>.",
            "Språk sett til: ",
            "lang [<region>|<code>]  vel språk (no ",
            "). Utdataspråk er -lang.",
            "plush: exit tek ingen argument",
            "feil: uventa argument '",
            "plush: kunne ikkje lagra språket: ",
            "feil: inga oppføring ", " i siste liste",
            "  sjå: lang", "  sjå: lang -help",
            "feil: ukjent språk eller region '", "  meinte du: ",
            "' har regionale variantar; vel éin",
            "feil: inga språkpakke for '", "  installert: ",
            "': inga teiknsett eller modifikator", "  skriv: en_us, en-US eller enus");
    case "fi":
        return makeUi("fi",
            "interaktiivinen FreeCLI UI-komentotulkki",
            "Kirjoita help ohjeeseen, lang kielen vaihtoon tai exit lopettaaksesi.",
            "Aktiivinen kieli: ",
            "Napsauta aluetta tai kirjoita: lang <alue|koodi> tai lang <numero> (esim. lang en-US).",
            "Napsauta kieltä tai kirjoita: lang <koodi> tai lang <numero>.",
            "Kieleksi asetettiin: ",
            "lang [<alue>|<code>]  aseta kieli (nyt ",
            "). Tulostuskieli on -lang.",
            "plush: exit ei ota argumentteja",
            "virhe: odottamaton argumentti '",
            "plush: kieltä ei voitu tallentaa: ",
            "virhe: kohdetta ", " ei ole viimeisessä luettelossa",
            "  katso: lang", "  katso: lang -help",
            "virhe: tuntematon kieli tai alue '", "  tarkoititko: ",
            "' sisältää alueellisia muunnelmia; valitse yksi",
            "virhe: kielipakettia ei ole kielelle '", "  asennettu: ",
            "': ei merkistöä tai määritettä", "  kirjoita: en_us, en-US tai enus");
    case "is":
        return makeUi("is",
            "gagnvirk FreeCLI UI-skel",
            "Sláðu inn help fyrir hjálp, lang til að skipta um tungumál eða exit til að hætta.",
            "Virkt tungumál: ",
            "Smelltu á svæði eða sláðu inn: lang <svæði|kóði> eða lang <númer> (t.d. lang en-US).",
            "Smelltu á tungumál eða sláðu inn: lang <kóði> eða lang <númer>.",
            "Tungumál stillt á: ",
            "lang [<svæði>|<code>]  velja tungumál (nú ",
            "). Úttaksmál er -lang.",
            "plush: exit tekur engin viðföng",
            "villa: óvænt viðfang '",
            "plush: gat ekki vistað tungumálið: ",
            "villa: engin færsla ", " í síðasta lista",
            "  sjá: lang", "  sjá: lang -help",
            "villa: óþekkt tungumál eða svæði '", "  áttirðu við: ",
            "' hefur svæðisafbrigði; veldu eitt",
            "villa: enginn tungumálapakki fyrir '", "  uppsett: ",
            "': engin stafatafla eða breyta", "  skrifaðu: en_us, en-US eða enus");
    case "pl":
        return makeUi("pl",
            "interaktywna powłoka UI FreeCLI",
            "Wpisz help po pomoc, lang aby zmienić język lub exit aby wyjść.",
            "Aktywny język: ",
            "Kliknij region lub wpisz: lang <region|kod> albo lang <numer> (np. lang en-US).",
            "Kliknij język lub wpisz: lang <kod> albo lang <numer>.",
            "Ustawiono język: ",
            "lang [<region>|<code>]  ustaw język (teraz ",
            "). Język wyjścia: -lang.",
            "plush: exit nie przyjmuje argumentów",
            "błąd: nieoczekiwany argument '",
            "plush: nie udało się zapisać języka: ",
            "błąd: brak pozycji ", " na ostatniej liście",
            "  zobacz: lang", "  zobacz: lang -help",
            "błąd: nieznany język lub region '", "  czy chodziło o: ",
            "' ma warianty regionalne; wybierz jeden",
            "błąd: brak pakietu językowego dla '", "  zainstalowane: ",
            "': bez kodowania ani modyfikatora", "  wpisz: en_us, en-US lub enus");
    case "cs":
        return makeUi("cs",
            "interaktivní UI shell FreeCLI",
            "Zadejte help pro nápovědu, lang pro změnu jazyka nebo exit pro ukončení.",
            "Aktivní jazyk: ",
            "Klikněte na region nebo zadejte: lang <region|kód> či lang <číslo> (např. lang en-US).",
            "Klikněte na jazyk nebo zadejte: lang <kód> či lang <číslo>.",
            "Jazyk nastaven na: ",
            "lang [<region>|<code>]  nastavit jazyk (nyní ",
            "). Výstupní jazyk je -lang.",
            "plush: exit nepřijímá argumenty",
            "chyba: neočekávaný argument '",
            "plush: nepodařilo se uložit jazyk: ",
            "chyba: položka ", " není v posledním seznamu",
            "  viz: lang", "  viz: lang -help",
            "chyba: neznámý jazyk nebo region '", "  mysleli jste: ",
            "' má regionální varianty; vyberte jednu",
            "chyba: chybí jazykový balíček pro '", "  nainstalováno: ",
            "': bez kódování a modifikátoru", "  zapište: en_us, en-US nebo enus");
    case "sk":
        return makeUi("sk",
            "interaktívny UI shell FreeCLI",
            "Zadajte help pre pomoc, lang pre zmenu jazyka alebo exit pre ukončenie.",
            "Aktívny jazyk: ",
            "Kliknite na región alebo zadajte: lang <región|kód> či lang <číslo> (napr. lang en-US).",
            "Kliknite na jazyk alebo zadajte: lang <kód> či lang <číslo>.",
            "Jazyk nastavený na: ",
            "lang [<región>|<code>]  nastaviť jazyk (teraz ",
            "). Výstupný jazyk je -lang.",
            "plush: exit neprijíma argumenty",
            "chyba: neočakávaný argument '",
            "plush: nepodarilo sa uložiť jazyk: ",
            "chyba: položka ", " nie je v poslednom zozname",
            "  pozri: lang", "  pozri: lang -help",
            "chyba: neznámy jazyk alebo región '", "  mysleli ste: ",
            "' má regionálne varianty; vyberte jeden",
            "chyba: chýba jazykový balík pre '", "  nainštalované: ",
            "': bez kódovania a modifikátora", "  napíšte: en_us, en-US alebo enus");
    case "hu":
        return makeUi("hu",
            "interaktív FreeCLI UI-shell",
            "Írja be: help (súgó), lang (nyelvváltás) vagy exit (kilépés).",
            "Aktív nyelv: ",
            "Kattintson egy régióra, vagy írja be: lang <régió|kód> vagy lang <szám> (pl. lang en-US).",
            "Kattintson egy nyelvre, vagy írja be: lang <kód> vagy lang <szám>.",
            "Nyelv beállítva: ",
            "lang [<régió>|<code>]  nyelv beállítása (most ",
            "). Kimeneti nyelv: -lang.",
            "plush: az exit nem fogad el argumentumot",
            "hiba: váratlan argumentum '",
            "plush: nem sikerült menteni a nyelvet: ",
            "hiba: nincs ", ". elem az utolsó listában",
            "  lásd: lang", "  lásd: lang -help",
            "hiba: ismeretlen nyelv vagy régió '", "  erre gondolt: ",
            "' területi változatokkal rendelkezik; válasszon egyet",
            "hiba: nincs nyelvi csomag ehhez: '", "  telepítve: ",
            "': kódolás és módosító nélkül", "  így adja meg: en_us, en-US vagy enus");
    case "ro":
        return makeUi("ro",
            "shell UI interactiv FreeCLI",
            "Tastați help pentru ajutor, lang pentru limbă sau exit pentru ieșire.",
            "Limbă activă: ",
            "Faceți clic pe o regiune sau tastați: lang <regiune|cod> ori lang <număr> (ex. lang en-US).",
            "Faceți clic pe o limbă sau tastați: lang <cod> ori lang <număr>.",
            "Limba a fost setată la: ",
            "lang [<regiune>|<code>]  setează limba (acum ",
            "). Limba de ieșire: -lang.",
            "plush: exit nu acceptă argumente",
            "eroare: argument neașteptat '",
            "plush: nu s-a putut salva limba: ",
            "eroare: nu există intrarea ", " în ultima listă",
            "  vezi: lang", "  vezi: lang -help",
            "eroare: limbă sau regiune necunoscută '", "  ai vrut să spui: ",
            "' are variante regionale; alege una",
            "eroare: lipsește pachetul lingvistic pentru '", "  instalate: ",
            "': fără codare sau modificator", "  scrie: en_us, en-US sau enus");
    case "bg":
        return makeUi("bg",
            "интерактивна UI обвивка на FreeCLI",
            "Въведете help за помощ, lang за език или exit за изход.",
            "Активен език: ",
            "Кликнете регион или въведете: lang <регион|код> или lang <номер> (напр. lang en-US).",
            "Кликнете език или въведете: lang <код> или lang <номер>.",
            "Езикът е зададен на: ",
            "lang [<регион>|<code>]  избор на език (сега ",
            "). Изходният език е -lang.",
            "plush: exit не приема аргументи",
            "грешка: неочакван аргумент '",
            "plush: езикът не може да бъде запазен: ",
            "грешка: няма запис ", " в последния списък",
            "  виж: lang", "  виж: lang -help",
            "грешка: непознат език или регион '", "  имахте предвид: ",
            "' има регионални варианти; изберете един",
            "грешка: няма езиков пакет за '", "  инсталирани: ",
            "': без кодиране или модификатор", "  пишете: en_us, en-US или enus");
    case "uk":
        return makeUi("uk",
            "інтерактивна UI-оболонка FreeCLI",
            "Введіть help для довідки, lang для зміни мови або exit для виходу.",
            "Активна мова: ",
            "Клацніть регіон або введіть: lang <регіон|код> чи lang <номер> (напр. lang en-US).",
            "Клацніть мову або введіть: lang <код> чи lang <номер>.",
            "Мову змінено на: ",
            "lang [<регіон>|<code>]  вибрати мову (зараз ",
            "). Мова виведення: -lang.",
            "plush: exit не приймає аргументів",
            "помилка: неочікуваний аргумент '",
            "plush: не вдалося зберегти мову: ",
            "помилка: немає запису ", " в останньому списку",
            "  див.: lang", "  див.: lang -help",
            "помилка: невідома мова або регіон '", "  можливо ви мали на увазі: ",
            "' має регіональні варіанти; оберіть один",
            "помилка: немає мовного пакета для '", "  встановлено: ",
            "': без кодування чи модифікатора", "  пишіть: en_us, en-US або enus");
    case "ru":
        return makeUi("ru",
            "интерактивная UI-оболочка FreeCLI",
            "Введите help для справки, lang для смены языка или exit для выхода.",
            "Активный язык: ",
            "Нажмите на регион или введите: lang <регион|код> или lang <номер> (напр. lang en-US).",
            "Нажмите на язык или введите: lang <код> или lang <номер>.",
            "Язык изменён на: ",
            "lang [<регион>|<code>]  выбрать язык (сейчас ",
            "). Язык вывода: -lang.",
            "plush: exit не принимает аргументы",
            "ошибка: неожиданный аргумент '",
            "plush: не удалось сохранить язык: ",
            "ошибка: нет записи ", " в последнем списке",
            "  см.: lang", "  см.: lang -help",
            "ошибка: неизвестный язык или регион '", "  возможно, вы имели в виду: ",
            "' имеет региональные варианты; выберите один",
            "ошибка: нет языкового пакета для '", "  установлены: ",
            "': без кодировки и модификатора", "  пишите: en_us, en-US или enus");
    case "sr-Latn":
        return makeUi("sr-Latn",
            "interaktivni FreeCLI UI shell",
            "Unesite help za pomoć, lang za promenu jezika ili exit za izlaz.",
            "Aktivni jezik: ",
            "Kliknite region ili unesite: lang <region|kod> ili lang <broj> (npr. lang en-US).",
            "Kliknite jezik ili unesite: lang <kod> ili lang <broj>.",
            "Jezik je postavljen na: ",
            "lang [<region>|<code>]  izbor jezika (sada ",
            "). Jezik izlaza je -lang.",
            "plush: exit ne prihvata argumente",
            "greška: neočekivan argument '",
            "plush: nije moguće sačuvati jezik: ",
            "greška: nema stavke ", " na poslednjoj listi",
            "  vidi: lang", "  vidi: lang -help",
            "greška: nepoznat jezik ili region '", "  da li ste mislili: ",
            "' ima regionalne varijante; izaberite jednu",
            "greška: nema jezičkog paketa za '", "  instalirano: ",
            "': bez kodiranja ili modifikatora", "  pišite: en_us, en-US ili enus");
    case "sr-Cyrl":
        return makeUi("sr-Cyrl",
            "интерактивна FreeCLI UI шкољка",
            "Унесите help за помоћ, lang за промену језика или exit за излаз.",
            "Активни језик: ",
            "Кликните регион или унесите: lang <регион|код> или lang <број> (нпр. lang en-US).",
            "Кликните језик или унесите: lang <код> или lang <број>.",
            "Језик је постављен на: ",
            "lang [<регион>|<code>]  избор језика (сада ",
            "). Језик излаза је -lang.",
            "plush: exit не прихвата аргументе",
            "грешка: неочекиван аргумент '",
            "plush: није могуће сачувати језик: ",
            "грешка: нема ставке ", " на последњој листи",
            "  види: lang", "  види: lang -help",
            "грешка: непознат језик или регион '", "  да ли сте мислили: ",
            "' има регионалне варијанте; изаберите једну",
            "грешка: нема језичког пакета за '", "  инсталирано: ",
            "': без кодирања или модификатора", "  пишите: en_us, en-US или enus");
    case "hr":
        return makeUi("hr",
            "interaktivna FreeCLI UI ljuska",
            "Upišite help za pomoć, lang za promjenu jezika ili exit za izlaz.",
            "Aktivni jezik: ",
            "Kliknite regiju ili upišite: lang <regija|kod> ili lang <broj> (npr. lang en-US).",
            "Kliknite jezik ili upišite: lang <kod> ili lang <broj>.",
            "Jezik postavljen na: ",
            "lang [<regija>|<code>]  postavi jezik (sada ",
            "). Jezik izlaza je -lang.",
            "plush: exit ne prima argumente",
            "pogreška: neočekivani argument '",
            "plush: nije moguće spremiti jezik: ",
            "pogreška: nema stavke ", " na zadnjem popisu",
            "  vidi: lang", "  vidi: lang -help",
            "pogreška: nepoznat jezik ili regija '", "  jeste li mislili: ",
            "' ima regionalne varijante; odaberite jednu",
            "pogreška: nema jezičnog paketa za '", "  instalirano: ",
            "': bez kodiranja ili modifikatora", "  napišite: en_us, en-US ili enus");
    case "bs":
        return makeUi("bs",
            "interaktivna FreeCLI UI ljuska",
            "Unesite help za pomoć, lang za promjenu jezika ili exit za izlaz.",
            "Aktivni jezik: ",
            "Kliknite regiju ili unesite: lang <regija|kod> ili lang <broj> (npr. lang en-US).",
            "Kliknite jezik ili unesite: lang <kod> ili lang <broj>.",
            "Jezik postavljen na: ",
            "lang [<regija>|<code>]  postavi jezik (sada ",
            "). Jezik izlaza je -lang.",
            "plush: exit ne prihvata argumente",
            "greška: neočekivan argument '",
            "plush: nije moguće sačuvati jezik: ",
            "greška: nema stavke ", " na zadnjoj listi",
            "  vidi: lang", "  vidi: lang -help",
            "greška: nepoznat jezik ili regija '", "  jeste li mislili: ",
            "' ima regionalne varijante; odaberite jednu",
            "greška: nema jezičkog paketa za '", "  instalirano: ",
            "': bez kodiranja ili modifikatora", "  pišite: en_us, en-US ili enus");
    case "sl":
        return makeUi("sl",
            "interaktivna FreeCLI UI lupina",
            "Vnesite help za pomoč, lang za menjavo jezika ali exit za izhod.",
            "Aktivni jezik: ",
            "Kliknite regijo ali vnesite: lang <regija|koda> ali lang <številka> (npr. lang en-US).",
            "Kliknite jezik ali vnesite: lang <koda> ali lang <številka>.",
            "Jezik nastavljen na: ",
            "lang [<regija>|<code>]  nastavi jezik (zdaj ",
            "). Izhodni jezik je -lang.",
            "plush: exit ne sprejema argumentov",
            "napaka: nepričakovan argument '",
            "plush: jezika ni bilo mogoče shraniti: ",
            "napaka: ni vnosa ", " na zadnjem seznamu",
            "  glej: lang", "  glej: lang -help",
            "napaka: neznan jezik ali regija '", "  ali ste mislili: ",
            "' ima regionalne različice; izberite eno",
            "napaka: ni jezikovnega paketa za '", "  nameščeno: ",
            "': brez kodiranja ali modifikatorja", "  apišite: en_us, en-US ali enus");
    case "el":
        return makeUi("el",
            "διαδραστικό κέλυφος UI FreeCLI",
            "Πληκτρολογήστε help για βοήθεια, lang για γλώσσα ή exit για έξοδο.",
            "Ενεργή γλώσσα: ",
            "Κάντε κλικ σε περιοχή ή πληκτρολογήστε: lang <περιοχή|κωδικός> ή lang <αριθμός> (π.χ. lang en-US).",
            "Κάντε κλικ σε γλώσσα ή πληκτρολογήστε: lang <κωδικός> ή lang <αριθμός>.",
            "Η γλώσσα ορίστηκε σε: ",
            "lang [<περιοχή>|<code>]  ορισμός γλώσσας (τώρα ",
            "). Γλώσσα εξόδου: -lang.",
            "plush: το exit δεν δέχεται ορίσματα",
            "σφάλμα: απρόσμενο όρισμα '",
            "plush: δεν ήταν δυνατή η αποθήκευση γλώσσας: ",
            "σφάλμα: δεν υπάρχει καταχώρηση ", " στην τελευταία λίστα",
            "  δείτε: lang", "  δείτε: lang -help",
            "σφάλμα: άγνωστη γλώσσα ή περιοχή '", "  μήπως εννοούσατε: ",
            "' έχει τοπικές παραλλαγές· επιλέξτε μία",
            "σφάλμα: δεν υπάρχει πακέτο γλώσσας για '", "  εγκατεστημένα: ",
            "': χωρίς κωδικοποίηση ή τροποποιητή", "  γράψτε: en_us, en-US ή enus");
    case "tr":
        return makeUi("tr",
            "etkileşimli FreeCLI UI kabuğu",
            "Yardım için help, dil değiştirmek için lang, çıkmak için exit yazın.",
            "Etkin dil: ",
            "Bir bölgeye tıklayın veya yazın: lang <bölge|kod> ya da lang <numara> (örn. lang en-US).",
            "Bir dile tıklayın veya yazın: lang <kod> ya da lang <numara>.",
            "Dil şuna ayarlandı: ",
            "lang [<bölge>|<code>]  dili ayarla (şimdi ",
            "). Çıktı dili: -lang.",
            "plush: exit argüman almaz",
            "hata: beklenmeyen argüman '",
            "plush: dil kaydedilemedi: ",
            "hata: son listede ", ". kayıt yok",
            "  bkz: lang", "  bkz: lang -help",
            "hata: bilinmeyen dil veya bölge '", "  şunu mu demek istediniz: ",
            "' bölgesel varyantlara sahip; birini seçin",
            "hata: şunun için dil paketi yok: '", "  kurulu: ",
            "': kodlama veya değiştirici olamaz", "  yazın: en_us, en-US veya enus");
    case "ca":
        return makeUi("ca",
            "intèrpret d'ordres UI interactiu de FreeCLI",
            "Escriviu help per ajuda, lang per canviar d'idioma o exit per sortir.",
            "Idioma actiu: ",
            "Feu clic a una regió o escriviu: lang <regió|codi> o lang <número> (p. ex. lang en-US).",
            "Feu clic a un idioma o escriviu: lang <codi> o lang <número>.",
            "Idioma definit a: ",
            "lang [<regió>|<code>]  defineix l'idioma (ara ",
            "). Idioma de sortida: -lang.",
            "plush: exit no accepta arguments",
            "error: argument inesperat '",
            "plush: no s'ha pogut desar l'idioma: ",
            "error: no hi ha entrada ", " a l'última llista",
            "  vegeu: lang", "  vegeu: lang -help",
            "error: idioma o regió desconeguts '", "  volíeu dir: ",
            "' té variants regionals; trieu-ne una",
            "error: no hi ha paquet d'idioma per a '", "  instal·lats: ",
            "': sense codificació ni modificador", "  escriviu: en_us, en-US o enus");
    case "ga":
        return makeUi("ga",
            "blaosc UI idirghníomhach FreeCLI",
            "Clóscríobh help le haghaidh cabhrach, lang chun teanga a athrú, nó exit chun scor.",
            "Teanga ghníomhach: ",
            "Cliceáil réigiún nó clóscríobh: lang <réigiún|cód> nó lang <uimhir> (m.sh. lang en-US).",
            "Cliceáil teanga nó clóscríobh: lang <cód> nó lang <uimhir>.",
            "Teanga socraithe go: ",
            "lang [<réigiún>|<code>]  socraigh an teanga (anois ",
            "). Teanga aschuir: -lang.",
            "plush: ní ghlacann exit le hargóintí",
            "earráid: argóint gan choinne '",
            "plush: níorbh fhéidir an teanga a shábháil: ",
            "earráid: níl iontráil ", " sa liosta deireanach",
            "  féach: lang", "  féach: lang -help",
            "earráid: teanga nó réigiún anaithnid '", "  an é seo a bhí uait: ",
            "' — tá leaganacha réigiúnacha ann; roghnaigh ceann",
            "earráid: níl pacáiste teanga ann do '", "  suiteáilte: ",
            "': gan ionchódú ná mionathraitheoir", "  scríobh: en_us, en-US nó enus");
    case "cy":
        return makeUi("cy",
            "cragen UI rhyngweithiol FreeCLI",
            "Teipiwch help am gymorth, lang i newid iaith, neu exit i adael.",
            "Iaith weithredol: ",
            "Cliciwch rhanbarth neu teipiwch: lang <rhanbarth|cod> neu lang <rhif> (e.e. lang en-US).",
            "Cliciwch iaith neu teipiwch: lang <cod> neu lang <rhif>.",
            "Iaith wedi'i gosod i: ",
            "lang [<rhanbarth>|<code>]  gosod iaith (nawr ",
            "). Iaith allbwn: -lang.",
            "plush: nid yw exit yn derbyn dadleuon",
            "gwall: dadl annisgwyl '",
            "plush: methu cadw'r iaith: ",
            "gwall: dim cofnod ", " yn y rhestr ddiwethaf",
            "  gweler: lang", "  gweler: lang -help",
            "gwall: iaith neu ranbarth anhysbys '", "  a olygoch chi: ",
            "' ag amrywiadau rhanbarthol; dewiswch un",
            "gwall: dim pecyn iaith ar gyfer '", "  wedi'u gosod: ",
            "': dim codio na addasydd", "  ysgrifennwch: en_us, en-US neu enus");
    case "et":
        return makeUi("et",
            "interaktiivne FreeCLI UI-kest",
            "Sisesta help abi jaoks, lang keele vahetamiseks või exit väljumiseks.",
            "Aktiivne keel: ",
            "Klõpsa piirkonda või sisesta: lang <piirkond|kood> või lang <number> (nt lang en-US).",
            "Klõpsa keelt või sisesta: lang <kood> või lang <number>.",
            "Keel määratud: ",
            "lang [<piirkond>|<code>]  määra keel (praegu ",
            "). Väljundkeel on -lang.",
            "plush: exit ei võta argumente",
            "viga: ootamatu argument '",
            "plush: keelt ei õnnestunud salvestada: ",
            "viga: kirjet ", " pole viimases loendis",
            "  vt: lang", "  vt: lang -help",
            "viga: tundmatu keel või piirkond '", "  kas mõtlesid: ",
            "' omab piirkondlikke variante; vali üks",
            "viga: keelepakett puudub keelele '", "  paigaldatud: ",
            "': kooditabel ja muutja pole lubatud", "  kirjuta: en_us, en-US või enus");
    case "lv":
        return makeUi("lv",
            "interaktīvā FreeCLI UI čaula",
            "Ievadiet help palīdzībai, lang valodas maiņai vai exit iziešanai.",
            "Aktīvā valoda: ",
            "Noklikšķiniet reģionu vai ievadiet: lang <reģions|kods> vai lang <skaitlis> (piem. lang en-US).",
            "Noklikšķiniet valodu vai ievadiet: lang <kods> vai lang <skaitlis>.",
            "Valoda iestatīta uz: ",
            "lang [<reģions>|<code>]  iestatīt valodu (tagad ",
            "). Izvades valoda: -lang.",
            "plush: exit nepieņem argumentus",
            "kļūda: negaidīts arguments '",
            "plush: neizdevās saglabāt valodu: ",
            "kļūda: pēdējā sarakstā nav ieraksta ", "",
            "  skatīt: lang", "  skatīt: lang -help",
            "kļūda: nezināma valoda vai reģions '", "  vai domājāt: ",
            "' ir reģionālie varianti; izvēlieties vienu",
            "kļūda: nav valodas pakotnes priekš '", "  instalētas: ",
            "': bez kodējuma vai modifikatora", "  rakstiet: en_us, en-US vai enus");
    case "lt":
        return makeUi("lt",
            "interaktyvus FreeCLI UI apvalkalas",
            "Įveskite help pagalbai, lang kalbai pakeisti arba exit išeiti.",
            "Aktyvi kalba: ",
            "Spustelėkite regioną arba įveskite: lang <regionas|kodas> ar lang <numeris> (pvz. lang en-US).",
            "Spustelėkite kalbą arba įveskite: lang <kodas> ar lang <numeris>.",
            "Kalba nustatyta į: ",
            "lang [<regionas>|<code>]  nustatyti kalbą (dabar ",
            "). Išvesties kalba: -lang.",
            "plush: exit nepriima argumentų",
            "klaida: netikėtas argumentas '",
            "plush: nepavyko išsaugoti kalbos: ",
            "klaida: paskutiniame sąraše nėra įrašo ", "",
            "  žr.: lang", "  žr.: lang -help",
            "klaida: nežinoma kalba ar regionas '", "  ar turėjote omenyje: ",
            "' turi regioninių variantų; pasirinkite vieną",
            "klaida: nėra kalbos paketo '", "  įdiegta: ",
            "': be koduotės ar modifikatoriaus", "  rašykite: en_us, en-US arba enus");
    case "vi":
        return makeUi("vi",
            "shell giao diện tương tác FreeCLI",
            "Nhập help để xem hướng dẫn, lang để đổi ngôn ngữ hoặc exit để thoát.",
            "Ngôn ngữ hiện tại: ",
            "Nhấp vào khu vực hoặc nhập: lang <khu vực|mã> hoặc lang <số> (vd: lang en-US).",
            "Nhấp vào ngôn ngữ hoặc nhập: lang <mã> hoặc lang <số>.",
            "Đã chuyển ngôn ngữ sang: ",
            "lang [<khu vực>|<code>]  đặt ngôn ngữ (hiện ",
            "). Ngôn ngữ đầu ra: -lang.",
            "plush: exit không nhận đối số",
            "lỗi: đối số không mong đợi '",
            "plush: không thể lưu ngôn ngữ: ",
            "lỗi: không có mục ", " trong danh sách trước",
            "  xem: lang", "  xem: lang -help",
            "lỗi: ngôn ngữ hoặc khu vực không xác định '", "  có phải bạn muốn: ",
            "' có biến thể khu vực; hãy chọn một",
            "lỗi: không có gói ngôn ngữ cho '", "  đã cài: ",
            "': không kèm bảng mã hoặc bộ sửa đổi", "  viết: en_us, en-US hoặc enus");
    case "th":
        return makeUi("th",
            "เชลล์ UI แบบโต้ตอบของ FreeCLI",
            "พิมพ์ help เพื่อดูวิธีใช้, lang เพื่อเปลี่ยนภาษา หรือ exit เพื่อออก",
            "ภาษาปัจจุบัน: ",
            "คลิกภูมิภาค หรือพิมพ์: lang <ภูมิภาค|รหัส> หรือ lang <หมายเลข> (เช่น lang en-US)",
            "คลิกภาษา หรือพิมพ์: lang <รหัส> หรือ lang <หมายเลข>",
            "เปลี่ยนภาษาเป็น: ",
            "lang [<ภูมิภาค>|<code>]  ตั้งค่าภาษา (ตอนนี้ ",
            "). ภาษาเอาต์พุตคือ -lang",
            "plush: exit ไม่รับอาร์กิวเมนต์",
            "ข้อผิดพลาด: อาร์กิวเมนต์ที่ไม่คาดคิด '",
            "plush: ไม่สามารถบันทึกภาษาได้: ",
            "ข้อผิดพลาด: ไม่มีรายการที่ ", " ในรายการล่าสุด",
            "  ดู: lang", "  ดู: lang -help",
            "ข้อผิดพลาด: ไม่รู้จักภาษาหรือภูมิภาค '", "  คุณหมายถึง: ",
            "' มีตัวแปรตามภูมิภาค โปรดเลือกหนึ่งรายการ",
            "ข้อผิดพลาด: ไม่มีชุดภาษาสำหรับ '", "  ที่ติดตั้ง: ",
            "': ห้ามระบุชุดอักขระหรือตัวปรับแต่ง", "  รูปแบบ: en_us, en-US หรือ enus");
    case "id":
        return makeUi("id",
            "shell UI interaktif FreeCLI",
            "Ketik help untuk bantuan, lang untuk ganti bahasa, atau exit untuk keluar.",
            "Bahasa aktif: ",
            "Klik wilayah, atau ketik: lang <wilayah|kode> atau lang <nomor> (mis. lang en-US).",
            "Klik bahasa, atau ketik: lang <kode> atau lang <nomor>.",
            "Bahasa diatur ke: ",
            "lang [<wilayah>|<code>]  atur bahasa (kini ",
            "). Bahasa keluaran: -lang.",
            "plush: exit tidak menerima argumen",
            "galat: argumen tidak terduga '",
            "plush: gagal menyimpan bahasa: ",
            "galat: tidak ada entri ", " pada daftar terakhir",
            "  lihat: lang", "  lihat: lang -help",
            "galat: bahasa atau wilayah tidak dikenal '", "  maksud Anda: ",
            "' memiliki varian regional; pilih salah satu",
            "galat: tidak ada paket bahasa untuk '", "  terpasang: ",
            "': tanpa codeset atau modifier", "  tulis: en_us, en-US atau enus");
    case "ms":
        return makeUi("ms",
            "shell UI interaktif FreeCLI",
            "Taip help untuk bantuan, lang untuk tukar bahasa, atau exit untuk keluar.",
            "Bahasa aktif: ",
            "Klik rantau, atau taip: lang <rantau|kod> atau lang <nombor> (cth. lang en-US).",
            "Klik bahasa, atau taip: lang <kod> atau lang <nombor>.",
            "Bahasa ditetapkan ke: ",
            "lang [<rantau>|<code>]  tetapkan bahasa (kini ",
            "). Bahasa output: -lang.",
            "plush: exit tidak menerima argumen",
            "ralat: argumen tidak dijangka '",
            "plush: tidak dapat menyimpan bahasa: ",
            "ralat: tiada entri ", " dalam senarai terakhir",
            "  lihat: lang", "  lihat: lang -help",
            "ralat: bahasa atau rantau tidak dikenali '", "  adakah maksud anda: ",
            "' mempunyai varian serantau; pilih satu",
            "ralat: tiada pek bahasa untuk '", "  dipasang: ",
            "': tanpa codeset atau pengubah", "  tulis: en_us, en-US atau enus");
    case "fil":
        return makeUi("fil",
            "interaktibong UI shell ng FreeCLI",
            "Mag-type ng help para sa gabay, lang para palitan ang wika, o exit para umalis.",
            "Aktibong wika: ",
            "I-click ang rehiyon o mag-type: lang <rehiyon|code> o lang <numero> (hal. lang en-US).",
            "I-click ang wika o mag-type: lang <code> o lang <numero>.",
            "Itinakda ang wika sa: ",
            "lang [<rehiyon>|<code>]  itakda ang wika (ngayon ",
            "). Wikang output: -lang.",
            "plush: walang argumento ang exit",
            "error: hindi inaasahang argumento '",
            "plush: hindi ma-save ang wika: ",
            "error: walang entry ", " sa huling listahan",
            "  tingnan: lang", "  tingnan: lang -help",
            "error: hindi kilalang wika o rehiyon '", "  ibig mo bang sabihin: ",
            "' ay may mga rehiyonal na bersyon; pumili ng isa",
            "error: walang pack ng wika para sa '", "  naka-install: ",
            "': walang codeset o modifier", "  isulat: en_us, en-US o enus");
    case "hi":
        return makeUi("hi",
            "FreeCLI इंटरैक्टिव UI शेल",
            "सहायता के लिए help, भाषा बदलने के लिए lang, या बाहर जाने के लिए exit टाइप करें।",
            "सक्रिय भाषा: ",
            "क्षेत्र पर क्लिक करें या लिखें: lang <क्षेत्र|कोड> या lang <संख्या> (उदा. lang en-US)।",
            "भाषा पर क्लिक करें या लिखें: lang <कोड> या lang <संख्या>।",
            "भाषा बदली गई: ",
            "lang [<क्षेत्र>|<code>]  भाषा सेट करें (अभी ",
            ")। आउटपुट भाषा: -lang।",
            "plush: exit कोई तर्क नहीं लेता",
            "त्रुटि: अप्रत्याशित तर्क '",
            "plush: भाषा सहेजी नहीं जा सकी: ",
            "त्रुटि: पिछली सूची में प्रविष्टि ", " नहीं है",
            "  देखें: lang", "  देखें: lang -help",
            "त्रुटि: अज्ञात भाषा या क्षेत्र '", "  क्या आपका मतलब था: ",
            "' के क्षेत्रीय रूप हैं; एक चुनें",
            "त्रुटि: इस भाषा का पैक उपलब्ध नहीं है '", "  इंस्टॉल: ",
            "': कोडसेट या मॉडिफायर नहीं", "  लिखें: en_us, en-US या enus");
    case "bn":
        return makeUi("bn",
            "FreeCLI ইন্টারঅ্যাক্টিভ UI শেল",
            "সহায়তার জন্য help, ভাষা বদলাতে lang, বা বের হতে exit লিখুন।",
            "সক্রিয় ভাষা: ",
            "অঞ্চলে ক্লিক করুন বা লিখুন: lang <অঞ্চল|কোড> বা lang <নম্বর> (যেমন lang en-US)।",
            "ভাষায় ক্লিক করুন বা লিখুন: lang <কোড> বা lang <নম্বর>।",
            "ভাষা পরিবর্তন করা হয়েছে: ",
            "lang [<অঞ্চল>|<code>]  ভাষা সেট করুন (এখন ",
            ")। আউটপুট ভাষা: -lang।",
            "plush: exit কোনো আর্গুমেন্ট নেয় না",
            "ত্রুটি: অপ্রত্যাশিত আর্গুমেন্ট '",
            "plush: ভাষা সংরক্ষণ করা যায়নি: ",
            "ত্রুটি: শেষ তালিকায় ", " নম্বর নেই",
            "  দেখুন: lang", "  দেখুন: lang -help",
            "ত্রুটি: অজানা ভাষা বা অঞ্চল '", "  আপনি কি বোঝাতে চেয়েছেন: ",
            "' এর আঞ্চলিক রূপ রয়েছে; একটি বেছে নিন",
            "ত্রুটি: ভাষা প্যাক নেই '", "  ইনস্টল করা: ",
            "': কোডসেট বা মডিফায়ার চলবে না", "  লিখুন: en_us, en-US বা enus");
    case "ur":
        return makeUi("ur",
            "FreeCLI انٹرایکٹو UI شیل",
            "مدد کے لیے help، زبان بدلنے کے لیے lang، یا نکلنے کے لیے exit لکھیں۔",
            "فعال زبان: ",
            "خطے پر کلک کریں یا لکھیں: lang <خطہ|کوڈ> یا lang <نمبر> (مثلاً lang en-US)۔",
            "زبان پر کلک کریں یا لکھیں: lang <کوڈ> یا lang <نمبر>۔",
            "زبان تبدیل ہو گئی: ",
            "lang [<خطہ>|<code>]  زبان منتخب کریں (موجودہ ",
            ")۔ آؤٹ پٹ زبان: -lang۔",
            "plush: exit کوئی آرگومنٹ نہیں لیتا",
            "خرابی: غیر متوقع آرگومنٹ '",
            "plush: زبان محفوظ نہ ہو سکی: ",
            "خرابی: پچھلی فہرست میں اندراج ", " موجود نہیں",
            "  دیکھیں: lang", "  دیکھیں: lang -help",
            "خرابی: نامعلوم زبان یا خطہ '", "  کیا آپ کی مراد تھی: ",
            "' کی علاقائی اقسام ہیں؛ ایک منتخب کریں",
            "خرابی: اس کے لیے زبان کا پیک موجود نہیں '", "  نصب شدہ: ",
            "': کوڈ سیٹ یا موڈیفائر نہیں", "  لکھیں: en_us، en-US یا enus");
    case "pa-Guru":
        return makeUi("pa-Guru",
            "FreeCLI ਇੰਟਰਐਕਟਿਵ UI ਸ਼ੈੱਲ",
            "ਮਦਦ ਲਈ help, ਭਾਸ਼ਾ ਬਦਲਣ ਲਈ lang, ਜਾਂ ਬਾਹਰ ਜਾਣ ਲਈ exit ਲਿਖੋ।",
            "ਮੌਜੂਦਾ ਭਾਸ਼ਾ: ",
            "ਖੇਤਰ 'ਤੇ ਕਲਿੱਕ ਕਰੋ ਜਾਂ ਲਿਖੋ: lang <ਖੇਤਰ|ਕੋਡ> ਜਾਂ lang <ਨੰਬਰ> (ਜਿਵੇਂ lang en-US)।",
            "ਭਾਸ਼ਾ 'ਤੇ ਕਲਿੱਕ ਕਰੋ ਜਾਂ ਲਿਖੋ: lang <ਕੋਡ> ਜਾਂ lang <ਨੰਬਰ>।",
            "ਭਾਸ਼ਾ ਬਦਲੀ ਗਈ: ",
            "lang [<ਖੇਤਰ>|<code>]  ਭਾਸ਼ਾ ਚੁਣੋ (ਹੁਣ ",
            ")। ਆਉਟਪੁੱਟ ਭਾਸ਼ਾ: -lang।",
            "plush: exit ਕੋਈ ਆਰਗੂਮੈਂਟ ਨਹੀਂ ਲੈਂਦਾ",
            "ਗਲਤੀ: ਅਣਉਚਿਤ ਆਰਗੂਮੈਂਟ '",
            "plush: ਭਾਸ਼ਾ ਸੰਭਾਲੀ ਨਹੀਂ ਜਾ ਸਕੀ: ",
            "ਗਲਤੀ: ਪਿਛਲੀ ਸੂਚੀ ਵਿੱਚ ਇੰਦਰਾਜ ", " ਨਹੀਂ ਹੈ",
            "  ਦੇਖੋ: lang", "  ਦੇਖੋ: lang -help",
            "ਗਲਤੀ: ਅਣਜਾਣ ਭਾਸ਼ਾ ਜਾਂ ਖੇਤਰ '", "  ਕੀ ਤੁਹਾਡਾ ਮਤਲਬ ਸੀ: ",
            "' ਦੇ ਖੇਤਰੀ ਰੂਪ ਹਨ; ਇੱਕ ਚੁਣੋ",
            "ਗਲਤੀ: ਇਸ ਲਈ ਭਾਸ਼ਾ ਪੈਕ ਨਹੀਂ ਹੈ '", "  ਇੰਸਟਾਲ: ",
            "': ਕੋਡਸੈੱਟ ਜਾਂ ਮੋਡੀਫਾਇਰ ਨਹੀਂ", "  ਲਿਖੋ: en_us, en-US ਜਾਂ enus");
    case "pa-Arab":
        return makeUi("pa-Arab",
            "FreeCLI انٹرایکٹو UI شیل",
            "مدد لئی help، بولی بدلن لئی lang، یا باہر جان لئی exit لکھو۔",
            "موجودہ بولی: ",
            "علاقے اتے کلک کرو یا لکھو: lang <علاقہ|کوڈ> یا lang <نمبر> (مثلاً lang en-US)۔",
            "بولی اتے کلک کرو یا لکھو: lang <کوڈ> یا lang <نمبر>۔",
            "بولی بدل گئی: ",
            "lang [<علاقہ>|<code>]  بولی چنو (ہن ",
            ")۔ آؤٹ پٹ بولی: -lang۔",
            "plush: exit کوئی دلیل نہیں لیندا",
            "خرابی: غیر متوقع دلیل '",
            "plush: بولی محفوظ نہیں ہو سکی: ",
            "خرابی: پچھلی لسٹ وچ اندراج ", " نہیں اے",
            "  ویکھو: lang", "  ویکھو: lang -help",
            "خرابی: انجان بولی یا علاقہ '", "  کیہ تہاڈا مطلب سی: ",
            "' دیاں علاقائی قسماں ہن؛ اک چنو",
            "خرابی: ایہدی بولی دا پیک نہیں '", "  نصب: ",
            "': کوڈسیٹ یا موڈیفائر نہیں", "  لکھو: en_us، en-US یا enus");
    case "ta":
        return makeUi("ta",
            "FreeCLI ஊடாடும் UI ஷெல்",
            "உதவிக்கு help, மொழி மாற்ற lang, வெளியேற exit என தட்டச்சு செய்க.",
            "செயலில் உள்ள மொழி: ",
            "மண்டலத்தை கிளிக் செய்க அல்லது தட்டச்சு செய்க: lang <மண்டலம்|குறியீடு> அல்லது lang <எண்> (எ.கா. lang en-US).",
            "மொழியை கிளிக் செய்க அல்லது தட்டச்சு செய்க: lang <குறியீடு> அல்லது lang <எண்>.",
            "மொழி மாற்றப்பட்டது: ",
            "lang [<மண்டலம்>|<code>]  மொழி அமை (தற்போது ",
            "). வெளியீட்டு மொழி: -lang.",
            "plush: exit அளவுருக்களை ஏற்காது",
            "பிழை: எதிர்பாராத அளவுரு '",
            "plush: மொழியை சேமிக்க முடியவில்லை: ",
            "பிழை: முந்தைய பட்டியலில் எண் ", " இல்லை",
            "  பார்க்க: lang", "  பார்க்க: lang -help",
            "பிழை: அறியப்படாத மொழி அல்லது மண்டலம் '", "  நீங்கள் குறிப்பிட்டது: ",
            "' பிராந்திய வகைகள் உள்ளன; ஒன்றை தேர்க",
            "பிழை: மொழித் தொகுப்பு இல்லை '", "  நிறுவப்பட்டது: ",
            "': குறியீட்டுத்தொகுப்பு கூடாது", "  எழுதுக: en_us, en-US அல்லது enus");
    case "ar":
        return makeUi("ar",
            "صدفة واجهة مستخدم تفاعلية من FreeCLI",
            "اكتب help للمساعدة، وlang لتغيير اللغة، وexit للخروج.",
            "اللغة النشطة: ",
            "انقر على منطقة أو اكتب: lang <منطقة|رمز> أو lang <رقم> (مثال: lang en-US).",
            "انقر على لغة أو اكتب: lang <رمز> أو lang <رقم>.",
            "تم تغيير اللغة إلى: ",
            "lang [<منطقة>|<code>]  تعيين اللغة (الحالية ",
            "). لغة الإخراج: -lang.",
            "plush: الأمر exit لا يقبل معاملات",
            "خطأ: معامل غير متوقع '",
            "plush: تعذّر حفظ اللغة: ",
            "خطأ: لا يوجد عنصر ", " في القائمة الأخيرة",
            "  انظر: lang", "  انظر: lang -help",
            "خطأ: لغة أو منطقة غير معروفة '", "  هل قصدت: ",
            "' له متغيرات إقليمية؛ اختر واحدًا",
            "خطأ: لا توجد حزمة لغة لـ '", "  المثبّتة: ",
            "': بدون ترميز أو معدّل", "  اكتب: en_us أو en-US أو enus");
    case "fa":
        return makeUi("fa",
            "پوسته تعاملی رابط کاربری FreeCLI",
            "برای راهنما help، برای تغییر زبان lang و برای خروج exit را بنویسید.",
            "زبان فعال: ",
            "روی یک منطقه کلیک کنید یا بنویسید: lang <منطقه|کد> یا lang <شماره> (مثلاً lang en-US).",
            "روی یک زبان کلیک کنید یا بنویسید: lang <کد> یا lang <شماره>.",
            "زبان تغییر کرد به: ",
            "lang [<منطقه>|<code>]  تنظیم زبان (اکنون ",
            "). زبان خروجی: -lang.",
            "plush: دستور exit آرگومانی نمی‌پذیرد",
            "خطا: آرگومان غیرمنتظره '",
            "plush: ذخیره زبان ممکن نشد: ",
            "خطا: مورد ", " در فهرست قبلی نیست",
            "  ببینید: lang", "  ببینید: lang -help",
            "خطا: زبان یا منطقه ناشناخته '", "  آیا منظورتان بود: ",
            "' گونه‌های منطقه‌ای دارد؛ یکی را انتخاب کنید",
            "خطا: بسته زبانی برای '", "  نصب‌شده: ",
            "': بدون کدگذاری یا اصلاح‌گر", "  بنویسید: en_us، en-US یا enus");
    case "he":
        return makeUi("he",
            "מעטפת UI אינטראקטיבית של FreeCLI",
            "הקלד help לעזרה, lang להחלפת שפה, או exit ליציאה.",
            "שפה פעילה: ",
            "לחץ על אזור או הקלד: lang <אזור|קוד> או lang <מספר> (למשל lang en-US).",
            "לחץ על שפה או הקלד: lang <קוד> או lang <מספר>.",
            "השפה הוחלפה ל: ",
            "lang [<אזור>|<code>]  בחירת שפה (כעת ",
            "). שפת פלט: -lang.",
            "plush: exit אינו מקבל ארגומנטים",
            "שגיאה: ארגומנט לא צפוי '",
            "plush: לא ניתן לשמור את השפה: ",
            "שגיאה: אין פריט ", " ברשימה האחרונה",
            "  ראה: lang", "  ראה: lang -help",
            "שגיאה: שפה או אזור לא מוכרים '", "  האם התכוונת ל: ",
            "' כולל גרסאות אזוריות; בחר אחת",
            "שגיאה: אין חבילת שפה עבור '", "  מותקנות: ",
            "': ללא קידוד או משנה", "  כתוב: en_us, en-US או enus");
    case "sw":
        return makeUi("sw",
            "ganda shirikishi la UI la FreeCLI",
            "Andika help kwa msaada, lang kubadili lugha, au exit kutoka.",
            "Lugha inayotumika: ",
            "Bofya eneo au andika: lang <eneo|msimbo> au lang <nambari> (mf. lang en-US).",
            "Bofya lugha au andika: lang <msimbo> au lang <nambari>.",
            "Lugha imewekwa kuwa: ",
            "lang [<eneo>|<code>]  weka lugha (sasa ",
            "). Lugha ya matokeo: -lang.",
            "plush: exit haipokei hoja",
            "kosa: hoja isiyotarajiwa '",
            "plush: imeshindwa kuhifadhi lugha: ",
            "kosa: hakuna kipengee ", " kwenye orodha ya mwisho",
            "  tazama: lang", "  tazama: lang -help",
            "kosa: lugha au eneo lisilojulikana '", "  je, ulimaanisha: ",
            "' ina lahaja za kikanda; chagua moja",
            "kosa: hakuna kifurushi cha lugha kwa '", "  zilizowekwa: ",
            "': bila msimbo wa herufi", "  andika: en_us, en-US au enus");
    case "am":
        return makeUi("am",
            "የFreeCLI በይነተገናኝ UI ሼል",
            "ለእርዳታ help፣ ቋንቋ ለመቀየር lang፣ ለመውጣት exit ይተይቡ።",
            "ንቁ ቋንቋ: ",
            "ክልል ይጫኑ ወይም ይተይቡ: lang <ክልል|ኮድ> ወይም lang <ቁጥር> (ለምሳሌ lang en-US)።",
            "ቋንቋ ይጫኑ ወይም ይተይቡ: lang <ኮድ> ወይም lang <ቁጥር>።",
            "ቋንቋ ተቀይሯል ወደ: ",
            "lang [<ክልል>|<code>]  ቋንቋ ይምረጡ (አሁን ",
            ")። የውጤት ቋንቋ: -lang።",
            "plush: exit መለኪያ አይቀበልም",
            "ስህተት: ያልተጠበቀ መለኪያ '",
            "plush: ቋንቋውን ማስቀመጥ አልተቻለም: ",
            "ስህተት: በመጨረሻው ዝርዝር ውስጥ ", " የለም",
            "  ይመልከቱ: lang", "  ይመልከቱ: lang -help",
            "ስህተት: ያልታወቀ ቋንቋ ወይም ክልል '", "  ማለት የፈለጉት: ",
            "' ክልላዊ ልዩነቶች አሉት፤ አንዱን ይምረጡ",
            "ስህተት: የቋንቋ ጥቅል የለም ለ '", "  የተጫኑ: ",
            "': ያለ ኮድሴት ወይም ማሻሻያ", "  ይጻፉ: en_us, en-US ወይም enus");
    case "ha":
        return makeUi("ha",
            "harsashin UI mai mu'amala na FreeCLI",
            "Rubuta help don taimako, lang don canja harshe, ko exit don fita.",
            "Harshe mai aiki: ",
            "Danna yanki ko rubuta: lang <yanki|lamba> ko lang <lamba> (misali lang en-US).",
            "Danna harshe ko rubuta: lang <lamba> ko lang <lamba>.",
            "An canja harshe zuwa: ",
            "lang [<yanki>|<code>]  saita harshe (yanzu ",
            "). Harshen fitarwa: -lang.",
            "plush: exit baya karɓar hujja",
            "kuskure: hujja maras tsammani '",
            "plush: ba a iya adana harshe ba: ",
            "kuskure: babu shigarwa ", " a cikin jerin karshe",
            "  duba: lang", "  duba: lang -help",
            "kuskure: harshe ko yanki maras sani '", "  kana nufin: ",
            "' yana da nau'ikan yanki; zaɓi ɗaya",
            "kuskure: babu kunshin harshe don '", "  an shigar: ",
            "': babu codeset ko modifier", "  rubuta: en_us, en-US ko enus");
    case "yo":
        return makeUi("yo",
            "ìkàwé UI alábàáṣepọ̀ FreeCLI",
            "Tẹ help fún ìrànwọ́, lang láti yí èdè padà, tàbí exit láti jáde.",
            "Èdè tó ń ṣiṣẹ́: ",
            "Tẹ agbègbè kan tàbí kọ: lang <agbègbè|kóòdù> tàbí lang <nọ́mbà> (àp. lang en-US).",
            "Tẹ èdè kan tàbí kọ: lang <kóòdù> tàbí lang <nọ́mbà>.",
            "A ti ṣètò èdè sí: ",
            "lang [<agbègbè>|<code>]  ṣètò èdè (báyìí ",
            "). Èdè àbájáde: -lang.",
            "plush: exit kò gba àríyànjiyàn",
            "àṣìṣe: àríyànjiyàn àìròtẹ́lẹ̀ '",
            "plush: kò lè fi èdè pamọ́: ",
            "àṣìṣe: kò sí nǹkan ", " nínú àtòjọ tó kẹ́yìn",
            "  wo: lang", "  wo: lang -help",
            "àṣìṣe: èdè tàbí agbègbè àìmọ̀ '", "  ṣé o ní lọ́kàn: ",
            "' ní oríṣi agbègbè; yan ọ̀kan",
            "àṣìṣe: kò sí àkójọ èdè fún '", "  tí a fi sori ẹrọ: ",
            "': láìsí codeset tàbí modifier", "  kọ: en_us, en-US tàbí enus");
    case "zu":
        return makeUi("zu",
            "igobolondo le-UI elisebenzisanayo le-FreeCLI",
            "Thayipha help ngosizo, lang ukushintsha ulimi, noma exit ukuphuma.",
            "Ulimi olusebenzayo: ",
            "Chofoza isifunda noma thayipha: lang <isifunda|ikhodi> noma lang <inombolo> (isb. lang en-US).",
            "Chofoza ulimi noma thayipha: lang <ikhodi> noma lang <inombolo>.",
            "Ulimi lusethwe ku: ",
            "lang [<isifunda>|<code>]  setha ulimi (manje ",
            "). Ulimi lokukhipha: -lang.",
            "plush: i-exit ayamukeli ama-argument",
            "iphutha: i-argument engalindelekile '",
            "plush: ayikwazanga ukulondoloza ulimi: ",
            "iphutha: alukho uhla ", " ohlwini lokugcina",
            "  buka: lang", "  buka: lang -help",
            "iphutha: ulimi noma isifunda esingaziwa '", "  ubusho ukuthi: ",
            "' inezinhlobo zesifunda; khetha eyodwa",
            "iphutha: alikho iphakheji lolimi le '", "  okufakiwe: ",
            "': ngaphandle kwe-codeset", "  bhala: en_us, en-US noma enus");
    case "af":
        return makeUi("af",
            "interaktiewe FreeCLI UI-dop",
            "Tik help vir hulp, lang om taal te verander, of exit om te sluit.",
            "Aktiewe taal: ",
            "Klik op 'n streek of tik: lang <streek|kode> of lang <nommer> (bv. lang en-US).",
            "Klik op 'n taal of tik: lang <kode> of lang <nommer>.",
            "Taal gestel na: ",
            "lang [<streek>|<code>]  stel taal (nou ",
            "). Uitvoertaal is -lang.",
            "plush: exit aanvaar geen argumente nie",
            "fout: onverwagte argument '",
            "plush: kon nie die taal stoor nie: ",
            "fout: geen inskrywing ", " in die laaste lys nie",
            "  sien: lang", "  sien: lang -help",
            "fout: onbekende taal of streek '", "  het jy bedoel: ",
            "' het streeksvariante; kies een",
            "fout: geen taalpakket vir '", "  geïnstalleer: ",
            "': sonder karakterstel of wysiger", "  skryf: en_us, en-US of enus");
    case "eo":
        return makeUi("eo",
            "interaga UI-ŝelo de FreeCLI",
            "Tajpu help por helpo, lang por ŝanĝi lingvon, aŭ exit por eliri.",
            "Aktiva lingvo: ",
            "Alklaku regionon aŭ tajpu: lang <regiono|kodo> aŭ lang <numero> (ekz. lang en-US).",
            "Alklaku lingvon aŭ tajpu: lang <kodo> aŭ lang <numero>.",
            "Lingvo agordita al: ",
            "lang [<regiono>|<code>]  agordi lingvon (nun ",
            "). Eliga lingvo: -lang.",
            "plush: exit ne akceptas argumentojn",
            "eraro: neatendita argumento '",
            "plush: ne eblis konservi la lingvon: ",
            "eraro: neniu ero ", " en la lasta listo",
            "  vidu: lang", "  vidu: lang -help",
            "eraro: nekonata lingvo aŭ regiono '", "  ĉu vi celis: ",
            "' havas regionajn variantojn; elektu unu",
            "eraro: mankas lingvopakaĵo por '", "  instalitaj: ",
            "': sen signaro aŭ modifilo", "  skribu: en_us, en-US aŭ enus");
    case "mi":
        return makeUi("mi",
            "anga UI tauwhitiwhiti a FreeCLI",
            "Patohia help mō te āwhina, lang hei huri reo, exit rānei hei puta.",
            "Reo hohe: ",
            "Pāwhiritia he rohe, patohia rānei: lang <rohe|waehere> me lang <tau> (hei tauira lang en-US).",
            "Pāwhiritia he reo, patohia rānei: lang <waehere> me lang <tau>.",
            "Kua whakatakotoria te reo ki: ",
            "lang [<rohe>|<code>]  tautuhi reo (ināianei ",
            "). Reo putanga: -lang.",
            "plush: kāore he tohenga mō exit",
            "hapa: tohenga ohorere '",
            "plush: kāore i taea te tiaki i te reo: ",
            "hapa: kāore he urunga ", " i te rārangi whakamutunga",
            "  tirohia: lang", "  tirohia: lang -help",
            "hapa: reo, rohe rānei kāore i mōhiotia '", "  ko tēnei pea: ",
            "' he momo ā-rohe; kōwhiria tētahi",
            "hapa: kāore he kete reo mō '", "  kua tāutahia: ",
            "': kāore he codeset", "  tuhia: en_us, en-US rānei enus");
    default:
        return makeUi("en",
            "FreeCLI interactive UI shell",
            "Type help for usage, lang to switch language, or exit to quit.",
            "Active language: ",
            "Click a region, or type: lang <region|code>, or lang <number> (e.g. lang en-US).",
            "Click a language, or type: lang <code>, or lang <number>.",
            "Language set to: ",
            "lang [<region>|<code>]  set the language (now ",
            "). Output language is -lang.",
            "plush: exit takes no arguments",
            "error: unexpected argument '",
            "plush: could not save the language: ",
            "error: no entry ", " in the last list",
            "  see: lang", "  see: lang -help",
            "error: unknown language or region '", "  did you mean: ",
            "' has regional variants; pick one",
            "error: no language pack for '", "  installed: ",
            "': no codeset or modifier", "  write: en_us, en-US or enus");
    }
}

string localizedRegion(string canonicalRegion, string localeCode) @safe pure
{
    int idx = -1;
    switch (canonicalRegion.toLower())
    {
    case "africa":   idx = 0; break;
    case "americas": idx = 1; break;
    case "asia":     idx = 2; break;
    case "europe":   idx = 3; break;
    case "oceania":  idx = 4; break;
    case "other":    idx = 5; break;
    default: return canonicalRegion;
    }

    static immutable string[6] en = ["Africa", "Americas", "Asia", "Europe", "Oceania", "Other"];
    static immutable string[6] es = ["África", "Américas", "Asia", "Europa", "Oceanía", "Otros"];
    static immutable string[6] fr = ["Afrique", "Amériques", "Asie", "Europe", "Océanie", "Autres"];
    static immutable string[6] de = ["Afrika", "Amerika", "Asien", "Europa", "Ozeanien", "Andere"];
    static immutable string[6] pt = ["África", "Américas", "Ásia", "Europa", "Oceania", "Outros"];
    static immutable string[6] zhHans = ["非洲", "美洲", "亚洲", "欧洲", "大洋洲", "其他"];
    static immutable string[6] zhHant = ["非洲", "美洲", "亞洲", "歐洲", "大洋洲", "其他"];
    static immutable string[6] ja = ["アフリカ", "アメリカ大陸", "アジア", "ヨーロッパ", "オセアニア", "その他"];
    static immutable string[6] ko = ["아프리카", "아메리카", "아시아", "유럽", "오세아니아", "기타"];
    static immutable string[6] it = ["Africa", "Americhe", "Asia", "Europa", "Oceania", "Altro"];
    static immutable string[6] nl = ["Afrika", "Amerika", "Azië", "Europa", "Oceanië", "Overig"];
    static immutable string[6] sv = ["Afrika", "Amerika", "Asien", "Europa", "Oceanien", "Övrigt"];
    static immutable string[6] da = ["Afrika", "Amerika", "Asien", "Europa", "Oceanien", "Andet"];
    static immutable string[6] nb = ["Afrika", "Amerika", "Asia", "Europa", "Oseania", "Annet"];
    static immutable string[6] nn = ["Afrika", "Amerika", "Asia", "Europa", "Oseania", "Anna"];
    static immutable string[6] fi = ["Afrikka", "Amerikka", "Aasia", "Eurooppa", "Oseania", "Muut"];
    static immutable string[6] is_ = ["Afríka", "Ameríka", "Asía", "Evrópa", "Eyjaálfa", "Annað"];
    static immutable string[6] pl = ["Afryka", "Ameryka", "Azja", "Europa", "Oceania", "Inne"];
    static immutable string[6] cs = ["Afrika", "Amerika", "Asie", "Evropa", "Oceánie", "Ostatní"];
    static immutable string[6] sk = ["Afrika", "Amerika", "Ázia", "Európa", "Oceánia", "Ostatné"];
    static immutable string[6] hu = ["Afrika", "Amerika", "Ázsia", "Európa", "Óceánia", "Egyéb"];
    static immutable string[6] ro = ["Africa", "Americi", "Asia", "Europa", "Oceania", "Altele"];
    static immutable string[6] bg = ["Африка", "Америка", "Азия", "Европа", "Океания", "Други"];
    static immutable string[6] uk = ["Африка", "Америка", "Азія", "Європа", "Океанія", "Інші"];
    static immutable string[6] ru = ["Африка", "Америка", "Азия", "Европа", "Океания", "Другие"];
    static immutable string[6] srLatn = ["Afrika", "Amerika", "Azija", "Evropa", "Okeanija", "Ostalo"];
    static immutable string[6] srCyrl = ["Африка", "Америка", "Азија", "Европа", "Океанија", "Остало"];
    static immutable string[6] hr = ["Afrika", "Amerika", "Azija", "Europa", "Oceanija", "Ostalo"];
    static immutable string[6] bs = ["Afrika", "Amerika", "Azija", "Evropa", "Okeanija", "Ostalo"];
    static immutable string[6] sl = ["Afrika", "Amerika", "Azija", "Evropa", "Oceanija", "Drugo"];
    static immutable string[6] el = ["Αφρική", "Αμερική", "Ασία", "Ευρώπη", "Ωκεανία", "Άλλα"];
    static immutable string[6] tr = ["Afrika", "Amerika", "Asya", "Avrupa", "Okyanusya", "Diğer"];
    static immutable string[6] ca = ["Àfrica", "Amèrica", "Àsia", "Europa", "Oceania", "Altres"];
    static immutable string[6] ga = ["An Afraic", "Meiriceá", "An Áise", "An Eoraip", "An Aigéine", "Eile"];
    static immutable string[6] cy = ["Affrica", "America", "Asia", "Ewrop", "Oceania", "Arall"];
    static immutable string[6] et = ["Aafrika", "Ameerika", "Aasia", "Euroopa", "Okeaania", "Muu"];
    static immutable string[6] lv = ["Āfrika", "Amerika", "Āzija", "Eiropa", "Okeānija", "Citi"];
    static immutable string[6] lt = ["Afrika", "Amerika", "Azija", "Europa", "Okeanija", "Kita"];
    static immutable string[6] vi = ["Châu Phi", "Châu Mỹ", "Châu Á", "Châu Âu", "Châu Đại Dương", "Khác"];
    static immutable string[6] th = ["แอฟริกา", "อเมริกา", "เอเชีย", "ยุโรป", "โอเชียเนีย", "อื่นๆ"];
    static immutable string[6] id = ["Afrika", "Amerika", "Asia", "Eropa", "Oseania", "Lainnya"];
    static immutable string[6] ms = ["Afrika", "Amerika", "Asia", "Eropah", "Oceania", "Lain-lain"];
    static immutable string[6] fil = ["Aprika", "Amerika", "Asya", "Europa", "Oceania", "Iba pa"];
    static immutable string[6] hi = ["अफ़्रीका", "अमेरिका", "एशिया", "यूरोप", "ओशिनिया", "अन्य"];
    static immutable string[6] bn = ["আফ্রিকা", "আমেরিকা", "এশিয়া", "ইউরোপ", "ওশেনিয়া", "অন্যান্য"];
    static immutable string[6] ur = ["افریقہ", "امریکہ", "ایشیا", "یورپ", "اوشیانا", "دیگر"];
    static immutable string[6] paGuru = ["ਅਫ਼ਰੀਕਾ", "ਅਮਰੀਕਾ", "ਏਸ਼ੀਆ", "ਯੂਰਪ", "ਓਸ਼ੀਨੀਆ", "ਹੋਰ"];
    static immutable string[6] paArab = ["افریقہ", "امریکہ", "ایشیا", "یورپ", "اوشیانا", "ہور"];
    static immutable string[6] ta = ["ஆப்பிரிக்கா", "அமெரிக்கா", "ஆசியா", "ஐரோப்பா", "ஓசியானியா", "மற்றவை"];
    static immutable string[6] ar = ["أفريقيا", "الأمريكتان", "آسيا", "أوروبا", "أوقيانوسيا", "أخرى"];
    static immutable string[6] fa = ["آفریقا", "آمریکا", "آسیا", "اروپا", "اقیانوسیه", "سایر"];
    static immutable string[6] he = ["אפריקה", "אמריקה", "אסיה", "אירופה", "אוקיאניה", "אחר"];
    static immutable string[6] sw = ["Afrika", "Amerika", "Asia", "Ulaya", "Oceania", "Nyingine"];
    static immutable string[6] am = ["አፍሪካ", "አሜሪካ", "እስያ", "አውሮፓ", "ኦሺኒያ", "ሌሎች"];
    static immutable string[6] ha = ["Afirka", "Amurka", "Asiya", "Turai", "Oceania", "Sauran"];
    static immutable string[6] yo = ["Áfíríkà", "Amẹ́ríkà", "Éṣíà", "Yúróòpù", "Oṣéánìà", "Àwọn mìíràn"];
    static immutable string[6] zu = ["i-Afrika", "i-Melika", "i-Asia", "i-Yurophu", "i-Oceania", "Okunye"];
    static immutable string[6] af = ["Afrika", "Amerika", "Asië", "Europa", "Oseanië", "Ander"];
    static immutable string[6] eo = ["Afriko", "Ameriko", "Azio", "Eŭropo", "Oceanio", "Aliaj"];
    static immutable string[6] mi = ["Āwherika", "Amerika", "Āhia", "Ūropi", "Ōteania", "Ētahi atu"];

    switch (resolveUiBucket(localeCode))
    {
    case "es":      return es[idx];
    case "fr":      return fr[idx];
    case "de":      return de[idx];
    case "pt":      return pt[idx];
    case "zh-Hans": return zhHans[idx];
    case "zh-Hant": return zhHant[idx];
    case "ja":      return ja[idx];
    case "ko":      return ko[idx];
    case "it":      return it[idx];
    case "nl":      return nl[idx];
    case "sv":      return sv[idx];
    case "da":      return da[idx];
    case "nb":      return nb[idx];
    case "nn":      return nn[idx];
    case "fi":      return fi[idx];
    case "is":      return is_[idx];
    case "pl":      return pl[idx];
    case "cs":      return cs[idx];
    case "sk":      return sk[idx];
    case "hu":      return hu[idx];
    case "ro":      return ro[idx];
    case "bg":      return bg[idx];
    case "uk":      return uk[idx];
    case "ru":      return ru[idx];
    case "sr-Latn": return srLatn[idx];
    case "sr-Cyrl": return srCyrl[idx];
    case "hr":      return hr[idx];
    case "bs":      return bs[idx];
    case "sl":      return sl[idx];
    case "el":      return el[idx];
    case "tr":      return tr[idx];
    case "ca":      return ca[idx];
    case "ga":      return ga[idx];
    case "cy":      return cy[idx];
    case "et":      return et[idx];
    case "lv":      return lv[idx];
    case "lt":      return lt[idx];
    case "vi":      return vi[idx];
    case "th":      return th[idx];
    case "id":      return id[idx];
    case "ms":      return ms[idx];
    case "fil":     return fil[idx];
    case "hi":      return hi[idx];
    case "bn":      return bn[idx];
    case "ur":      return ur[idx];
    case "pa-Guru": return paGuru[idx];
    case "pa-Arab": return paArab[idx];
    case "ta":      return ta[idx];
    case "ar":      return ar[idx];
    case "fa":      return fa[idx];
    case "he":      return he[idx];
    case "sw":      return sw[idx];
    case "am":      return am[idx];
    case "ha":      return ha[idx];
    case "yo":      return yo[idx];
    case "zu":      return zu[idx];
    case "af":      return af[idx];
    case "eo":      return eo[idx];
    case "mi":      return mi[idx];
    default:        return en[idx];
    }
}

/// Maps localized region names back to their canonical catalog region name.
string normalizeRegionQuery(string input) @safe pure
{
    auto low = input.toLower();
    switch (low)
    {
    case "africa":
    case "áfrica":
    case "afrique":
    case "afrika":
    case "afrikka":
    case "afríka":
    case "afryka":
    case "àfrica":
    case "aafrika":
    case "āfrika":
    case "aprika":
    case "afriko":
    case "āwherika":
    case "非洲":
    case "アフリカ":
    case "아프리카":
    case "африка":
    case "αφρική":
    case "أفريقيا":
    case "آفریقا":
    case "אפריקה":
    case "अफ़्रीका":
        return "Africa";
    case "americas":
    case "américas":
    case "amériques":
    case "amerika":
    case "amerik":
    case "americhe":
    case "amerikka":
    case "ameríka":
    case "ameryka":
    case "americi":
    case "amèrica":
    case "ameerika":
    case "america":
    case "ameriko":
    case "美洲":
    case "アメリカ大陸":
    case "아메리카":
    case "америка":
    case "αμερική":
    case "الأمريكتان":
    case "آمریکا":
    case "אמריקה":
    case "अमेरिका":
        return "Americas";
    case "asia":
    case "ásia":
    case "asie":
    case "asien":
    case "azië":
    case "aasia":
    case "asía":
    case "azja":
    case "ázia":
    case "ázsia":
    case "азия":
    case "азія":
    case "азија":
    case "azija":
    case "asya":
    case "àsia":
    case "āzija":
    case "asië":
    case "azio":
    case "āhia":
    case "亚洲":
    case "亞洲":
    case "アジア":
    case "아시아":
    case "ασία":
    case "آسيا":
    case "آسیا":
    case "אסיה":
    case "एशिया":
        return "Asia";
    case "europe":
    case "europa":
    case "europ":
    case "eurooppa":
    case "evrópa":
    case "evropa":
    case "európa":
    case "avrupa":
    case "eiropa":
    case "eropa":
    case "eropah":
    case "ulaya":
    case "turai":
    case "eŭropo":
    case "ūropi":
    case "欧洲":
    case "歐洲":
    case "ヨーロッパ":
    case "유럽":
    case "европа":
    case "європа":
    case "ευρώπη":
    case "أوروبا":
    case "اروپا":
    case "אירופה":
    case "यूरोप":
        return "Europe";
    case "oceania":
    case "oceanía":
    case "océanie":
    case "ozeanien":
    case "oceanië":
    case "oceanien":
    case "oseania":
    case "oseanië":
    case "oceánie":
    case "oceánia":
    case "óceánia":
    case "okeanija":
    case "oceanija":
    case "okyanusya":
    case "okeaania":
    case "okeānija":
    case "oceanio":
    case "ōteania":
    case "大洋洲":
    case "オセアニア":
    case "오세아니아":
    case "океания":
    case "океанія":
    case "ωκεανία":
    case "أوقيانوسيا":
    case "اقیانوسیه":
    case "אוקיאניה":
    case "ओशिनिया":
        return "Oceania";
    case "other":
    case "otros":
    case "autres":
    case "andere":
    case "outros":
    case "altro":
    case "overig":
    case "övrigt":
    case "andet":
    case "annet":
    case "anna":
    case "muut":
    case "annað":
    case "inne":
    case "ostatní":
    case "ostatné":
    case "egyéb":
    case "altele":
    case "други":
    case "інші":
    case "другие":
    case "ostalo":
    case "остало":
    case "drugo":
    case "άλλα":
    case "diğer":
    case "altres":
    case "eile":
    case "arall":
    case "muu":
    case "citi":
    case "kita":
    case "khác":
    case "lainnya":
    case "lain-lain":
    case "iba pa":
    case "ander":
    case "aliaj":
    case "ētahi atu":
    case "其他":
    case "その他":
    case "기타":
    case "أخرى":
    case "سایر":
    case "אחר":
    case "अन्य":
        return "Other";
    default:
        return input;
    }
}

string hintLangSuffix(string localeCode) @safe pure
{
    return uiFor(localeCode).langHintSuffix;
}

unittest
{
    import plush.langcodes_catalog : LangcodesCatalog;

    auto cat = new LangcodesCatalog();
    auto allRows = cat.all();
    assert(allRows.length >= 150);

    // Every single shipped tag in `langcodes` must map to its exact native UI bucket.
    foreach (row; allRows)
    {
        auto bucket = resolveUiBucket(row.canonical);
        auto ui = uiFor(row.canonical);
        assert(ui.langCode == bucket, "Missing UI bucket for " ~ row.canonical ~ " (expected " ~ bucket ~ ", got " ~ ui.langCode ~ ")");
        assert(ui.welcomeTagline.length > 0);
        assert(ui.activeLanguageLabel.length > 0);
        foreach (reg; ["Africa", "Americas", "Asia", "Europe", "Oceania", "Other"])
        {
            assert(localizedRegion(reg, row.canonical).length > 0);
        }
    }

    // Spot-check script splits and dialect grouping.
    assert(resolveUiBucket("es-AR") == "es");
    assert(resolveUiBucket("es-CO") == "es");
    assert(resolveUiBucket("es-MX") == "es");
    assert(resolveUiBucket("zh-CN") == "zh-Hans");
    assert(resolveUiBucket("zh-TW") == "zh-Hant");
    assert(resolveUiBucket("zh-HK") == "zh-Hant");
    assert(resolveUiBucket("sr-Latn") == "sr-Latn");
    assert(resolveUiBucket("sr-Cyrl") == "sr-Cyrl");
    assert(resolveUiBucket("sr-RS") == "sr-Cyrl");
    assert(resolveUiBucket("pa-Guru") == "pa-Guru");
    assert(resolveUiBucket("pa-Arab") == "pa-Arab");
    assert(resolveUiBucket("no") == "nb");

    assert(localizedRegion("Americas", "zh-CN") == "美洲");
    assert(localizedRegion("Americas", "zh-TW") == "美洲");
    assert(localizedRegion("Asia", "ja-JP") == "アジア");
    assert(localizedRegion("Europe", "ar-SA") == "أوروبا");
    assert(regionIcon("Americas", true) == "\U0001F30E");
    assert(regionIcon("Americas", false) == "");
    assert(normalizeRegionQuery("Américas") == "Americas");
    assert(normalizeRegionQuery("美洲") == "Americas");
    assert(normalizeRegionQuery("アジア") == "Asia");
}
