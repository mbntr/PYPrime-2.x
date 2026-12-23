import Darwin
import Foundation
import IOKit

/// Single source of truth for the marketing version — shown in the
/// "Benchmark version" row and as CFBundleShortVersionString.
/// Bump the last number with each revision.
let appVersion = "2.4.0"

/// Build number shown under the wordmark:
/// <version>.<YYMMDD>.<revision on that date>, e.g. 2.4.0.261222.1.
/// Bump the last number for further revisions on the same date; start a
/// new date segment on a new date.
let appBuildNumber = "2.4.0.261223.2"

/// One CPU core class as reported by the kernel (super, performance, efficiency, …).
struct CoreCluster {
    let label: String   // "S", "P", "E", or "L<n>" for further kernel levels
    let count: Int
    let level: Int      // index into hw.perflevel<n>
}

struct SystemInfo {
    let chip: String
    let coresTotal: Int
    let coreClusters: [CoreCluster]
    let ramBytes: UInt64
    let macOS: String
    var benchmarkVersion: String { appVersion }
    let maxSuperGHz: Double?
    let maxPerfGHz: Double?
    let maxEffGHz: Double?
    /// Intel only: the single published maximum frequency (Hz) from
    /// hw.cpufrequency_max. The key does not exist on Apple Silicon, so
    /// this is nil there and the P/E table above takes over.
    let intelMaxHz: Int?
    // Memory type/speed: published chip specifications (chipSpecs) when the
    // SoC is recognised, otherwise whatever macOS itself reports via
    // system_profiler SPMemoryDataType (type on Apple silicon, type + speed
    // on Intel DIMMs), otherwise size only.
    let memoryType: String?
    let memorySpeed: Int?

    static var current: SystemInfo {
        var chip = sysctlString("machdep.cpu.brand_string") ?? "Apple silicon"
        var total = sysctlInt("hw.physicalcpu") ?? 0
        var clusters = coreClusters(total: total, chip: chip)
        var ram = UInt64(sysctlInt("hw.memsize") ?? 0)
        // Dev/preview override: PYPRIME_SIMULATE_CHIP="Apple M5 Ultra"
        // (or --simulate-ultra) renders a simulated SoC — chip name,
        // core counts and RAM — so new layouts (the >24-core density
        // bar, S/P summaries) can be eyeballed on hardware that isn't
        // one. Specs, macOS version and memory type/speed still come
        // from the real chipSpecs table for the simulated name.
        if let sim = simulatedChip() {
            chip = sim.chip
            total = sim.coresTotal
            clusters = sim.clusters
            ram = sim.ramBytes
        }
        let intelMaxHz = sysctlInt("hw.cpufrequency_max")
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let mac = Self.macOSDescription(v)
        let spec = chipSpecs[chip]
        // Published specifications win (they carry the speed macOS never
        // exposes on Apple silicon); only unrecognised SoCs fall through
        // to what macOS reports about the machine itself.
        let memory = spec?.memoryType != nil
            ? (type: spec?.memoryType, speed: spec?.memorySpeed)
            : probeMemoryFromSystemProfiler()
        // Maximum clocks: the OS's own DVFS tables (IORegistry
        // voltage-states) are authoritative and work for every Apple
        // silicon chip, including ones the static table has never
        // heard of; the published table is only the fallback when the
        // registry scan finds nothing.
        let osMaxima = Self.osDVFSMaxima()
        return SystemInfo(chip: chip, coresTotal: total, coreClusters: clusters,
                          ramBytes: ram, macOS: mac,
                          maxSuperGHz: osMaxima["S"] ?? spec?.maxSuperGHz,
                          maxPerfGHz: osMaxima["P"] ?? spec?.maxPerfGHz,
                          maxEffGHz: osMaxima["E"] ?? spec?.maxEffGHz,
                          intelMaxHz: intelMaxHz,
                          memoryType: memory.type, memorySpeed: memory.speed)
    }

    var memoryText: String {
        let base = "\(formatBytes(Int(ramBytes))) unified"
        guard let t = memoryType else { return base }
        if let s = memorySpeed { return "\(base) · \(t)-\(s)" }
        return "\(base) · \(t)"
    }

