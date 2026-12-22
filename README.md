# PYPrime macOS
**v2.4.0.261222.1** (see [Versioning](#versioning) below).

A native macOS rebuild of [PYPrime](https://github.com/mbntr/PYPrime-2.x),
The benchmark core is the original Cython
sieve and scoring, ported to plain C, performance is nonetheless identical.
The GUI is a modern macOS native SwiftUI.

## New features
- Compatibility for Apple silicon and Intel has been added
- New memory bandwidth and latency tests have been added
- Results can now be saved

## Running the app
Unlike previous builds of PYPrime, this requires no additional dependencies (like Xcode Command line tools) or a specific version of python to be installed.

## Building from source

You only need the **Xcode Command Line Tools** (which provide the Swift
toolchain):

```sh
git clone https://github.com/mbntr/PYPrime-2.x.git
cd PYPrime-2.x
git checkout PYPrime-macOS
./build_app.sh
```

This produces:

- `build/PYPrime.app` — the universal app bundle (ad-hoc signed)
- `build/PYPrime-macOS-universal.zip` — a zip of the app

The version strings in the bundle are derived automatically from
`appVersion` / `appBuildNumber` in
`src/PYPrimeApp/Sources/PYPrimeApp/SystemInfo.swift`, so there is a
single source of truth.

> The app is ad-hoc signed but **not notarized**. On first launch,
> right-click the app and choose **Open** (or allow it in
> System Settings → Privacy & Security) if macOS blocks it.

## Project layout

| Path | Contents |
|---|---|
| `src/PYPrimeCore/` | C benchmark core: the sieve (`PYPrimeCalcGen.c`) and scoring, plus the sieve-size table. Generated from the original `PYPrime.pyx` with `tools/extract_calc.py` — the algorithm is unchanged. |
| `src/PYPrimeApp/` | SwiftUI front end: `ContentView` (UI), `BenchmarkEngine` (runs the core), `ClockMonitor` (live cluster clocks), `SystemInfo`, `HistoryStore`. |
| `tools/` | `extract_calc.py` (Cython → C), `make_icon.swift` (app icon generator), `cli_test.c` / `cli_progress.c` (headless core tests). |
| `build_app.sh` | Builds the universal app bundle and zip. |

The only Swift dependency is
[swift-soc-metrics](https://github.com/GoodOlClint/swift-soc-metrics),
used for live clock telemetry on supported chips.

## Versioning

Build numbers follow `<version>.<YYMMDD>.<revision on that date>`,
e.g. `2.4.0.261222.1`. The marketing version (`2.4.0`) is bumped
deliberately; the date segment changes with the calendar, and the last
number counts revisions within a day.

## License

MIT — see [LICENSE](LICENSE).
