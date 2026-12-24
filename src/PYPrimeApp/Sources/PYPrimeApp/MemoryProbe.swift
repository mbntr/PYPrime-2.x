import Darwin
import Foundation

/// One memory measurement: sequential read/write bandwidth over a buffer
/// larger than the L3, and pointer-chase latency over a 48 MiB chain.
///
/// Bandwidth is measured multi-threaded — one thread per physical
/// core, each on its own slice of a 256 MiB buffer — with a warmup
/// pass plus three timed passes and the best reported. The earlier
/// single-threaded version never saturated the memory controller
/// (~15 GB/s read on an M5, write inflated by write-back cache) and
/// was hostage to power state: with an LLM already running, the SoC
/// was awake and boosted, so the same probe read much higher.
/// Saturating the controller ourselves and taking the best of several
/// passes makes the number state-independent. Write uses ordinary
/// stores, so each cold cache line pays a read-for-ownership and the
/// write number honestly reads below the read number — the old
/// single-threaded 70 GB/s was mostly cache, not DRAM. Still a coarse
/// probe (like the live clocks under the Cores `+`), not a STREAM
/// benchmark — the UI labels it as such.
struct MemoryResult {
    let readGBs: Double
    let writeGBs: Double
    let latencyNs: Double
}

@MainActor
final class MemoryProbe: ObservableObject {
    @Published private(set) var result: MemoryResult? = nil
    @Published private(set) var isMeasuring = false

