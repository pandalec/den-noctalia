# den

A bar button counts live den sessions and opens a panel for focusing them,
restoring local workspaces, and opening new workspaces from a folder picker.

## Plugin

The manifest id is `pandale/den`. It provides the `stream` service, `den` bar
widget, `main` panel, and `start` launcher provider with prefix `/n`.

Open or close the panel through Noctalia IPC:

```sh
noctalia msg panel-toggle pandale/den:main
```

## Usage

- **Workspaces** - zmx-backed workspaces with their tab sessions nested
  below each workspace row. Clicking a local workspace runs `den restore`,
  which focuses the workspace screen and reattaches every detached tab;
  clicking a tab runs `den focus`.
- **SSH** - terminals opened with the `s` fish function: an ssh connection
  kept alive inside a local zmx session.
- **Other** - any other live session.
- **Remote hosts** - one group per host registered with `den host add`.
  Clicking a workspace runs `den restore <host>/<name>`, including tabs-only
  workspace rows. Clicking a tab runs `den focus <host>/<name>`.

### Live updates

The service keeps one `den events --json` stream open (noctalia runStream)
and re-reads `den list -j` on session and screen changes, event gaps, and
reconnects, so the panel updates without a polling loop. It tracks the last
sequence number and reconnects with `den events --json --since <seq>` instead
of replaying the retained event ring. Remote sessions arrive in the same
snapshot - den polls its registered hosts itself.

### Launcher

The mod+space search shows running local sessions and matching folders.
Enter focuses or restores a session, or runs `den open <dir>` for a folder.
Typing `n ` first restricts the launcher to this provider. Sessions come from
the service's published state; folders come from the same fzf search the
panel uses.

### New workspaces

The `+` button in the panel header opens a fuzzy folder picker over every
folder `den dirs` lists. The scan runs at service start and on every panel
open, not on a timer. Enter or click launches `den open <dir>` in a new
Ghostty window.

The folder list never passes through Luau. The service writes `den dirs` to
`dirs.txt` in the plugin data dir, and every keystroke runs `fzf --filter` on
that file. awk re-ranks fzf's top hits and `sort | head` cuts them to the rows
shown. One search runs at a time; typing meanwhile only queues the newest
text. Scans are serialized the same way.

## Requirements

- `den` 0.10.15 or newer with protocol v2 and a running `dend`.
- `fzf` for asynchronous folder search.
- Noctalia with plugin API 16 or newer.

## Den compatibility

The regression fixtures use den 0.10.15 list records, including synthetic
workspace rows, explicit tab workspace membership, `viewed_from` state, and
the `remote` discriminator.

Remote grouping uses `remote`, not `host`. Local SSH and mount-backed rows can
also carry `host`, but they remain in the local groups unless den marks them
as remote table rows.

Remote workspace activation uses `den restore <host>/<workspace>`, including
synthetic tabs-only workspaces. Remote tabs use
`den focus <host>/<workspace>:<tab>`. Den 0.10.15 includes the resolver,
remote-focus, restore-race, and app-id correlation fixes required by these
operations.

## Checks

Run the regression harness and Noctalia's offline manifest lint from the
plugin directory:

```sh
lua tests/run.lua .
noctalia plugins lint .
```

## Upgrading from 0.5.0

Version 0.6.0 requires den 0.10.15 or newer. It uses the `remote` list field
for host grouping and restores remote workspace heads instead of focusing
them. No Noctalia config migration is needed.

## Upgrading from den-sessions

Version 0.5.0 renames the plugin id from `pandale/den-sessions` to
`pandale/den`. Disable the old plugin, enable `pandale/den`, and change the
bar widget type from `pandale/den-sessions:den-sessions` to `pandale/den:den`.
The old widget id is not aliased. Session state is in memory and the folder
cache is rebuilt automatically.

## Bar placement

Add `den` to `bar.default.end` (or start) in the Noctalia config, with widget
type `pandale/den:den`.
