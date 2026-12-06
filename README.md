# Plus Shell (`plush`)

Plus Shell is the FreeCLI reference shell, written in D. The default syntax mode is `oso`. `nu` and `bash` are compatibility modes and are not implemented in this build.

Architecture: [Plus Shell](https://docs.freecli.org/shell-architecture/plush/)

Repository: [FreeCLI/plush](https://github.com/FreeCLI/plush)

## Install

Build from source:

```bash
dub build --compiler=ldc2 --build=release
```

The program depends on [`langcodes`](https://code.dlang.org/packages/langcodes) `~>0.1.0` and [`prohelp`](https://code.dlang.org/packages/prohelp) `~>0.3.1` from the DUB registry.

Released builds and this tree still install the `open-shell` command until the rename release (v0.2.1 and earlier use that name).

A bare `open-shell` starts the line editor. `open-shell -help` prints help and does not start it. `-h` and `--help` do the same. `-help/interact` opens the viewer. The planned command name is `plush`.

## Input language

The line above the prompt shows a globe and the active input language code (for example `en` or `en-US`). When the console cannot draw the globe, the code is shown in brackets.

`lang` (alias `L`) lists regions, narrows to one region, or switches. `en-US`, `en_us`, and `enus` are the same code. `lang en` selects `en` when that language is installed. When only regional packs exist, it lists them and does not guess.

`lang -help` prints the command help, including the code mapping and the compatibility section. `lang -help/interact` opens the viewer.

The choice is saved under the user config directory (`%APPDATA%\open-shell\config.sdl` on Windows; Plus Shell will move to a `plush` config path in a later release).

## Icon

`assets/open-shell.svg` is the mark (Plus Shell; release files keep the `open-shell` name until the rename release). The Windows executable embeds `assets/open-shell.ico`. The Windows Terminal fragment at `packaging/windows-terminal/open-shell.json` uses `open-shell.ico` beside the JSON. `assets/open-shell.ico` is the source of truth; `tools/sync-fragment-icon.ps1` copies it there. `tools/install-windows-terminal-fragment.ps1` installs both files into `%LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\OpenShellOrg\` (fragment folder name unchanged until the rename release).

## License

MIT