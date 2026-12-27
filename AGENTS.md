# Agent notes — Plush Shell (`plush`)

- Architecture: https://docs.freecli.org/shell-architecture/plush/
- Typography: curated default cell font **Consolas** — https://docs.freecli.org/shell-architecture/typography.html (override allowed; do not bundle font files)
- Placeholder theme: `config/theme.example.kdl` — `font.monospace = "Consolas"`
- Default mode `sos`; compatibility `nu`, `bash` — see `docs/MODES.adoc`
- Parity: `tests/parity/nu/` — Nushell Rust tree is baseline, not runtime
- Interactive line editor, `lang` / `L`, packs `en` and `es`. `nu` and `bash` modes are not implemented
- Locale table: DUB package `langcodes` (`~>0.1.0`). Do not commit a path dependency
- User config (not in this repo): `%APPDATA%\plush\config.kdl` or `$XDG_CONFIG_HOME/plush/config.kdl`; a config left under the old `open-shell` folder is copied once on first start (`migrateLegacyConfig` in `source/plush/configstore.d`)
- Icon: `assets/plush.svg`, `assets/plush.ico` (source of truth, embedded on Windows; `tools/sync-fragment-icon.ps1` copies it beside `packaging/windows-terminal/plush.json`)
- Repo: https://github.com/FreeCLI/plush