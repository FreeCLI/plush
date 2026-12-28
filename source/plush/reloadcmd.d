module plush.reloadcmd;

import plush.components;
import std.algorithm : canFind, sort;
import std.array : join, split;
import std.conv : to;
import std.format : format;
import std.json : JSONValue;
import std.process : environment;
import std.string : indexOf, replace, startsWith, strip, toLower;

/// Keys that must never be unset even with `--clean`.
private immutable string[] protectedEnvKeys = [
    "systemroot", "windir", "comspec", "userprofile", "username",
    "homedrive", "homepath", "appdata", "localappdata", "temp", "tmp",
    "systemdrive", "computername", "processor_architecture", "pathext", "path",
    "programdata", "programfiles", "programfiles(x86)", "programw6432",
    "commonprogramfiles", "commonprogramfiles(x86)", "commonprogramw6432",
    "public", "allusersprofile", "os", "number_of_processors",
    "home", "shell", "user", "term", "plush_clicks"
];

struct ReloadChange
{
    string name;
    string oldValue;
    string newValue;
    string kind; /// "added" | "updated" | "removed"
}

struct ReloadResult
{
    ReloadChange[] changes;
    string[] pathAdded;
    string[] pathRemoved;
    bool pathChanged;
    bool truncatedRecovered;
    string[string] toSet;
    string[] toUnset;
    string summary;

    bool hasChanges() const @safe pure nothrow
    {
        return toSet.length > 0 || toUnset.length > 0;
    }
}

struct ReloadBuiltinOpts
{
    bool diffOnly;
    bool clean;
    bool pathOnly;
    bool asJson;
    bool quiet;
    string error;
}

bool isEnvReloadInvocation(const(string)[] words) @safe pure
{
    return words.length >= 2
        && words[0].toLower() == "env"
        && words[1].toLower() == "reload";
}

bool isProtectedKey(string name) @safe pure
{
    string low = name.strip().toLower();
    foreach (k; protectedEnvKeys)
        if (k == low)
            return true;
    return false;
}

