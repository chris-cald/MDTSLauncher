# MDTS Launcher

MDTS Launcher is a small macOS menu-bar app that opens Markdown files through
[`mdts`](https://github.com/unhappychoice/mdts), a local Markdown preview server.

It is meant for the Finder double-click and `file://` link workflow: open a
Markdown file, start or reuse the right `mdts` server for that project, and show
the selected file in your browser.

## Features

- Registers as a Markdown viewer on launch.
- Handles Finder double-clicks, "Open With", and macOS file-open requests.
- Serves one `mdts` instance per root:
  - Git repository root when the Markdown file is inside a Git repo;
  - current working directory when it contains the file;
  - otherwise the file's parent directory.
- Chooses an available localhost port, preferring `8521`.
- Starts `npx --yes mdts <root> --port <port> --no-open`.
- Opens the selected Markdown file at `http://localhost:<port>/<relative-file-path>`.
- Reuses an existing browser tab for the same served root in Safari, Chrome,
  Chrome Canary, Edge, Brave, Vivaldi, and Arc.

## Requirements

- macOS 13 or newer
- Node.js with `npx`
- Internet access the first time `npx` downloads `mdts`

## Download

Download the packaged app from the latest GitHub release, then unzip it and move
`MDTSLauncher.app` to `/Applications`.

If you are building locally:

```sh
make package
```

The package is written to:

```text
outputs/MDTSLauncher.zip
```

## Usage

1. Open `MDTSLauncher.app` once.
2. When macOS asks whether to make it the default app for Markdown files, accept.
3. Double-click a `.md` file in Finder or click a local Markdown file link.
4. The app starts or reuses an `mdts` instance and opens the file in your browser.

The app runs as a small `mdts` menu-bar item. Use that menu to quit the wrapper
and stop the `mdts` processes it started.

The first time the app controls your browser to reuse an existing tab, macOS may
ask for automation permission.

## Build

```sh
make app
```

The app bundle is written to:

```text
outputs/MDTSLauncher.app
```

## Test

```sh
make test
```

The unit tests cover the core launcher behavior: root selection, URL generation,
command planning, and port selection.

## Packaging

```sh
make package
```

This creates `outputs/MDTSLauncher.zip`, suitable for attaching to a GitHub
release.

## Relationship To mdts

This app wraps `mdts`; it does not replace it. `mdts` is downloaded and executed
through `npx` unless it is already present in npm's cache.

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for attribution and license
details.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MDTS Launcher is released under the MIT License. See [LICENSE](LICENSE).