    /// Enumerates the kernel's performance levels (hw.perflevel<n>) instead
    /// of assuming exactly two clusters, then labels them from the chip's
    /// documented tiers (see `tierLabels`) rather than from the level count
    /// alone — the kernel reports two levels on every M-series chip, but
    /// the base M5 is Super+Efficiency while M5 Pro/Max are Super+Performance
    /// (their all-new performance cores replaced the efficiency cores) and
    /// M1–M4 are Performance+Efficiency. Falls back to an unlabelled total
    /// if no levels are reported (e.g. Intel).
    private static func coreClusters(total: Int, chip: String) -> [CoreCluster] {
        var counts: [Int] = []
        for level in 0..<8 {
            guard let count = sysctlInt("hw.perflevel\(level).physicalcpu"), count > 0 else { break }
            counts.append(count)
        }
        if counts.isEmpty, total > 0 {
            return [CoreCluster(label: "", count: total, level: 0)]
        }
        // Prefer the OS's own tier names (hw.perflevel<n>.name: "Super",
        // "Performance", "Efficiency", …) — they need no per-chip
        // knowledge and handle three-tier parts like the M6. Fall back
        // to the documented table when a name is missing.
        var labels: [String?] = counts.indices.map { i in
            guard let name = sysctlString("hw.perflevel\(i).name") else { return nil }
            switch name.lowercased() {
            case "super": return "S"
            case "performance": return "P"
            case "efficiency": return "E"
            case "medium": return "M"
            default: return nil
            }
        }
        if labels.contains(nil) {
            let fallback = tierLabels(forChip: chip, count: counts.count)
            labels = labels.enumerated().map { $0.element ?? fallback[$0.offset] }
        }
        return counts.enumerated().map {
            CoreCluster(label: labels[$0.offset] ?? "", count: $0.element, level: $0.offset)
        }
    }

    /// Maximum clock per tier (GHz), read from the OS's own DVFS tables
    /// in the IORegistry (`voltage-statesN-sram`: 8-byte (freq, voltage)
    /// records, frequencies in Hz/kHz/MHz by magnitude). There is no
    /// sysctl for per-cluster maxima, but the tables are the ground
    /// truth behind powermetrics. Every key 1...9 is scanned (the
    /// `acc-clusters` byte-0 index is unreliable — see the vendored
    /// SoCMetrics patch), the tables are ranked by their top frequency,
    /// and the top `hw.nperflevels` are zipped with the perflevel names
    /// in order (perflevel0 is fastest). The GPU table sorts below
    /// every CPU table on known Apple silicon and is dropped by the
    /// count. Returns an empty map off Apple silicon.
    private static func osDVFSMaxima() -> [String: Double] {
        guard let levels = sysctlInt("hw.nperflevels"), levels > 0 else { return [:] }
        var names: [String] = []
        for level in 0..<levels {
            guard let name = sysctlString("hw.perflevel\(level).name") else { return [:] }
            switch name.lowercased() {
            case "super": names.append("S")
            case "performance": names.append("P")
            case "efficiency": names.append("E")
            case "medium": names.append("M")
            default: return [:]
            }
        }
        var maxima: [Double] = []  // GHz, one per voltage-states table
        for n in 1...9 {
            guard let data = searchRegistryData(key: "voltage-states\(n)-sram") else { continue }
            var tableMax = 0.0
            data.withUnsafeBytes { raw in
                for i in stride(from: 0, to: data.count - 7, by: 8) {
                    var m = Double(raw.loadUnaligned(fromByteOffset: i, as: UInt32.self))
                    if m >= 1e8 { m /= 1e6 } else if m >= 1e5 { m /= 1e3 }
                    tableMax = max(tableMax, m)
                }
            }
            if tableMax > 0 { maxima.append(tableMax / 1000) }
        }
        guard maxima.count >= levels else { return [:] }
        maxima.sort(by: >)
        var result: [String: Double] = [:]
        for (label, ghz) in zip(names, maxima.prefix(levels)) {
            result[label] = ghz
        }
        return result
    }

