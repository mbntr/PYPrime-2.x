# PYPrime — native macOS

A native macOS rebuild of [PYPrime](https://github.com/mbntr/PYPrime-2.x),
the prime-sieve CPU benchmark. The benchmark core is the original Cython
sieve and scoring, ported to plain C; the interface is a modern SwiftUI app.
No Python, no third-party runtime dependencies — everything ships inside
the app.

**Current build: 2.4.0.261222.3** (see [Versioning](#versioning) below).

## Features

- **Universal binary** — Apple Silicon and Intel, macOS 13 and later.
- **System card** — SoC, core count with an expandable per-cluster view
  (live P/E clocks, published maxima, core-type pills), clock rate,
  memory size and type/speed, macOS version, benchmark version.
- **Benchmark** — every sieve size from 1M up to 32B (2B by default),
  configurable run count, per-run results with validity checks, and
  copyable summary text. A sieve guard disables sizes whose allocation
  exceeds half of physical memory and warns above a quarter.
- **History** — past sessions are kept locally and can be expanded,
  compared, or deleted. All run data lives in one standard place,
  `~/Library/Application Support/PYPrime/history.json` (written by
  `HistoryStore`); nothing is stored in the repository or the app bundle.
- **No Python** — the sieve runs natively in C, matching the original
  benchmark's performance.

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

MIT — see [LICENSE](LICENSE). The sieve core derives from the original
PYPrime (© 2021 Jaakko P.).