    func measure() {
        guard !isMeasuring else { return }
        isMeasuring = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let measured = Self.run()
            DispatchQueue.main.async {
                self?.isMeasuring = false
                self?.result = measured
            }
        }
    }

    private static func run() -> MemoryResult {
        MemoryResult(readGBs: bandwidthReadGBs(),
                     writeGBs: bandwidthWriteGBs(),
                     latencyNs: pointerChaseLatencyNs())
    }

    // MARK: - Bandwidth

    /// 256 MiB — comfortably above every L3 in the chip table (M5: 32 MiB)
    /// — capped at 1/8 of physical RAM so small machines still measure
    /// outside the cache.
    private static var bandwidthBytes: Int {
        let ram = Int(ProcessInfo.processInfo.physicalMemory)
        return max(64 * 1024 * 1024, min(256 * 1024 * 1024, ram / 8))
    }

    /// Every physical core: all of them pull from the same memory
    /// controller, and more threads means more outstanding misses.
    private static var threadCount: Int {
        if let n = sysctlInt("hw.physicalcpu"), n > 0 { return n }
        return max(1, ProcessInfo.processInfo.activeProcessorCount)
    }

    private static func bandwidthReadGBs() -> Double {
        let bytes = bandwidthBytes
        let words = bytes / 8
        let ptr = UnsafeMutablePointer<UInt64>.allocate(capacity: words)
        defer { ptr.deallocate() }
        for i in 0..<words { ptr[i] = 0x5A5A5A5A5A5A5A5A }
        let threads = threadCount
        // Untimed warmup: fault the pages in and wake the memory
        // controller, so the timed passes measure steady state, not
        // first-touch cost or a cold power state.
        _ = parallelSum(ptr, words, threads)
        var best = 0.0
        for _ in 0..<3 {
            let start = Date()
            let acc = parallelSum(ptr, words, threads)
            let elapsed = Date().timeIntervalSince(start)
            if acc == 0xDEADBEEF { FileHandle.standardOutput.write(Data([0x00])) }
            best = max(best, Double(bytes) / max(elapsed, .ulpOfOne) / 1e9)
        }
        return best
    }

    private static func bandwidthWriteGBs() -> Double {
        let bytes = bandwidthBytes
        let words = bytes / 8
        let threads = threadCount
        // Two buffers, alternating passes: each timed pass writes a
        // buffer the previous pass left cold, so write-back residency
        // from the pass before can't inflate the number.
        let a = UnsafeMutablePointer<UInt64>.allocate(capacity: words)
        let b = UnsafeMutablePointer<UInt64>.allocate(capacity: words)
        defer { a.deallocate(); b.deallocate() }
        for i in 0..<words { a[i] = UInt64(i); b[i] = UInt64(i) }
        parallelWrite(a, words, threads)  // warmup
        var best = 0.0
        for pass in 0..<3 {
            let ptr = pass.isMultiple(of: 2) ? a : b
            let start = Date()
            parallelWrite(ptr, words, threads)
            let elapsed = Date().timeIntervalSince(start)
            // Untimed read-back so the stores cannot be elided.
            let acc = parallelSum(ptr, words, threads)
            if acc == 0xDEADBEEF { FileHandle.standardOutput.write(Data([0x00])) }
            best = max(best, Double(bytes) / max(elapsed, .ulpOfOne) / 1e9)
        }
        return best
    }

    /// Sums a buffer split into `threads` contiguous slices, one thread
    /// each. Returns the combined checksum to keep the loads live.
    private static func parallelSum(_ ptr: UnsafeMutablePointer<UInt64>,
                                    _ words: Int, _ threads: Int) -> UInt64 {
        let results = UnsafeMutablePointer<UInt64>.allocate(capacity: threads)
        defer { results.deallocate() }
        let per = words / threads
        DispatchQueue.concurrentPerform(iterations: threads) { t in
            let lo = t * per
            let hi = t == threads - 1 ? words : lo + per
            results[t] = sumWords(ptr.advanced(by: lo), hi - lo)
        }
        var total: UInt64 = 0
        for t in 0..<threads { total &+= results[t] }
        return total
    }

    /// Writes a buffer split into `threads` contiguous slices, one
    /// thread each.
    private static func parallelWrite(_ ptr: UnsafeMutablePointer<UInt64>,
                                      _ words: Int, _ threads: Int) {
        let per = words / threads
        DispatchQueue.concurrentPerform(iterations: threads) { t in
            let lo = t * per
            let hi = t == threads - 1 ? words : lo + per
            let base = ptr.advanced(by: lo)
            for i in 0..<(hi - lo) { base[i] = UInt64(i) &+ 1 }
        }
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    /// Sixteen independent accumulators so the loop is load-bound, not
    /// serialised on one add dependency — and wide enough for the
    /// compiler to unroll into vector loads (8 accumulators measured
    /// ~90 GB/s, 16 measured ~123 GB/s on the same M5).
    private static func sumWords(_ ptr: UnsafeMutablePointer<UInt64>, _ words: Int) -> UInt64 {
        var acc = [UInt64](repeating: 0, count: 16)
        var chunk = 0
        while chunk + 15 < words {
            for k in 0..<16 { acc[k] &+= ptr[chunk + k] }
            chunk += 16
        }
        while chunk < words { acc[0] &+= ptr[chunk]; chunk += 1 }
        return acc.reduce(0, &+)
    }

    // MARK: - Latency

    private static let chaseEntries = 12_582_912  // × 4 bytes = 48 MiB chain
    private static let chaseSteps = 5_000_000

    private static func pointerChaseLatencyNs() -> Double {
        let ptr = UnsafeMutablePointer<UInt32>.allocate(capacity: chaseEntries)
        defer { ptr.deallocate() }
        // Random permutation of the indices, then link it into one chain
        // so chasing follows a data-dependent path (no prefetching).
        var order = [UInt32](0..<UInt32(chaseEntries))
        var rng: UInt64 = 0x9E3779B97F4A7C15
        func nextRandom() -> UInt64 {
            rng ^= rng << 13
            rng ^= rng >> 7
            rng ^= rng << 17
            return rng
        }
        for i in stride(from: chaseEntries - 1, through: 1, by: -1) {
            let j = Int(nextRandom() % UInt64(i + 1))
            order.swapAt(i, j)
        }
        for k in 0..<chaseEntries {
            ptr[Int(order[k])] = order[(k + 1) % chaseEntries]
        }
        var idx = order[0]
        let start = Date()
        for _ in 0..<chaseSteps {
            idx = ptr[Int(idx)]
        }
        let elapsed = Date().timeIntervalSince(start)
        if idx == 0xFFFF_FFFF { FileHandle.standardOutput.write(Data([0x00])) }
        return elapsed * 1e9 / Double(chaseSteps)
    }
}
