# Koklo

A native Mac browser, built from scratch, that remembers what you read and shows the way back to it.
The name comes from the Greek *kokhlos*, a spiral shell. The interface is in Portuguese.

![The window: a sidebar with tiles, pinned pages, a folder and today's tabs, two of them grouped as an island](docs/janela.png)

![The settings on the themes page: the ready themes and the wheel that makes one's own](docs/temas.png)

## What it does

- **Sidebar:** tabs standing up. At the top, the tiles you keep in every space; under them the pinned pages and
  folders of the space; then today's tabs. Drag to arrange, double-click to rename, `⌘S` to put it away. At the
  foot, one button for everything kept, the spaces and the settings.
- **Themes:** some thirty ready ones, light or dark, or your own from a color wheel (or drawn by chance), and one
  per space if you like. In any of them the lightness of each color is fixed, so the words stay readable.
- **Shapes:** the sidebar on either side and as wide as you want, row height, corners, the frame around the page,
  letters and their size, grain or glass.
- **Settings in one place:** `⌘,` or the gear, over the page with the sidebar still in sight.
- **What is going on:** above the bottom of the sidebar, what sounds in another tab (with pause and mute) and
  what is being downloaded. Mail and messages kept at the top or pinned show how much is waiting, read from the
  title the site itself writes, and stay open for that unless the switch in the settings is off.
- **Spaces:** one for each part of life, with its own tabs and pins. Swipe over the sidebar to change.
- **Split view:** two pages side by side.
- **Archive:** a tab of today left alone for 12 hours (or a day, a week, never) is put away, and comes back
  from "Arquivadas". What you pin stays.
- **Path:** how you got to the page in a tab (a search, a page from its results, a link from there), drawn as a
  tree with its side ways, day by day.
- **What changed:** come back to a page you read before and it says how many paragraphs are new, and takes you to
  each. It compares on the Mac, with what its own memory kept.
- **Peek:** `option` and a click on a link opens it over the page, and says if you have read it already. `Esc`
  lets it go, `⌘↩` keeps it as a tab. A page only peeked at stays out of the memory and the path.
- **Already read:** a link that leads to a page you read carries a small blue dot, which the site cannot see.
- **Where you stopped:** back on a long page left in the middle, one button takes you to that point.
- **Searched before:** type a search you made before and it shows what you opened from it that time.
- **Highlights and notes:** mark a passage and it is still marked when you come back; leave a note on a page
  and it greets you there. Both are listed in "Anotações", with everything copied as Markdown in one click. A
  passage can also be copied with its source, as a link that opens at it.
- **Eraser:** click any piece of a site and it is gone, on this visit and the next ones.
- **Time:** where the reading time went, today or over the week, site by site.
- **Into the shell:** `⇧⌘E` puts everything behind a clock and stops every sound and video. Again brings it back.
- **Weight:** how much memory each tab takes, with a button to put it to sleep. Set a limit (1, 2 or 4 GB) and
  the tabs left alone longest go to sleep to stay under it.
- **New tab:** the sites you open most, today's way, the searches to pick up from yesterday and the pages left for
  later, with how long they take to read. Its ground (a photo of yours too), a clock, a greeting and a note are
  yours to choose, as is what shows.
- **Islands:** neighbouring tabs that came out of the same search are joined, to keep for later or close at once.
- **Sleeping tabs:** a tab left alone for ten minutes, or sooner when the Mac runs short of memory, gives its
  memory back and loads again when chosen. One on screen, loading, making sound, using camera or microphone,
  with something typed, that answered a sent form, or tied to a window a script opened stays awake, as do pinned
  mail and messages, and there is a switch in the settings and "Manter Acordada" in the tab's menu.
- **Memory:** finds any sentence you have read, offline, opens the page at that paragraph and says why it came
  first.
- **One field:** address, web search, what you already read, open tabs and commands. `⌘T` brings it up over
  the page.
- **Search:** Google out of the box, or DuckDuckGo, Bing or Brave. There is also a hidden switch to
  [searchbr](https://github.com/RodrigoGomesDev/searchbr), our own search engine, which answers on the Mac.
- **Ask:** the model that ships with macOS answers only from what you read, with links to where it came from.
- **The basics:** private windows, downloads, favorites, find in page, zoom, print, offline screen,
  tabs restored on the next start.

The engine is the WebKit that comes with macOS. Everything else is written here, with no third-party
dependencies.

## What stays on the Mac

What you read is kept in a SQLite file in the app's own folder. No telemetry, no account. A page counts as
read after 15 seconds on screen or past half of its scroll. Private windows, form fields, passwords and the
pages and sites you exclude are never kept, and you can erase a page, a site or a day.

Web searches go to the engine you chose, as in any browser.

## Shortcuts

| Keys | |
| --- | --- |
| `⌘T` `⌘W` `⇧⌘T` | new tab, close tab, bring it back |
| `⌥⌘T` `⌃⌘W` | open beside this page, end the split |
| `⌃Tab` `⌘1` to `⌘9` | move between tabs, pinned ones first |
| `⌘S` | hide or show the sidebar |
| `option` click | peek at a link |
| `⇧⌘E` | into the shell and back |
| `⌥⌘4` | weight |
| `⇧⌘H` `⇧⌘B` `⇧⌘C` | highlight, note on the page, copy with the source |
| `⌥⌘5` | highlights and notes |
| `⇧⌘X` `⌥⌘6` | eraser, time |
| `⌘,` `⇧⌘,` | settings, themes |
| `⇧⌘P` `⇧⌘K` | pin the tab, clear today's tabs |
| `⌃1` to `⌃9`, `⌥⌘←` `⌥⌘→` | change space |
| `⌘L` | the address and command field |
| `⇧⌘D` | leave the page for later |
| `⌘1` `⌘2` in that field | with the hidden search on: searchbr or the web engine |
| `⌥⌘1` `⌥⌘2` `⌥⌘3` | Path, Memory, Ask |
| `⌥⌘F` | search what you have read |
| `⌘F` `⌘G` `⇧⌘G` | find in the page |
| `⌘[` `⌘]` `⌘R` | back, forward, reload |
| `⌘+` `⌘-` `⌘0` | zoom |
| `⇧⌘N` | private window |

## Build

macOS 26 or newer and the Command Line Tools. Xcode is not needed.

```sh
sh scripts/build.sh    # builds and installs ~/Applications/Koklo.app
swift test             # tests of the data rules
```

A debug build can check itself and take pictures of its own window, always on a throwaway data folder:

```sh
sh scripts/build.sh --debug
build/Koklo.app/Contents/MacOS/Koklo --selftest                                  # browses a local test site
build/Koklo.app/Contents/MacOS/Koklo --snapshot build/captures                   # one picture per screen
build/Koklo.app/Contents/MacOS/Koklo --web build/sites youtube.com "a question"  # real sites
```

To weigh the memory, open the debug build with `open -n build/Koklo.app --stdout <log> --args --weigh
<addresses>` and run `python3 -I scripts/memory.py <pid>` at each line of the log that starts with `MEDIR`.

## Layout

```
Sources/KokloCore   data and rules, no UI
Sources/Koklo       the Mac app, in SwiftUI and AppKit
design/             design guide, color and size tokens, and measures taken from the guide screens
scripts/            token generator and app build
```

## Known limits

- The app is signed on the machine that builds it. Because of that, the key WebKit uses to guard what sites
  store is kept in a file of the app's folder rather than in the keychain.
- searchbr's index is a hand-picked slice of the web, far smaller than a commercial engine's.
- To tell whether a tab can be heard, to weigh it and to end its process when it sleeps, Koklo calls parts of
  WebKit that are not public. If a macOS update drops them, fewer tabs sleep, they give back memory more slowly,
  the weights read zero and the player in the sidebar does not show.
- The player pauses and mutes what is in the page itself; sound from a frame inside it only says it is there.
  The counts of unread have been checked against test pages, not against the real services.
- Becoming the default browser, signing in to services and protected video have not been checked.
- The dark and tinted app icons need Xcode.

## License

MIT. Hanken Grotesk is under the SIL Open Font License, in `Resources/Fonts/OFL.txt`.
