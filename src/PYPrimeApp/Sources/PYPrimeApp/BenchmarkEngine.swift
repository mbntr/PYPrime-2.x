import AppKit
import Foundation
import PYPrimeCore

struct BenchSize: Identifiable, Hashable {
    let id: String
    let limit: UInt64
    let expected: UInt64
    let bytes: Int
}

struct StepSample {
    let step: Int
    let elapsed: Double // cumulative seconds at the end of this step
}

struct RunResult: Identifiable {
    let id = UUID()
    let run: Int
    let valid: Bool
    let prime: UInt64
    let seconds: Double
    let steps: [StepSample]
}

struct Summary {
    /// Runs actually attempted when this summary was produced. Stored here
    /// rather than read from the live config, which the user can change
    /// after a run finishes.
    let runCount: Int
    let validCount: Int
    let best: Double
    let mean: Double
    let stdDev: Double
}

func loadSizes() -> [BenchSize] {
    var out: [BenchSize] = []
    guard let table = pp_sizes_ptr() else { return [] }
    for i in 0..<Int(pp_size_count) {
        let s = table[i]
        out.append(BenchSize(id: String(cString: s.label),
                             limit: s.limit, expected: s.expected,
                             bytes: Int(pp_sieve_bytes(s.limit))))
    }
    return out
}

final class ProgressSink {
    let handler: (Int32, Double) -> Void
    /// Per-step cumulative timings, recorded on the benchmark thread and
    /// read back after each pp_benchmark() call returns.
    var samples: [StepSample] = []
    init(_ handler: @escaping (Int32, Double) -> Void) { self.handler = handler }
    func record(_ step: Int32, _ elapsed: Double) {
        samples.append(StepSample(step: Int(step), elapsed: elapsed))
        handler(step, elapsed)
    }
}

@MainActor
final class BenchmarkEngine: ObservableObject {
    @Published var sizes: [BenchSize] = []
    @Published var selectedSizeID = "2B"
    @Published var runCount = 7
    @Published var isRunning = false
    @Published var progress: Double = 0
    @Published var progressText = "Idle"
    @Published var results: [RunResult] = []
    @Published var summary: Summary?
    @Published var statusMessage = ""
    var info: SystemInfo = .current

    private var cancelPtr: UnsafeMutablePointer<Int32>?
    private var sinkHandle: Unmanaged<ProgressSink>?

    init() { sizes = loadSizes() }

    var selectedSize: BenchSize? { sizes.first { $0.id == selectedSizeID } }

    var guardBlocked: Bool {
        guard let s = selectedSize else { return true }
        return UInt64(s.bytes) > info.ramBytes / 2
    }

    var guardWarning: Bool {
        guard let s = selectedSize else { return false }
        return !guardBlocked && UInt64(s.bytes) > info.ramBytes / 4
    }

    func cancel() { cancelPtr?.pointee = 1 }

    func reset() {
        guard !isRunning else { return }
        results = []
        summary = nil
        statusMessage = ""
        progress = 0
        progressText = "Idle"
    }

    func start() {
        guard !isRunning, let size = selectedSize, !guardBlocked else { return }
        results = []; summary = nil; isRunning = true
        progress = 0; progressText = "Starting…"; statusMessage = "Running"
        let ptr = UnsafeMutablePointer<Int32>.allocate(capacity: 1)
        ptr.pointee = 0
        cancelPtr = ptr
        let sink = ProgressSink { [weak self] step, elapsed in
            DispatchQueue.main.async {
                guard let self, self.isRunning else { return }
                self.progress = min(0.97, Double(step) / 10.0)
                self.progressText = "Step \(step) of 9 — \(String(format: "%.2f", elapsed)) s"
            }
        }
        sinkHandle = Unmanaged.passRetained(sink)
        let ctx = sinkHandle!.toOpaque()
        let limit = size.limit, expected = size.expected, runs = runCount
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var collected: [RunResult] = []
            for run in 1...runs {
                var out = pp_result_t()
                sink.samples = []
                let rc = pp_benchmark(limit, expected, ptr,
                                      { step, elapsed, cctx in
                                          guard let cctx else { return }
                                          Unmanaged<ProgressSink>.fromOpaque(cctx)
                                              .takeUnretainedValue().record(step, elapsed)
                                      }, ctx, &out)
                if rc != 0 { DispatchQueue.main.async { self?.statusMessage = rc == -1 ? "Cancelled" : "Allocation failed" }; break }
                let r = RunResult(run: run, valid: out.valid != 0, prime: out.result,
                                  seconds: out.seconds, steps: sink.samples)
                collected.append(r)
                DispatchQueue.main.async { self?.results = collected }
                if !r.valid { DispatchQueue.main.async { self?.statusMessage = "Stopped — INVALID result" }; break }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRunning = false; self.progress = 0
                self.progressText = collected.isEmpty ? "Idle" : "Complete"
                if self.statusMessage == "Running" { self.statusMessage = "Complete" }
                self.summary = Self.makeSummary(collected)
                self.cancelPtr = nil; self.sinkHandle = nil
            }
            ptr.deallocate()
        }
    }

    static func makeSummary(_ runs: [RunResult]) -> Summary? {
        let valid = runs.filter { $0.valid }
        guard !valid.isEmpty else { return nil }
        let times = valid.map { $0.seconds }
        var kept = times
        if valid.count >= 3 {
            let mean = times.reduce(0, +) / Double(times.count)
            let sd = sqrt(times.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(times.count))
            let filtered = times.filter { abs($0 - mean) <= sd }
            if filtered.count >= 3 { kept = filtered }
            else if valid.count >= 4 { kept = times.sorted().dropFirst().dropLast() }
        }
        let mean = kept.reduce(0, +) / Double(kept.count)
        let sd = sqrt(kept.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(kept.count))
        return Summary(runCount: runs.count, validCount: valid.count,
                       best: times.min() ?? mean, mean: mean, stdDev: sd)
    }

    func resultText() -> String {
        guard let size = selectedSize, let sum = summary else { return "" }
        var lines = ["PYPrime \(info.benchmarkVersion)",
                     "SoC: \(info.chip) (\(info.coresTotal) cores)",
                     "macOS: \(info.macOS)",
                     "Size: \(size.id) — up to \(formatNumber(size.limit)) (sieve \(formatBytes(size.bytes)))",
                     "Valid runs: \(sum.validCount) / \(sum.runCount)",
                     "Best: \(String(format: "%.3f", sum.best)) s",
                     "Mean: \(String(format: "%.3f", sum.mean)) s ± \(String(format: "%.3f", sum.stdDev)) s"]
        lines += results.map { "  run \($0.run): \($0.valid ? "VALID" : "INVALID") \(formatNumber($0.prime)) — \(String(format: "%.3f", $0.seconds)) s" }
        return lines.joined(separator: "\n")
    }

    func copyResult() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(resultText(), forType: .string)
    }

    func makeSession() -> SavedSession? {
        guard let size = selectedSize, let sum = summary else { return nil }
        return SavedSession(date: Date(), chip: info.chip, macOS: info.macOS,
                            sizeID: size.id, limit: size.limit, runCount: sum.runCount,
                            validCount: sum.validCount, best: sum.best, mean: sum.mean,
                            stdDev: sum.stdDev,
                            runs: results.map { SavedRun(run: $0.run, valid: $0.valid, prime: $0.prime, seconds: $0.seconds, steps: $0.steps.map { SavedStep(step: $0.step, elapsed: $0.elapsed) }) })
    }
}
