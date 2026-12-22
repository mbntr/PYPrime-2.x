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
let appBuildNumber = "2.4.0.261222.1"

/// One CPU core class as reported by the kernel (performance, efficiency, …).
struct CoreCluster {
    let label: String   // "P", "E", or "L<n>" for future kernel levels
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
    let maxPerfGHz: Double?
    let maxEffGHz: Double?
    /// Intel only: the single published maximum frequency (Hz) from
    /// hw.cpufrequency_max. The key does not exist on Apple Silicon, so
    /// this is nil there and the P/E table above takes over.
    let intelMaxHz: Int?
    // macOS does not expose RAM type/speed on Apple silicon (no SPD/SMBIOS
    // access), so these come from published chip specifications and are
    // labelled as such in the UI.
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
        return SystemInfo(chip: chip, coresTotal: total, coreClusters: clusters,
                          ramBytes: ram, macOS: mac,
                          maxPerfGHz: spec?.maxPerfGHz, maxEffGHz: spec?.maxEffGHz,
                          intelMaxHz: intelMaxHz,
                          memoryType: spec?.memoryType, memorySpeed: spec?.memorySpeed)
    }

    var memoryText: String {
        let base = "\(formatBytes(Int(ramBytes))) unified"
        guard let t = memoryType else { return base }
        if let s = memorySpeed { return "\(base) · \(t)-\(s)" }
        return "\(base) · \(t)"
    }

    /// Enumerates the kernel's performance levels (hw.perflevel<n>) instead
    /// of assuming exactly two clusters. Level 0 is the performance class,
    /// level 1 the efficiency class; should future silicon introduce further
    /// classes they surface automatically as "L2", "L3", … rather than being
    /// silently ignored. Falls back to an unlabelled total if no levels are
    /// reported.
    private static func coreClusters(total: Int) -> [CoreCluster] {
        var clusters: [CoreCluster] = []
        for level in 0..<8 {
            guard let count = sysctlInt("hw.perflevel\(level).physicalcpu"), count > 0 else { break }
            let label: String
            switch level {
            case 0: label = "P"
            case 1: label = "E"
            default: label = "L\(level)"
            }
            clusters.append(CoreCluster(label: label, count: count, level: level))
        }
        if clusters.isEmpty, total > 0 {
            clusters.append(CoreCluster(label: "", count: total, level: 0))
        }
        return clusters
    }

    /// Published chip specifications in one table so a chip can never be
    /// added to one lookup and forgotten in another. Only chips whose
    /// published values are well established are listed; anything else
    /// falls back to observed clocks / size-only memory in the UI rather
    /// than a guessed number.
    private struct ChipSpec {
        let maxPerfGHz: Double?
        let maxEffGHz: Double?
        let memoryType: String?
        let memorySpeed: Int?  // MT/s
    }

    private static let chipSpecs: [String: ChipSpec] = [
        "Apple M1": ChipSpec(maxPerfGHz: 3.23, maxEffGHz: 2.06, memoryType: "LPDDR4X", memorySpeed: 4266),
        "Apple M2": ChipSpec(maxPerfGHz: 3.49, maxEffGHz: 2.65, memoryType: "LPDDR5", memorySpeed: 6400),
        "Apple M3": ChipSpec(maxPerfGHz: 4.05, maxEffGHz: 2.90, memoryType: "LPDDR5", memorySpeed: 6400),
        "Apple M4": ChipSpec(maxPerfGHz: 4.51, maxEffGHz: 3.02, memoryType: "LPDDR5X", memorySpeed: 8533),
        "Apple M5": ChipSpec(maxPerfGHz: 4.61, maxEffGHz: 3.05, memoryType: "LPDDR5X", memorySpeed: 9600),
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
