import Darwin
import Foundation

/// Single source of truth for the marketing version — shown in the
/// "Benchmark version" row and as CFBundleShortVersionString.
/// Bump the last number with each revision.
let appVersion = "2.4.0"

/// Build number shown under the wordmark:
/// <version>.<YYMMDD>.<revision on that date>, e.g. 2.4.0.261222.1.
/// Bump the last number for further revisions on the same date; start a
/// new date segment on a new date.
let appBuildNumber = "2.4.0.261223.1"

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
        let mac = "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        let spec = chipSpecs[chip]
        // Published specifications win (they carry the speed macOS never
        // exposes on Apple silicon); only unrecognised SoCs fall through
        // to what macOS reports about the machine itself.
        let memory = spec?.memoryType != nil
            ? (type: spec?.memoryType, speed: spec?.memorySpeed)
            : probeMemoryFromSystemProfiler()
        return SystemInfo(chip: chip, coresTotal: total, coreClusters: clusters,
                          ramBytes: ram, macOS: mac,
                          maxSuperGHz: spec?.maxSuperGHz,
                          maxPerfGHz: spec?.maxPerfGHz, maxEffGHz: spec?.maxEffGHz,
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
        let labels = tierLabels(forChip: chip, count: counts.count)
        return counts.enumerated().map {
            CoreCluster(label: labels[$0.offset], count: $0.element, level: $0.offset)
        }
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
        case "Apple M5 Pro", "Apple M5 Max", "Apple M5 Ultra": known = ["S", "P"]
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
            if channel.contains("PCPU") { return "S" }
            if channel.contains("MCPU") { return "E" }
        case "Apple M5 Pro", "Apple M5 Max", "Apple M5 Ultra":
            if channel.contains("PCPU") { return "S" }
            if channel.contains("MCPU") { return "P" }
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
        "Apple M1 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR4X", memorySpeed: nil),
        "Apple M1 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR4X", memorySpeed: nil),
        "Apple M1 Ultra": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR4X", memorySpeed: nil),
        "Apple M2": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 3.49, maxEffGHz: 2.65, memoryType: "LPDDR5", memorySpeed: 6400),
        "Apple M2 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M2 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M2 Ultra": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M3": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.05, maxEffGHz: 2.90, memoryType: "LPDDR5", memorySpeed: 6400),
        "Apple M3 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M3 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M3 Ultra": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5", memorySpeed: nil),
        "Apple M4": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.51, maxEffGHz: 3.02, memoryType: "LPDDR5X", memorySpeed: 8533),
        "Apple M4 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M4 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M5": ChipSpec(maxSuperGHz: 4.61, maxPerfGHz: nil, maxEffGHz: 3.05, memoryType: "LPDDR5X", memorySpeed: 9600),
        "Apple M5 Pro": ChipSpec(maxSuperGHz: 4.61, maxPerfGHz: 4.38, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M5 Max": ChipSpec(maxSuperGHz: 4.61, maxPerfGHz: 4.38, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M5 Ultra": ChipSpec(maxSuperGHz: 4.61, maxPerfGHz: 4.38, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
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
