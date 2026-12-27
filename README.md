# den-noctalia

Noctalia plugin source for `pandale/den`, a live view of den workspaces, tabs,
SSH sessions, and registered hosts.

## Layout

- `catalog.toml` indexes the plugin for Noctalia git sources.
- `den/` contains the manifest, Luau entries, plugin documentation, tests,
  translations, and thumbnail. The directory name matches the id suffix.
- `noctalia.d.luau` provides editor type definitions.

## Install

```sh
noctalia msg plugins source add den-git git https://github.com/pandalec/den-noctalia
noctalia msg plugins enable pandale/den
```

See `den/README.md` for usage, requirements, and migration from the old
`pandale/den-sessions` id.

## Development

Register this checkout as a path source and enable the plugin:

```sh
noctalia msg plugins source add den-dev path "$PWD"
noctalia msg plugins enable pandale/den
```

Luau edits hot-reload. Reload the Noctalia config after manifest edits:

```sh
noctalia msg config-reload
```

Run the regression harness and manifest lint from the repository root:

```sh
lua den/tests/run.lua den
noctalia plugins lint den
```
