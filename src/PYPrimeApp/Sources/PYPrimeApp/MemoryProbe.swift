import Foundation

/// One memory measurement: sequential read/write bandwidth over a buffer
/// larger than the L3, and pointer-chase latency over a 48 MiB chain.
/// This is a coarse, single-threaded probe (like the live clocks under the
/// Cores `+`), not a STREAM benchmark — the UI labels it as such.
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

    private static let bandwidthBytes = 64 * 1024 * 1024  // 64 MiB, > L3

    private static func bandwidthReadGBs() -> Double {
        let words = bandwidthBytes / 8
        let ptr = UnsafeMutablePointer<UInt64>.allocate(capacity: words)
        defer { ptr.deallocate() }
        for i in 0..<words { ptr[i] = 0x5A5A5A5A5A5A5A5A }
        // Untimed warmup: page the buffer in and settle the caches, so the
        // timed pass measures steady state, not first-touch cost.
        _ = sumWords(ptr, words)
        let start = Date()
        let acc = sumWords(ptr, words)
        let elapsed = Date().timeIntervalSince(start)
        if acc == 0xDEADBEEF { FileHandle.standardOutput.write(Data([0x00])) }
        return Double(bandwidthBytes) / max(elapsed, .ulpOfOne) / 1e9
    }

    private static func bandwidthWriteGBs() -> Double {
        let words = bandwidthBytes / 8
        let ptr = UnsafeMutablePointer<UInt64>.allocate(capacity: words)
        defer { ptr.deallocate() }
        for i in 0..<words { ptr[i] = UInt64(i) }
        let start = Date()
        for i in 0..<words { ptr[i] = UInt64(i) &+ 1 }
        let elapsed = Date().timeIntervalSince(start)
        // Read back so the stores cannot be optimised away.
        let acc = sumWords(ptr, words)
        if acc == 0xDEADBEEF { FileHandle.standardOutput.write(Data([0x00])) }
        return Double(bandwidthBytes) / max(elapsed, .ulpOfOne) / 1e9
    }

    /// Eight independent accumulators so the loop is load-bound, not
    /// serialised on one add dependency.
    private static func sumWords(_ ptr: UnsafeMutablePointer<UInt64>, _ words: Int) -> UInt64 {
        var a0: UInt64 = 0, a1: UInt64 = 0, a2: UInt64 = 0, a3: UInt64 = 0
        var a4: UInt64 = 0, a5: UInt64 = 0, a6: UInt64 = 0, a7: UInt64 = 0
        var chunk = 0
        while chunk + 7 < words {
            a0 &+= ptr[chunk]; a1 &+= ptr[chunk + 1]; a2 &+= ptr[chunk + 2]; a3 &+= ptr[chunk + 3]
            a4 &+= ptr[chunk + 4]; a5 &+= ptr[chunk + 5]; a6 &+= ptr[chunk + 6]; a7 &+= ptr[chunk + 7]
            chunk += 8
        }
        while chunk < words { a0 &+= ptr[chunk]; chunk += 1 }
        return a0 &+ a1 &+ a2 &+ a3 &+ a4 &+ a5 &+ a6 &+ a7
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
