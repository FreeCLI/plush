/// CI guard: every dependency except this package must come from the DUB cache.
/// A path override or a path dependency fails the run.
module check_no_path_deps;

import std.algorithm : canFind, findSplit;
import std.file : getcwd;
import std.json : JSONValue, parseJSON;
import std.path : buildNormalizedPath, dirName;
import std.process : execute;
import std.stdio : stderr, writeln;
import std.string : toLower;

int main()
{
    // `dub describe` already prints the JSON build description.
    // `--data=` selects one build setting, not the document format.
    auto described = execute(["dub", "describe", "--compiler=ldc2"]);
    if (described.status != 0)
    {
        stderr.writeln(described.output);
        return described.status == 0 ? 1 : described.status;
    }
    import std.string : indexOf;

    auto text = described.output;
    auto brace = indexOf(text, '{');
    if (brace < 0)
    {
        stderr.writeln("dub describe did not print JSON");
        return 1;
    }
    auto json = parseJSON(text[brace .. $]);
    auto root = buildNormalizedPath(getcwd()).toLower;
    foreach (pkg; json["packages"].array)
    {
        auto path = pkg["path"].str;
        auto name = pkg["name"].str;
        auto norm = buildNormalizedPath(path).toLower;
        if (norm == root || norm.startsWithRoot(root))
            continue;
        if (isDubCache(norm))
            continue;
        stderr.writeln("local dependency is not allowed in CI: ", name, " -> ", path);
        return 1;
    }
    writeln("dependencies resolve from the DUB cache");
    return 0;
}

private bool startsWithRoot(string path, string root)
{
    import std.string : startsWith;

    if (path == root)
        return true;
    return path.startsWith(root ~ "/") || path.startsWith(root ~ "\\");
}

private bool isDubCache(string path)
{
    return path.canFind(".dub") || path.canFind("/packages/") || path.canFind("\\packages\\");
}