    /// First IORegistry node (IOService plane, recursive) carrying `key`.
    private static func searchRegistryData(key: String) -> Data? {
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        let value = IORegistryEntrySearchCFProperty(
            root, kIOServicePlane, key as CFString, kCFAllocatorDefault,
            IOOptionBits(kIORegistryIterateRecursively))
        return value as? Data
    }

    /// "macOS Tahoe 26.3.1" — codename first, then the version. Codename
    /// lookup is by major version (26 = Tahoe, 15 = Sequoia, …); the
    /// 10.x releases are keyed by minor version.
    private static func macOSDescription(_ v: OperatingSystemVersion) -> String {
        let codename: String?
        switch v.majorVersion {
        case 26: codename = "Tahoe"
        case 15: codename = "Sequoia"
        case 14: codename = "Sonoma"
        case 13: codename = "Ventura"
        case 12: codename = "Monterey"
        case 11: codename = "Big Sur"
        case 10: codename = [15: "Catalina", 14: "Mojave", 13: "High Sierra",
                             12: "Sierra", 11: "El Capitan", 10: "Yosemite",
                             9: "Mavericks", 8: "Mountain Lion", 7: "Lion",
                             6: "Snow Leopard", 5: "Leopard", 4: "Tiger"][v.minorVersion]
        default: codename = nil
        }
        let version = "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        return codename.map { "macOS \($0) \(version)" } ?? "macOS \(version)"
    }

    /// Simulated SoC for layout preview, requested via the
    /// PYPRIME_SIMULATE_CHIP environment variable or a --simulate-*
    /// launch argument. Only chips with plausible published-style
    /// numbers are defined; anything else is ignored (real hardware).
    /// M5 Ultra doubles the M5 Max (18S + 12P) to 36S + 24P with
    /// 256 GB unified memory — enough cores to exercise the density
    /// bar instead of the one-pill-per-core map.
    private static func simulatedChip() -> (chip: String, coresTotal: Int,
                                            clusters: [CoreCluster], ramBytes: UInt64)? {
        let env = ProcessInfo.processInfo.environment
        let args = ProcessInfo.processInfo.arguments
        let requested: String?
        if let v = env["PYPRIME_SIMULATE_CHIP"], !v.isEmpty {
            requested = v
        } else if args.contains("--simulate-ultra") {
            requested = "Apple M5 Ultra"
        } else if let a = args.first(where: { $0.hasPrefix("--simulate-chip=") }) {
            requested = String(a.dropFirst("--simulate-chip=".count))
        } else {
            return nil
        }
        switch requested {
        case "Apple M5 Ultra", "ultra", "m5-ultra":
            return (chip: "Apple M5 Ultra", coresTotal: 60,
                    clusters: [CoreCluster(label: "S", count: 36, level: 0),
                               CoreCluster(label: "P", count: 24, level: 1)],
                    ramBytes: 256 * 1024 * 1024 * 1024)
        default:
            return nil
        }
    }

    /// Single-letter tier labels ("S", "P", "E") for `count` kernel levels
    /// on `chip`, fastest first. Known chips use their documented tiers;
    /// unknown chips fall back to the count heuristic (two levels are
    /// assumed P+E, three S+P+E). Further levels surface as "L<n>"
    /// rather than being silently ignored.
    static func tierLabels(forChip chip: String, count: Int) -> [String] {
        let known: [String]
        switch chip {
        case "Apple M5": known = ["S", "E"]
        case "Apple M6": known = ["S", "P", "E"]
        case "Apple M5 Pro", "Apple M5 Max", "Apple M5 Ultra": known = ["S", "P"]
        case "Apple A18 Pro": known = ["P", "E"]
        case "Apple M1", "Apple M1 Pro", "Apple M1 Max", "Apple M1 Ultra",
             "Apple M2", "Apple M2 Pro", "Apple M2 Max", "Apple M2 Ultra",
             "Apple M3", "Apple M3 Pro", "Apple M3 Max", "Apple M3 Ultra",
             "Apple M4", "Apple M4 Pro", "Apple M4 Max", "Apple M4 Ultra": known = ["P", "E"]
        default: known = count >= 3 ? ["S", "P", "E"] : ["P", "E"]
        }
        return (0..<count).map { i in
            i < known.count ? known[i] : "L\(i)"
        }
    }

