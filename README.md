# ClipKeeper

A keyboard-first clipboard manager for macOS, with extras for people who write papers.

[日本語の説明はこちら](README.ja.md)

ClipKeeper keeps a history of what you copy so you can search it and paste it again.
Your history is stored only on your Mac, in an encrypted database.
Full-size images are saved as separate files, which are not encrypted.
The interface is in English and Japanese and follows your Mac’s language.

## Features

**History and pasting**
- Records text, images, URLs, files, and colors
- Full-text search, including Japanese and text inside images
- Filter by type, length, or source app
- Hold ⌘⇧ and press V to move down the list; release to paste the selected item
- ⌘1–⌘9 paste items 1–9; select several items and paste them together
- Pins, snippets, and fill-in templates (`{{name}}`, `{{date:yyyy/MM/dd}}`, …). Give a snippet folder its own shortcut (such as ⌃E, or ⌥ pressed twice) to pop up its snippets as a numbered menu at the pointer, and import Clipy snippet XML
- Temporary history mode for screen sharing
- Copies from password managers are not recorded

**For research and writing**
- Paste formulas as LaTeX or as Unicode symbols (κ, σ², …), including formulas read from images
- Paste tidied BibTeX, fetch BibTeX from a DOI or arXiv ID, or paste `\cite{…}` from your .bib file
- Fix PDF line breaks and end-of-line hyphens, unify punctuation, format units
- Optional formula reading with Google Gemini, using your own API key (off by default)

**Other tools**
- Copy text from any area of the screen (on-device OCR)
- Color picker; color, text, and image editor (crop, resize, convert, annotate)
- Recent files from folders you choose

Every shortcut can be changed in Settings → Shortcuts, and you can export a one-page cheat sheet as a PDF.

## Requirements

- macOS 15.2 or later
- Apple silicon or Intel Mac (tested on Apple silicon; Intel is built but not tested on real hardware)

ClipKeeper needs three permissions: Accessibility (to paste), Input Monitoring (to detect when ⌘⇧ is released), and Screen Recording (for screen text and the color picker).
If one is missing, only the features that need it stop.

## Building

Requires Xcode 27 or later (tested with Xcode 27.2).

```sh
./scripts/build.sh        # build Release and install to /Applications
./scripts/test.sh         # run the tests
```

The project is signed ad hoc (“Sign to Run Locally”).
macOS ties permissions to the signature, so with ad-hoc signing you may need to allow the permissions again after each rebuild.
To avoid that, set your own team and signing certificate in the project.

The optional on-device formula model is not included. See `tools/formula-model/README.md`.

## Network use

Only these features connect to the internet, and each can be turned off:
- Fetching page titles and icons for copied URLs
- Fetching BibTeX for DOIs and arXiv IDs
- Reading formulas with Gemini (only if you enter your own API key)

## License

ClipKeeper is free software, released under the GNU General Public License v3.0. See [LICENSE](LICENSE).

It includes [GRDB](https://github.com/groue/GRDB.swift) (MIT License, see `Packages/GRDBCipher/LICENSE`) and uses [SQLCipher](https://github.com/sqlcipher/SQLCipher.swift) (BSD-style license).
