# Plus Shell (`plush`)

Plus Shell is the FreeCLI reference shell, written in D. The default syntax mode is `oso`. `nu` and `bash` are compatibility modes and are not implemented in this build.

Architecture: [Plus Shell](https://docs.freecli.org/shell-architecture/plush/)

Repository: [FreeCLI/plush](https://github.com/FreeCLI/plush)

## Install

Build from source:

```bash
dub build --compiler=ldc2 --build=release
```

The program depends on [`langcodes`](https://code.dlang.org/packages/langcodes) `~>0.1.0` and [`prohelp`](https://code.dlang.org/packages/prohelp) `~>0.3.1` from the DUB registry. The shell itself is the [`plush`](https://code.dlang.org/packages/plush) package (0.3.0 and 0.3.1). prohelp 0.3.2 is also on DUB.

The command is `plush`. Releases up to v0.2.1 were published as `open-shell` (same shell, old name, old config folder). Version 0.3.0 renamed the package, the command, the release files, the config folder and the Terminal fragment. The current release is [v0.3.1](https://github.com/FreeCLI/plush/releases/tag/v0.3.1); it fixes the Windows Terminal fragment install script. The shim package is `freecli.plush`, with commands `plush` and `osh`.

A bare `plush` starts the line editor. `plush -help` prints help and does not start it. `-h` and `--help` do the same. `-help/interact` opens the viewer.

## Input language

The line above the prompt shows a globe and the active input language code (for example `en` or `en-US`). When the console cannot draw the globe, the code is shown in brackets.

`lang` (alias `L`) lists regions, narrows to one region, or switches. `en-US`, `en_us`, and `enus` are the same code. `lang en` selects `en` when that language is installed. When only regional packs exist, it lists them and does not guess.

`lang -help` prints the command help, including the code mapping and the compatibility section. `lang -help/interact` opens the viewer.

The choice is saved under the user config directory (`%APPDATA%\plush\config.sdl` on Windows, `$XDG_CONFIG_HOME/plush/config.sdl` or `~/.config/plush/config.sdl` elsewhere). On first start, a config left by `open-shell` (`%APPDATA%\open-shell\config.sdl` or `~/.config/open-shell/config.sdl`) is copied to the new path once; the old file is left in place.

## Icon

`assets/plush.svg` is the mark (Plus Shell). The Windows executable embeds `assets/plush.ico`. The Windows Terminal fragment at `packaging/windows-terminal/plush.json` uses `plush.ico` beside the JSON. `assets/plush.ico` is the source of truth; `tools/sync-fragment-icon.ps1` copies it there. `tools/install-windows-terminal-fragment.ps1` installs both files into `%LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\FreeCLI\` (v0.3.1 fixes a bug that could exit before that copy). The script also removes an old `Fragments\OpenShellOrg\` copy left by releases through v0.2.1.

## License

MIT