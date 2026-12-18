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

Use the application map for app-specific behavior, such as `firefox → restore`.
For terminals, one list of literal prefixes matches both the window title and
the tmux foreground command. The defaults are `codex`, `pi`, and `π - `.
Moving between tasks that share the prefix list keeps manual input changes.
The entry mode applies when entering the group. With `restore`, each matched
key still recalls its own saved mode.

**Show advanced rule overrides** exposes the original title and command maps.
Saved mappings stay active even when these fields are hidden. An explicit
mapping overrides the shared policy for the same matcher. Clear the matching
list entries to turn off unwanted terminal defaults.

A focused tmux pane supplies the command to match. When no pane command is
available, the plugin uses the window title. If the selected match fails,
the app rule applies, followed by the default (`preserve`).

| Priority | Match | Mode |
| --- | --- | --- |
| 1. tmux command | `codex` | `native,ascii` |
| 1. Window title (no pane command) | `firefox\|Docs` | `ascii` |
| 2. App ID | `firefox` | `restore` |

Use `native` (current Rime schema), `ascii` (direct input), `preserve` (keep the current mode), or `restore` (recall the last mode).
An optional exit mode after a comma applies only when the next app has no matching rule and the default is `preserve`. Use `restore` on entry only.

Advanced title overrides match substrings by default. Use `=exact`, `^prefix`, or `app_id|text` to narrow a match.

## Terminals

Codex and Pi default to native input on entry and ASCII on exit. In Ghostty or Alacritty, enable dynamic titles and set `terminal_title = ["app-name"]` under `[tui]` in `~/.codex/config.toml`.

For tmux, enable `focus-events` and use a terminal title of `tt` or `tmux`, optionally followed by arguments.
