# Input Method

A Noctalia plugin for Umbriel and Niri that switches Fcitx5-Rime between native and ASCII input on focus changes. Requires `busctl`.

## Setup

Run `./deploy.sh gui` from the repository root, then enable the plugin and open its settings.

```sh
noctalia msg config-reload
noctalia msg plugins enable sheffey/input-method
noctalia msg settings-open-plugin sheffey/input-method
```

## Rules

Rules match in the order shown below. Unmatched apps default to `preserve`.

| Priority | Match | Mode |
| --- | --- | --- |
| 1. tmux command | `codex` | `native,ascii` |
| 2. Window title | `firefox\|Docs` | `ascii` |
| 3. App ID | `firefox` | `restore` |

Use `native` (current Rime schema), `ascii` (direct input), `preserve` (keep the current mode), or `restore` (recall the last mode).
An optional exit mode after a comma applies only when the next app has no matching rule and the default is `preserve`. Use `restore` on entry only.

Titles match substrings by default. Use `=exact`, `^prefix`, or `app_id|text` to narrow a match.

## Terminals

Codex and Pi default to native input on entry and ASCII on exit. In Ghostty or Alacritty, enable dynamic titles and set `terminal_title = ["app-name"]` under `[tui]` in `~/.codex/config.toml`.

For tmux, enable `focus-events` and use a terminal title of `tt` or `tmux`, optionally followed by arguments.
