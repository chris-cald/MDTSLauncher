# Contributing

Thanks for helping improve MDTS Launcher.

## Development

Requirements:

- macOS 13 or newer
- Xcode Command Line Tools
- Node.js with `npx`

Run the unit tests:

```sh
make test
```

Build the app bundle:

```sh
make app
```

Create the downloadable app zip:

```sh
make package
```

## Testing Changes

Prefer tests around the core launcher decisions:

- serving-root selection
- browser URL construction
- `npx mdts` command planning
- port selection

Avoid tests that depend on launching Safari, Chrome, Finder, or Launch Services
unless the change specifically touches macOS integration behavior.

## Pull Requests

- Keep changes focused.
- Include or update tests for behavior changes.
- Update `README.md` when user-facing behavior changes.
- Keep third-party attribution current when changing how `mdts` is used.