    /// Tier label for a live IOReport cluster channel ("PCPU", "MCPU0",
    /// "ECPU", …) on `chip`. The channel letter is not a tier: on M5 the
    /// super cores report as PCPU and the second tier as MCPU (Efficiency
    /// on the base M5, the new Performance cores on Pro/Max/Ultra —
    /// verified on an M5: PCPU reaches ~4.0 GHz, above the 3.05 GHz
    /// efficiency maximum), while M1–M4 use PCPU/ECPU for Performance /
    /// Efficiency. Unknown chips fall back to the naive channel mapping.
    static func tierLabel(chip: String, channel: String) -> String? {
        switch chip {
        case "Apple M5":
            // Super reports as PCPU; the second tier as ECPU on the base
            // M5 (verified on hardware) and MCPU on some variants.
            if channel.contains("PCPU") { return "S" }
            if channel.contains("ECPU") || channel.contains("MCPU") { return "E" }
        case "Apple M5 Pro", "Apple M5 Max", "Apple M5 Ultra":
            if channel.contains("PCPU") { return "S" }
            if channel.contains("MCPU") || channel.contains("ECPU") { return "P" }
        case "Apple M6":
            // Three tiers; channel names are unverified on hardware, so
            // this follows the M5 lettering with an added ECPU tier.
            if channel.contains("SCPU") { return "S" }
            if channel.contains("PCPU") { return "P" }
            if channel.contains("ECPU") { return "E" }
            if channel.contains("MCPU") { return "P" }
        case "Apple A18 Pro":
            if channel.contains("PCPU") { return "P" }
            if channel.contains("ECPU") { return "E" }
        case "Apple M1", "Apple M1 Pro", "Apple M1 Max", "Apple M1 Ultra",
             "Apple M2", "Apple M2 Pro", "Apple M2 Max", "Apple M2 Ultra",
             "Apple M3", "Apple M3 Pro", "Apple M3 Max", "Apple M3 Ultra",
             "Apple M4", "Apple M4 Pro", "Apple M4 Max", "Apple M4 Ultra":
            if channel.contains("PCPU") { return "P" }
            if channel.contains("ECPU") { return "E" }
        default:
            if channel.contains("SCPU") { return "S" }
            if channel.contains("PCPU") { return "P" }
            if channel.contains("ECPU") { return "E" }
            if channel.contains("MCPU") { return "M" }
        }
        return nil
    }

    /// Tier label for a live clock channel on this machine.
    func tierLabel(forChannel channel: String) -> String? {
        Self.tierLabel(chip: chip, channel: channel)
    }

    /// Full tier name ("Super", "Performance", "Efficiency", …) for a
    /// live clock channel on this machine, falling back to the raw
    /// channel name when it matches no known tier.
    func tierKind(forChannel channel: String) -> String {
        switch tierLabel(forChannel: channel) {
        case "S": return "Super"
        case "P": return "Performance"
        case "E": return "Efficiency"
        case "M": return "Medium"
        default: return channel
        }
    }

    /// Intel only: single published maximum frequency (GHz) from
    /// hw.cpufrequency_max — the OS-reported ceiling, shown in place of
    /// live per-cluster telemetry, which Intel does not expose.
    var intelMaxGHz: Double? {
        guard let hz = intelMaxHz, hz > 0 else { return nil }
        return Double(hz) / 1e9
    }

    /// Published maximum clock (GHz) for a live clock channel on this
    /// machine, via its tier.
    func maxGHz(forChannel channel: String) -> Double? {
        switch tierLabel(forChannel: channel) {
        case "S": return maxSuperGHz
        case "P": return maxPerfGHz
        case "E": return maxEffGHz
        default: return nil
        }
    }

