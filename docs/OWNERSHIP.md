# Dosya sahipliği ve git akışı (özet)

| Yol | Sahibi |
| --- | --- |
| `games/*/assets/`, `site/assets/css/`, `site/assets/img/` | Neon |
| `games/*/scripts/`, `games/*/ai/`, `games/*/scenes/`, `games/*/tests/`, `site/assets/js/`, `site/index.html`, `site/games/*/index.html` (oyun sayfası kabuğu), `.github/workflows/` | Sonnet |
| `site/games.json`, `games/*/game.json`, `docs/INTEGRATION.md`, `README.md`, `CONTRIBUTING.md`, `CREDITS.md`, `tools/`, `games/*/assets/audio/` (ses derleme, T-27) | Haiku |
| `project.godot`, `export_presets.cfg`, `docs/adr/`, `docs/ASSET_SPEC.md`, `docs/CODE_CONTRACT.md`, `docs/tasks/` | Opus |

- Branch: `<sahip>/T-<no>-<kisa-ad>` · Commit: `tip(kapsam): açıklama [T-no]` · PR → main, squash merge.
- Force push yok, main'e doğrudan commit yok, secret repoya yazılmaz, tek dosya > 10 MB reddedilir.
- Her çalışan kendi git worktree'sinde çalışır: `/Volumes/KIOXIA/Projects/gdg-games-wt/<sahip>`.
- Task kartları: `/Volumes/KIOXIA/Projects/gdg-games-tasks/T-<no>.md`. Bitince `T-<no>.done.md` yazılır.
