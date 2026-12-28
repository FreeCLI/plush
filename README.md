# Plush Shell (`plush`)

Plush Shell is the FreeCLI Frontier reference UI shell, written in D. The default syntax mode is `frontier` (**FreeCLI Frontier 0.1.0**). `basic`, `nu`, and `bash` are compatibility modes and are not implemented separately in this build.

Architecture: [Plush Shell](https://docs.freecli.org/shell-architecture/plush/)

Repository: [FreeCLI/plush](https://github.com/FreeCLI/plush)

![Plush Shell reference overview showing prompt divider, hover-only Explorer folder link, interactive language menus, colored ls output, and Plush Calm palette](docs/images/plush-overview-dark.png)

## Install

Build from source:

```bash
dub build --compiler=ldc2 --build=release
```

The program depends on [`langcodes`](https://code.dlang.org/packages/langcodes) `~>0.1.0` and [`prohelp`](https://code.dlang.org/packages/prohelp) `~>0.9.0` from the DUB registry. The shell itself is the [`plush`](https://code.dlang.org/packages/plush) package.

The command is `plush`. Releases up to v0.2.1 were published as `open-shell` (same shell, old name, old config folder). Version 0.3.0 renamed the package, the command, the release files, the config folder and the Terminal fragment. The current release is [v0.5.1](https://github.com/FreeCLI/plush/releases/tag/v0.5.1); it fixes the POSIX `reloadcmd` unit test on top of `v0.5.0` (`frontier` mode and tiered FreeCLI spec compatibility via `prohelp 0.9.0`). The shim package is `freecli.plush`, with commands `plush` and `osh`.

A bare `plush` starts the line editor. `plush -help` prints help and does not start it. `-h` and `--help` do the same. `-help/interact` opens the viewer.

## Input language & current directory

The line above every prompt (separated from prior output by a blank line and a faint horizontal hairline) shows:

- `⚙ Settings` anchored first (never pushed onto a second line by long folder paths), opening a menu with **Language** at #1 and **Clicks** (`On`/`Off`) at #2. Run `settings`, `lang`, or `clicks on|off|toggle` (env: `PLUSH_CLICKS=0|1`, saved as `clicks #true|#false` in `config.kdl`).
- A folder icon and the current working directory (un-underlined at rest; underlined and linked to `file:///` on hover when clicks are enabled, opening the folder in the OS file explorer on click).

`plush` includes a built-in `cd` command and automatically passes `--color=auto` plus calm default `LS_COLORS` / `COLORTERM` / `CLICOLOR` values to color-capable tools such as `ls` when running interactively. The Windows Terminal fragment ships the toned-down **Plush Calm** 16-color scheme (`#0B0E12` background).

## Dual-channel component output (`v: 1`)

`plush` ships a v0 implementation of the **FreeCLI Component Output Protocol**:

- Interactive child commands receive `FREECLI_UI_PROTOCOL=1`, `FREECLI_UI_STREAM=<jsonl-path>`, and `FREECLI_UI_COLS=<width>` (omitted when piped so non-TTY `stdout` stays pure text).
- Blocks support `section` (with relative vertical `scale` factor clamped to `[0.75, 2.0]`), priority-aware resizable `table`, `notice`, and `text`.
- Built-in `ls` (no flags, `-a`, `-l`, `-la`, `-al`, optional single path), `reload` (alias `env reload`), and `ui` (`demo`, `reflow`, `raw`, `json`, `history`) emit structured blocks that **reflow live in place** when you resize the terminal window, while falling back to honest ANSI-free TSV/text when piped. Other `ls` flags (`--help`, `-R`, `--color=...`) delegate transparently to external `ls`.

## Environment reload (`reload` / `env reload`)

`plush` includes a native, zero-`wmic` environment reloader aligned with [`FreeCLI/reload`](https://github.com/FreeCLI/reload):

- `reload` and `env reload` refresh Machine, User, and Volatile Windows Registry hives (or `/etc/environment` on POSIX) **directly in-process**, expanding `REG_EXPAND_SZ` variables, deduplicating `PATH` / `PATHEXT`, and recovering User `PATH` entries dropped by Windows Explorer's cliff.
- Active session-only variables (`VIRTUAL_ENV`, `SSH_AUTH_SOCK`, `BW_SESSION`, `WT_SESSION`, `PLUSH_CLICKS`, etc.) are preserved unless `--clean` is passed.
- Supports `--diff`, `--clean`, `--path-only`, `--json`, and `--quiet`. Diff tables render via Component Output v1 and mask secret-named values (`*_API_KEY`, `*_TOKEN`, `*_SECRET`, `BW_SESSION`) as `<redacted>`.
- Non-`reload` calls to `env` (such as `env --version`) pass straight through to the external `env` binary.

`lang` (alias `L`) lists regions, narrows to one region, or switches. `en-US`, `en_us`, and `enus` are the same code. `lang en` selects `en` when that language is installed. When only regional packs exist, it lists them and does not guess.

`lang -help` prints the command help, including the code mapping and the compatibility section. `lang -help/interact` opens the viewer.

The choice is saved under the user config directory (`%APPDATA%\plush\config.sdl` on Windows, `$XDG_CONFIG_HOME/plush/config.sdl` or `~/.config/plush/config.sdl` elsewhere). On first start, a config left by `open-shell` (`%APPDATA%\open-shell\config.sdl` or `~/.config/open-shell/config.sdl`) is copied to the new path once; the old file is left in place.

## Icon

`assets/plush.svg` is the mark (Plush Shell). The Windows executable embeds `assets/plush.ico`. The Windows Terminal fragment at `packaging/windows-terminal/plush.json` uses `plush.ico` beside the JSON. `assets/plush.ico` is the source of truth; `tools/sync-fragment-icon.ps1` copies it there. `tools/install-windows-terminal-fragment.ps1` installs both files into `%LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\FreeCLI\` (v0.3.1 fixes a bug that could exit before that copy). The script also removes an old `Fragments\OpenShellOrg\` copy left by releases through v0.2.1.

## License

MIT