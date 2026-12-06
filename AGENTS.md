# Agent notes — Plus Shell (`plush`)

- Architecture: https://docs.freecli.org/shell-architecture/plush/
- Typography: curated default cell font **Consolas** — https://docs.freecli.org/shell-architecture/typography.html (override allowed; do not bundle font files)
- Placeholder theme: `config/theme.example.sdl` — `font.monospace = "Consolas"`
- Default mode `oso`; compatibility `nu`, `bash` — see `docs/MODES.adoc`
- Parity: `tests/parity/nu/` — Nushell Rust tree is baseline, not runtime
- Interactive line editor, `lang` / `L`, packs `en` and `es`. `nu` and `bash` modes are not implemented
- Locale table: DUB package `langcodes` (`~>0.1.0`). Do not commit a path dependency
- User config (not in this repo): `%APPDATA%\open-shell\config.sdl` or `$XDG_CONFIG_HOME/open-shell/config.sdl` (paths will move to `plush` in a later release)
- Icon: `assets/open-shell.svg`, `assets/open-shell.ico` (source of truth, embedded on Windows; `tools/sync-fragment-icon.ps1` copies it beside `packaging/windows-terminal/open-shell.json`)
- Repo: https://github.com/FreeCLI/plush