private string normPathKey(string seg) @safe pure
{
    string s = seg.strip();
    if (s.length == 0)
        return "";
    version (Windows)
    {
        s = s.replace("/", `\`);
        while (s.length > 1 && s[$ - 1] == '\\')
        {
            if (s.length == 3 && s[1] == ':')
                break;
            s = s[0 .. $ - 1];
        }
        return s.toLower();
    }
    else
    {
        while (s.length > 1 && s[$ - 1] == '/')
            s = s[0 .. $ - 1];
        return s;
    }
}

string[] splitPathSegments(string raw, char sep = ';') @safe pure
{
    string[] outList;
    foreach (part; raw.split(sep))
    {
        auto t = part.strip();
        if (t.length > 0)
            outList ~= t;
    }
    return outList;
}

string mergePathLists(string machineList, string userList, char sep = ';') @safe pure
{
    string[] merged;
    bool[string] seen;
    void addAll(string raw)
    {
        foreach (seg; splitPathSegments(raw, sep))
        {
            string k = normPathKey(seg);
            if (!k.length || (k in seen))
                continue;
            seen[k] = true;
            merged ~= seg;
        }
    }
    addAll(machineList);
    addAll(userList);
    return merged.join(sep.to!string);
}

string expandPercentVars(string raw, const string[string] lookup, int maxDepth = 8) @safe pure
{
    string[string] lowMap;
    foreach (k, v; lookup)
        lowMap[k.toLower()] = v;

    string cur = raw;
    foreach (_; 0 .. maxDepth)
    {
        string next;
        size_t pos = 0;
        bool changed = false;
        while (pos < cur.length)
        {
            auto p1 = cur[pos .. $].indexOf('%');
            if (p1 < 0)
            {
                next ~= cur[pos .. $];
                break;
            }
            size_t start = pos + cast(size_t) p1;
            next ~= cur[pos .. start];
            auto p2 = cur[start + 1 .. $].indexOf('%');
            if (p2 < 0)
            {
                next ~= cur[start .. $];
                break;
            }
            size_t end = start + 1 + cast(size_t) p2;
            string token = cur[start + 1 .. end];
            if (token.length == 0)
            {
                next ~= "%%";
                pos = end + 1;
                continue;
            }
            string low = token.toLower();
            if (auto found = low in lowMap)
            {
                if ((*found).toLower().indexOf("%" ~ low ~ "%") < 0)
                {
                    next ~= *found;
                    changed = true;
                    pos = end + 1;
                    continue;
                }
            }
            next ~= cur[start .. end + 1];
            pos = end + 1;
        }
        cur = next;
        if (!changed)
            break;
    }
    return cur;
}

private string expandWithOs(string raw, const string[string] lookup) @trusted
{
    string expanded = expandPercentVars(raw, lookup);
    version (Windows)
    {
        if (expanded.indexOf('%') >= 0)
        {
            import core.sys.windows.windows : DWORD, ExpandEnvironmentStringsW;
            import std.utf : toUTF16z, toUTF8;

            const(wchar)* src = toUTF16z(expanded);
            DWORD needed = ExpandEnvironmentStringsW(src, null, 0);
            if (needed > 0 && needed <= 65536)
            {
                auto buf = new wchar[needed];
                DWORD got = ExpandEnvironmentStringsW(src, buf.ptr, needed);
                if (got > 0 && got <= needed)
                {
                    size_t len = got;
                    if (len > 0 && buf[len - 1] == 0)
                        len--;
                    return toUTF8(buf[0 .. len]);
                }
            }
        }
    }
    return expanded;
}

private bool findCI(const string[string] map, string name, out string foundKey, out string foundVal) @safe pure
{
    if (auto p = name in map)
    {
        foundKey = name;
        foundVal = *p;
        return true;
    }
    string low = name.toLower();
    foreach (k, v; map)
    {
        if (k.toLower() == low)
        {
            foundKey = k;
            foundVal = v;
            return true;
        }
    }
    foundKey = null;
    foundVal = null;
    return false;
}

private void setCI(ref string[string] map, string key, string value) @safe pure
{
    string ek, ev;
    if (findCI(map, key, ek, ev))
        map.remove(ek);
    map[key] = value;
}

ReloadBuiltinOpts parseReloadArgs(const(string)[] args) @safe pure
{
    ReloadBuiltinOpts opts;
    foreach (a; args)
    {
        if (a == "--diff" || a == "diff")
            opts.diffOnly = true;
        else if (a == "--clean")
            opts.clean = true;
        else if (a == "--path-only")
            opts.pathOnly = true;
        else if (a == "--json" || a == "-json")
            opts.asJson = true;
        else if (a == "-q" || a == "--quiet")
            opts.quiet = true;
        else
        {
            opts.error = "plush: reload: unknown option '" ~ a ~ "' (use --diff, --clean, --path-only, --json, --quiet)";
            return opts;
        }
    }
    return opts;
}

version (Windows)
{
    import core.sys.windows.windows : DWORD, ERROR_MORE_DATA, ERROR_NO_MORE_ITEMS, ERROR_SUCCESS,
        HKEY, HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE, KEY_READ,
        RegCloseKey, RegEnumValueW, RegOpenKeyExW, REG_EXPAND_SZ, REG_SZ;

    private string[string] readRegKey(HKEY root, string subKey) @trusted
    {
        import std.utf : toUTF16z, toUTF8;

        string[string] outMap;
        HKEY hKey;
        if (RegOpenKeyExW(root, toUTF16z(subKey), 0, KEY_READ, &hKey) != ERROR_SUCCESS)
            return outMap;
        scope (exit) RegCloseKey(hKey);

        wchar[] nameBuf = new wchar[16384];
        ubyte[] dataBuf = new ubyte[65536];
        for (DWORD index = 0; ; index++)
        {
            DWORD nameLen = cast(DWORD) nameBuf.length;
            DWORD dataLen = cast(DWORD) dataBuf.length;
            DWORD valType = 0;
            int rc = RegEnumValueW(hKey, index, nameBuf.ptr, &nameLen, null, &valType, dataBuf.ptr, &dataLen);
            if (rc == ERROR_MORE_DATA)
            {
                if (dataLen > dataBuf.length)
                    dataBuf.length = dataLen + 2;
                nameLen = cast(DWORD) nameBuf.length;
                dataLen = cast(DWORD) dataBuf.length;
                rc = RegEnumValueW(hKey, index, nameBuf.ptr, &nameLen, null, &valType, dataBuf.ptr, &dataLen);
            }
            if (rc == ERROR_NO_MORE_ITEMS)
                break;
            if (rc != ERROR_SUCCESS || (valType != REG_SZ && valType != REG_EXPAND_SZ))
                continue;

            string name = toUTF8(nameBuf[0 .. nameLen]);
            size_t wlen = dataLen / wchar.sizeof;
            const(wchar)[] wdata = (cast(const(wchar)*) dataBuf.ptr)[0 .. wlen];
            while (wdata.length > 0 && wdata[$ - 1] == 0)
                wdata = wdata[0 .. $ - 1];
            if (name.length > 0)
                outMap[name] = toUTF8(wdata);
        }
        return outMap;
    }
}

ReloadResult computeReloadDiff(
    const string[string] curEnv,
    const string[string] targetEnv,
    const ReloadBuiltinOpts opts,
    const string[] userPathEntries = null
) @safe pure
{
    ReloadResult res;
    version (Windows)
        char sep = ';';
    else
        char sep = ':';

    string curPathKey, curPathVal;
    string tgtPathKey, tgtPathVal;
    findCI(curEnv, "PATH", curPathKey, curPathVal);
    findCI(targetEnv, "PATH", tgtPathKey, tgtPathVal);

    auto oldSegs = splitPathSegments(curPathVal, sep);
    auto newSegs = splitPathSegments(tgtPathVal, sep);
    bool[string] oldSet;
    bool[string] newSet;
    foreach (s; oldSegs) oldSet[normPathKey(s)] = true;
    foreach (s; newSegs) newSet[normPathKey(s)] = true;

    foreach (s; newSegs)
    {
        auto k = normPathKey(s);
        if (k.length && !(k in oldSet))
            res.pathAdded ~= s;
    }
    foreach (s; oldSegs)
    {
        auto k = normPathKey(s);
        if (k.length && !(k in newSet))
            res.pathRemoved ~= s;
    }

    version (Windows)
        res.pathChanged = (curPathVal.toLower() != tgtPathVal.toLower()) || res.pathAdded.length > 0 || res.pathRemoved.length > 0;
    else
        res.pathChanged = (curPathVal != tgtPathVal);

    foreach (ue; userPathEntries)
    {
        auto k = normPathKey(ue);
        if (k.length && !(k in oldSet) && (k in newSet))
        {
            res.truncatedRecovered = true;
            break;
        }
    }

    if (opts.pathOnly)
    {
        if (res.pathChanged && tgtPathVal.length > 0)
        {
            string outKey = curPathKey.length ? curPathKey : (tgtPathKey.length ? tgtPathKey : "PATH");
            res.toSet[outKey] = tgtPathVal;
            res.changes ~= ReloadChange(outKey, curPathVal, tgtPathVal, curPathKey.length ? "updated" : "added");
        }
    }
    else
    {
        foreach (k, newVal; targetEnv)
        {
            bool isPath = (k.toLower() == "path");
            string ok, ov;
            if (!findCI(curEnv, k, ok, ov))
            {
                res.toSet[k] = newVal;
                res.changes ~= ReloadChange(k, "", newVal, "added");
            }
            else if (isPath ? res.pathChanged : (ov != newVal))
            {
                string canonical = ok.length ? ok : k;
                res.toSet[canonical] = newVal;
                res.changes ~= ReloadChange(canonical, ov, newVal, "updated");
            }
        }
        if (opts.clean)
        {
            foreach (k, ov; curEnv)
            {
                string tk, tv;
                if (!findCI(targetEnv, k, tk, tv) && !isProtectedKey(k))
                {
                    res.toUnset ~= k;
                    res.changes ~= ReloadChange(k, ov, "", "removed");
                }
            }
        }
    }

    res.changes.sort!((a, b) => a.name.toLower() < b.name.toLower());
    res.toUnset.sort!((a, b) => a.toLower() < b.toLower());

    size_t added = 0, updated = 0, removed = 0;
    foreach (c; res.changes)
    {
        if (c.name.toLower() == "path") continue;
        if (c.kind == "added") added++;
        else if (c.kind == "updated") updated++;
        else if (c.kind == "removed") removed++;
    }

    if (!res.hasChanges())
    {
        res.summary = "Environment is already up to date.";
    }
    else
    {
        string[] parts;
        if (res.pathAdded.length)
            parts ~= format("+%d PATH entr%s", res.pathAdded.length, res.pathAdded.length == 1 ? "y" : "ies");
        if (res.pathRemoved.length)
            parts ~= format("-%d PATH entr%s", res.pathRemoved.length, res.pathRemoved.length == 1 ? "y" : "ies");
        if (res.pathChanged && !res.pathAdded.length && !res.pathRemoved.length)
            parts ~= "PATH reordered";
        if (added) parts ~= format("+%d var%s", added, added == 1 ? "" : "s");
        if (updated) parts ~= format("%d var%s updated", updated, updated == 1 ? "" : "s");
        if (removed) parts ~= format("-%d var%s removed", removed, removed == 1 ? "" : "s");
        string verb = opts.diffOnly ? "Pending changes" : "Reloaded environment";
        string extra = res.truncatedRecovered ? "; recovered missing User PATH" : "";
        res.summary = format("%s (%s%s)", verb, parts.join(", "), extra);
    }
    return res;
}

/// Loads refreshed target env and optionally mutates `std.process.environment` in-place.
ReloadResult executeInProcessReload(const ReloadBuiltinOpts opts) @trusted
{
    string[string] cur;
    foreach (k, v; environment.toAA())
        cur[k] = v;

    string[string] target;
    string[] userPathEntries;

    version (Windows)
    {
        auto mach = readRegKey(HKEY_LOCAL_MACHINE, `SYSTEM\CurrentControlSet\Control\Session Manager\Environment`);
        auto usr = readRegKey(HKEY_CURRENT_USER, `Environment`);
        auto vol = readRegKey(HKEY_CURRENT_USER, `Volatile Environment`);

        string[string] seed;
        foreach (k, v; cur)
            if (isProtectedKey(k))
                setCI(seed, k, v);

        string machRawPath, machRawExt;
        string[string] machNonPath;
        foreach (k, v; mach)
        {
            string low = k.toLower();
            if (low == "path") machRawPath = v;
            else if (low == "pathext") machRawExt = v;
            else { setCI(seed, k, v); setCI(machNonPath, k, v); }
        }

        string[string] machExp;
        foreach (k, v; seed) setCI(machExp, k, v);
        foreach (k, v; machNonPath) setCI(machExp, k, expandWithOs(v, seed));

        string[string] combined = machExp.dup;
        foreach (k, v; vol)
        {
            string low = k.toLower();
            if (low == "path" || low == "pathext") continue;
            setCI(combined, k, v);
        }

        string usrRawPath, usrRawExt;
        string[string] usrNonPath;
        foreach (k, v; usr)
        {
            string low = k.toLower();
            if (low == "path") usrRawPath = v;
            else if (low == "pathext") usrRawExt = v;
            else { setCI(combined, k, v); setCI(usrNonPath, k, v); }
        }

        foreach (k, v; machExp) setCI(target, k, v);
        foreach (k, v; vol)
        {
            string low = k.toLower();
            if (low == "path" || low == "pathext") continue;
            setCI(target, k, expandWithOs(v, combined));
        }
        foreach (k, v; usrNonPath)
            setCI(target, k, expandWithOs(v, combined));

        string[string] pathLookup = combined.dup;
        foreach (k, v; target) setCI(pathLookup, k, v);

        string expMachPath = machRawPath.length ? expandWithOs(machRawPath, pathLookup) : "";
        string expUsrPath = usrRawPath.length ? expandWithOs(usrRawPath, pathLookup) : "";
        userPathEntries = splitPathSegments(expUsrPath, ';');

        string mergedPath = mergePathLists(expMachPath, expUsrPath, ';');
        if (mergedPath.length)
        {
            setCI(target, "PATH", mergedPath);
            string ek, ev;
            if (findCI(cur, "PATH", ek, ev) && ek != "PATH")
            {
                target.remove("PATH");
                target[ek] = mergedPath;
            }
        }

        string expMachExt = machRawExt.length ? expandWithOs(machRawExt, pathLookup) : "";
        string expUsrExt = usrRawExt.length ? expandWithOs(usrRawExt, pathLookup) : "";
        string mergedExt = mergePathLists(expMachExt, expUsrExt, ';');
        if (mergedExt.length)
            setCI(target, "PATHEXT", mergedExt);

        if (!opts.clean)
        {
            foreach (k, v; cur)
            {
                string ek, ev;
                if (!findCI(target, k, ek, ev))
                    target[k] = v;
            }
        }
        else
        {
            foreach (k, v; cur)
            {
                if (isProtectedKey(k))
                {
                    string ek, ev;
                    if (!findCI(target, k, ek, ev))
                        target[k] = v;
                }
            }
        }
    }
    else
    {
        import std.file : exists, readText;
        import std.string : splitLines;

        target = cur.dup;
        if (exists("/etc/environment"))
        {
            try
            {
                foreach (line; readText("/etc/environment").splitLines())
                {
                    auto s = line.strip();
                    if (!s.length || s[0] == '#') continue;
                    auto eq = s.indexOf('=');
                    if (eq > 0)
                    {
                        string k = s[0 .. eq].strip();
                        string v = s[eq + 1 .. $].strip();
                        if (v.length >= 2 && ((v[0] == '"' && v[$ - 1] == '"') || (v[0] == '\'' && v[$ - 1] == '\'')))
                            v = v[1 .. $ - 1];
                        target[k] = v;
                    }
                }
            }
            catch (Exception)
            {
            }
        }
    }

    auto res = computeReloadDiff(cur, target, opts, userPathEntries);
    if (!opts.diffOnly)
    {
        foreach (k, v; res.toSet)
            environment[k] = v;
        foreach (k; res.toUnset)
            environment.remove(k);
    }
    return res;
}

/// Masks values of likely secret environment variables in display tables (never affects env mutation).
private string redactDisplayValue(string name, string value) @safe pure
{
    if (value.length == 0)
        return value;
    string low = name.toLower();
    immutable string[] secretHints = [
        "secret", "token", "password", "passwd", "api_key", "apikey",
        "access_key", "private_key", "bw_session", "credential", "auth_key"
    ];
    foreach (h; secretHints)
        if (low.canFind(h))
            return "<redacted>";
    return value;
}

/// Builds a structured ComponentOutput (FreeCLI Component Output v1) for Plush.
ComponentOutput buildReloadComponent(const ReloadResult res, bool dryRun) @safe pure
{
    ComponentOutput outComp;
    outComp.command = dryRun ? "reload --diff" : "reload";

    ComponentBlock notice;
    notice.kind = ComponentKind.notice;
    notice.tone = res.hasChanges() ? (dryRun ? "info" : "ok") : "info";
    notice.body = res.summary;
    outComp.blocks ~= notice;

    if (res.pathAdded.length || res.pathRemoved.length || res.changes.length)
    {
        ComponentBlock tbl;
        tbl.kind = ComponentKind.table;
        tbl.columns = [
            TableColumn("change", "Change", "left", 1),
            TableColumn("name", "Name", "left", 1),
            TableColumn("detail", "Detail", "left", 2),
        ];
        foreach (p; res.pathAdded)
            tbl.rows ~= ["+ PATH", "PATH", p];
        foreach (p; res.pathRemoved)
            tbl.rows ~= ["- PATH", "PATH", p];
        foreach (c; res.changes)
        {
            if (c.name.toLower() == "path") continue;
            string tag = c.kind == "added" ? "+ var" : (c.kind == "removed" ? "- var" : "~ var");
            string detail = redactDisplayValue(c.name, c.kind == "removed" ? c.oldValue : c.newValue);
            tbl.rows ~= [tag, c.name, detail];
        }
        if (tbl.rows.length)
            outComp.blocks ~= tbl;
    }

    outComp.plainFallback = renderPlainFallback(outComp.blocks);
    return outComp;
}

string reloadResultToJson(const ReloadResult res, bool dryRun) @trusted
{
    JSONValue root = JSONValue.emptyObject;
    root["schemaVersion"] = "1.0.0";
    root["dryRun"] = dryRun;
    root["changed"] = res.hasChanges();
    root["pathChanged"] = res.pathChanged;
    root["truncatedRecovered"] = res.truncatedRecovered;
    root["summary"] = res.summary;

    JSONValue[] added;
    foreach (p; res.pathAdded) added ~= JSONValue(p);
    root["pathAdded"] = JSONValue(added);

    JSONValue[] removed;
    foreach (p; res.pathRemoved) removed ~= JSONValue(p);
    root["pathRemoved"] = JSONValue(removed);

    JSONValue[] changes;
    foreach (c; res.changes)
    {
        JSONValue o = JSONValue.emptyObject;
        o["name"] = c.name;
        o["kind"] = c.kind;
        o["oldValue"] = c.oldValue;
        o["newValue"] = c.newValue;
        changes ~= o;
    }
    root["changes"] = JSONValue(changes);
    return root.toPrettyString();
}

unittest
{
    assert(isEnvReloadInvocation(["env", "reload"]));
    assert(isEnvReloadInvocation(["env", "RELOAD", "--diff"]));
    assert(!isEnvReloadInvocation(["env", "--version"]));
    assert(!isEnvReloadInvocation(["env"]));

    string[string] lookup = ["SystemRoot": `C:\Windows`, "LOOP": `%LOOP%;x`];
    assert(expandPercentVars(`%systemroot%\System32`, lookup) == `C:\Windows\System32`);
    assert(expandPercentVars(`%LOOP%`, lookup) == `%LOOP%`);

    version (Windows)
    {
        assert(mergePathLists(`C:\A;C:\B\`, `c:\b;C:\C`) == `C:\A;C:\B\;C:\C`);
        string[string] cur = ["PATH": `C:\Windows\System32`, "KEEP": "1"];
        string[string] tgt = ["PATH": `C:\Windows\System32;C:\Tools`, "KEEP": "1", "NEWVAR": "yes"];
        auto opts = parseReloadArgs(["--diff"]);
        auto d = computeReloadDiff(cur, tgt, opts, [`C:\Tools`]);
        assert(d.hasChanges());
        assert(d.truncatedRecovered);
        assert(d.pathAdded == [`C:\Tools`]);
        assert(d.toSet["NEWVAR"] == "yes");
    }
    else
    {
        assert(mergePathLists(`/usr/bin:/usr/local/bin/`, `/usr/local/bin:/opt/bin`, ':')
            == `/usr/bin:/usr/local/bin/:/opt/bin`);
        string[string] cur = ["PATH": `/usr/bin`, "KEEP": "1"];
        string[string] tgt = ["PATH": `/usr/bin:/opt/tools`, "KEEP": "1", "NEWVAR": "yes"];
        auto opts = parseReloadArgs(["--diff"]);
        auto d = computeReloadDiff(cur, tgt, opts, [`/opt/tools`]);
        assert(d.hasChanges());
        assert(d.truncatedRecovered);
        assert(d.pathAdded == [`/opt/tools`]);
        assert(d.toSet["NEWVAR"] == "yes");
    }
}
