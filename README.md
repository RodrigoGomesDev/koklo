# Koklo

A native Mac browser, built from scratch, that remembers what you read and shows the way back to it.
The name comes from the Greek *kokhlos*, a spiral shell.

![The window with the Path panel open](docs/janela.png)

**Status: stage 1 of 7.** The window, tabs, address bar, sidebar, Path panel and new tab page work with example
data. It does not browse yet.

## What it is going to do

- **Path:** how you got to the page in a tab (a search, a page, a page opened from it), day by day.
- **Memory:** find any sentence you have read, offline.
- **Search:** [searchbr](https://github.com/RodrigoGomesDev/searchbr) first, another engine when you want.
- **Ask:** the Mac's own model answers only from what you read, with links.

What you read stays on your Mac. No telemetry, no account. The engine is the WebKit that comes with macOS;
everything else is written here, with no third-party dependencies.

## Build

macOS 26 or newer and the Command Line Tools. Xcode is not needed.

```sh
sh scripts/build.sh    # builds and installs ~/Applications/Koklo.app
swift test             # tests of the data rules
```

A debug build can take pictures of its own window and click through it:

```sh
sh scripts/build.sh --debug
build/Koklo.app/Contents/MacOS/Koklo --snapshot build/captures
build/Koklo.app/Contents/MacOS/Koklo --selftest
```

## Layout

```
Sources/KokloCore   data and rules, no UI
Sources/Koklo       the Mac app, in SwiftUI and AppKit
design/             design guide, color and size tokens, and measures taken from the guide screens
scripts/            token generator and app build
```

## License

MIT. Hanken Grotesk is under the SIL Open Font License, in `Resources/Fonts/OFL.txt`.
