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
let appBuildNumber = "2.4.0.261222.2"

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
        let chip = sysctlString("machdep.cpu.brand_string") ?? "Apple silicon"
        let total = sysctlInt("hw.physicalcpu") ?? 0
        let clusters = coreClusters(total: total)
        let ram = UInt64(sysctlInt("hw.memsize") ?? 0)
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
    /// of assuming exactly two clusters. Two levels are performance and
    /// efficiency ("P", "E"); three levels add a super tier above them
    /// ("S", "P", "E" — as on future S+P+E silicon). Any further levels
    /// surface as "L<n>" rather than being silently ignored. Falls back
    /// to an unlabelled total if no levels are reported (e.g. Intel).
    /// Note the kernel reports only two levels on the M5, so its top tier
    /// still shows as "P" even though Apple calls it Super in
    /// system_profiler — "S" appears only when the kernel itself
    /// distinguishes a third, faster tier.
    private static func coreClusters(total: Int) -> [CoreCluster] {
        var counts: [Int] = []
        for level in 0..<8 {
            guard let count = sysctlInt("hw.perflevel\(level).physicalcpu"), count > 0 else { break }
            counts.append(count)
        }
        if counts.isEmpty, total > 0 {
            return [CoreCluster(label: "", count: total, level: 0)]
        }
        let labels: [String] = counts.count >= 3
            ? ["S", "P", "E"] + (3..<counts.count).map { "L\($0)" }
            : counts.count == 2 ? ["P", "E"] : ["P"]
        return counts.enumerated().map {
            CoreCluster(label: labels[$0.offset], count: $0.element, level: $0.offset)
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
        "Apple M5": ChipSpec(maxSuperGHz: nil, maxPerfGHz: 4.61, maxEffGHz: 3.05, memoryType: "LPDDR5X", memorySpeed: 9600),
        "Apple M5 Pro": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
        "Apple M5 Max": ChipSpec(maxSuperGHz: nil, maxPerfGHz: nil, maxEffGHz: nil, memoryType: "LPDDR5X", memorySpeed: nil),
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