    /// Fallback for SoCs missing from chipSpecs: ask macOS what it knows
    /// about the installed memory (`system_profiler SPMemoryDataType`).
    /// On Apple silicon this reports only a type (e.g. "LPDDR5", no speed);
    /// on Intel it reports each DIMM's type and speed ("DDR4", "2667 MHz").
    /// Runs only on a database miss, so known chips never pay for it.
    private static func probeMemoryFromSystemProfiler() -> (type: String?, speed: Int?) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPMemoryDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        guard (try? process.run()) != nil else { return (nil, nil) }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return (nil, nil) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = root["SPMemoryDataType"] as? [[String: Any]]
        else { return (nil, nil) }
        for entry in entries {
            guard let type = entry["dimm_type"] as? String, !type.isEmpty else { continue }
            var speed: Int? = nil
            if let raw = entry["dimm_speed"] as? String {
                speed = Int(raw.split(whereSeparator: { $0.isLetter || $0 == " " }).first ?? "")
            }
            return (type, speed)
        }
        return (nil, nil)
    }

    /// Published chip specifications in one table so a chip can never be
    /// added to one lookup and forgotten in another. A field is filled in
    /// only when the published value is well established; anything else
    /// stays nil and the UI falls back (observed clocks, system_profiler
    /// memory) rather than a guessed number. Pro/Max/Ultra variants carry
    /// the memory family only — their per-variant speeds and maxima vary
    /// by configuration and are not stated here.
    private struct ChipSpec {
        let maxSuperGHz: Double?
        let maxPerfGHz: Double?
        let maxEffGHz: Double?
        let memoryType: String?
        let memorySpeed: Int?  // MT/s
    }

    private static let chipSpecs: [String: ChipSpec] = [
        "Apple M1": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.23, maxEffGHz: 2.06, memoryType: "LPDDR4X", memorySpeed: 4266),
        "Apple M1 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.23, maxEffGHz: 2.06, memoryType: "LPDDR4X", memorySpeed: nil),
        "Apple M1 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.23, maxEffGHz: 2.06, memoryType: "LPDDR4X", memorySpeed: nil),
        "Apple M1 Ultra": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.23, maxEffGHz: 2.06, memoryType: "LPDDR4X", memorySpeed: nil),
        "Apple M2": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.49, maxEffGHz: 2.65, memoryType: "LPDDR5", memorySpeed: 6400),
        "Apple M2 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.70, maxEffGHz: 2.65, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M2 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.70, maxEffGHz: 2.65, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M2 Ultra": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.70, maxEffGHz: 2.65, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M3": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.05, maxEffGHz: 2.90, memoryType: "LPDDR5", memorySpeed: 6400),
        "Apple M3 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.12, maxEffGHz: 2.90, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M3 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.12, maxEffGHz: 2.90, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M3 Ultra": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.12, maxEffGHz: 2.90, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M4": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.51, maxEffGHz: 3.02, memoryType: "LPDDR5X", memorySpeed: 8533),
        "Apple M4 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.51, maxEffGHz: 3.02, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M4 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.51, maxEffGHz: 3.02, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M4 Ultra": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.51, maxEffGHz: 3.02, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple A18 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.04, maxEffGHz: 2.42, memoryType: "LPDDR5", memorySpeed: 8533),
        "Apple M5": ChipSpec(maxSuperGHz: 4.61, maxPerfGHz: nil, maxEffGHz: 3.05, memoryType: "LPDDR5X", memorySpeed: 9600),
        "Apple M5 Pro": ChipSpec(maxSuperGHz: 4.61, maxPerfGHz: 4.38, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M5 Max": ChipSpec(maxSuperGHz: 4.61, maxPerfGHz: 4.38, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M5 Ultra": ChipSpec(maxSuperGHz: 4.61, maxPerfGHz: 4.38, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
        // M6 (2S + 4P + 6E, launched Sep 2026) has no published clock
        // maxima yet; OS DVFS derivation covers it, and tierLabels
        // gives it its three tiers. Memory family/speed unconfirmed,
        // so left nil rather than guessed.
        "Apple M6": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: nil, memorySpeed: nil),
    ]
}

private func sysctlString(_ name: String) -> String? {
    var size: Int = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var buf = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
    return String(cString: buf)
}

private func sysctlInt(_ name: String) -> Int? {
    var value: Int = 0
    var size = MemoryLayout<Int>.size
    guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
    return value
}
