# Auto Minimize

A Noctalia service plugin for Umbriel. It minimizes floating windows when focus
moves to a tiled window. Switching between floating windows keeps them visible. It does nothing on other compositors.

## Setup

From the dots repository, run `./deploy.sh gui` to link local plugins. The plugin
uses Noctalia's native Umbriel IPC for window events and actions, and uses
`/usr/bin/sleep` for the optional delay.

```sh
noctalia msg config-reload
noctalia msg plugins enable sheffey/auto-minimize
noctalia msg settings-open-plugin sheffey/auto-minimize
```

If the earlier WeCom-only service is installed, disable it with
`systemctl --user disable --now wecom-autominimize.service` to avoid duplicate actions.

## Behavior

Only previously active, minimizable floating windows are eligible. Tiled
windows, hidden tabs and scratchpad windows are ignored. A temporary absence of
an active window cancels the pending action. The plugin subscribes to window
events and cancels pending actions when focus or eligibility changes. There is no
periodic window query.

The default delay is 100 ms. Set it to 0 for immediate checks. Enter exact
app IDs in the exclusion list. Matching ignores case. Use
`umbriel windows --json` to find the app ID.

By default, switching between windows that share a nonempty app ID or a
positive PID keeps them visible. When focus moves to a tiled window in another app, its previously
active floating windows minimize together. Child windows with a parent ID
are excluded and focusing a descendant keeps its parent visible. The
compositor may expose some dialogs as independent windows. Pinned and
fullscreen windows are excluded by default.

Disable the plugin with `noctalia msg plugins disable sheffey/auto-minimize`.
