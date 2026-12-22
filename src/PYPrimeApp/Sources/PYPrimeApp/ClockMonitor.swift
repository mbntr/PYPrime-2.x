import AppKit
import Foundation

#if arch(arm64)
import SoCMetrics

/// Live per-cluster CPU frequency, read from the private IOReport framework —
/// the same source `powermetrics` uses — without sudo. Polled on a background
/// thread and paused while a benchmark runs so it can never add load to a
/// measurement. Degrades to "unavailable" if IOReport is unreadable.
@MainActor
final class ClockMonitor: ObservableObject {
    @Published var clustersMHz: [String: Double] = [:]
    @Published var samplerFailed = false
    /// Highest frequency seen per cluster since launch — the fallback for
    /// chips whose published maximum is not in the SystemInfo table yet.
    @Published var peaksMHz: [String: Double] = [:]

    private var sampler: SoCSampler?
    private var timer: Timer?
    private let queue = DispatchQueue.global(qos: .utility)
    /// Chip name, used only to map IOReport channel names (PCPU/MCPU/ECPU)
    /// to core tiers — the channel letter is not a tier on M5.
    let chip: String

    init(chip: String = SystemInfo.current.chip) { self.chip = chip }

    func start() {
        guard sampler == nil else { return }
        queue.async { [weak self] in
            guard let sampler = try? SoCSampler() else {
                DispatchQueue.main.async { self?.samplerFailed = true }
                return
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.sampler = sampler
                self.resume()
            }
        }
    }

    func pause() {
        timer?.invalidate()
        timer = nil
    }

    func resume() {
        guard sampler != nil, timer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func tick() {
        guard let sampler else { return }
        queue.async { [weak self] in
            let clusters = sampler.sample(interval: 0.6).cpuClusterFrequenciesMHz ?? [:]
            DispatchQueue.main.async {
                guard let self else { return }
                self.clustersMHz = clusters
                var merged = self.peaksMHz
                for (name, mhz) in clusters {
                    merged[name] = max(merged[name] ?? 0, mhz)
                }
                self.peaksMHz = merged
            }
        }
    }

    var peakSuperGHz: Double? { peakGHz(forTier: "S") }
    var peakPerformanceGHz: Double? { peakGHz(forTier: "P") }
    var peakEfficiencyGHz: Double? { peakGHz(forTier: "E") }

    private func peakGHz(forTier label: String) -> Double? {
        peaksMHz
            .filter { SystemInfo.tierLabel(chip: chip, channel: $0.key) == label }
            .values.max()
            .map { $0 / 1000 }
    }
}
#else
/// x86_64: no IOReport CPU-cluster channels exist on Intel, so live clocks
/// are unavailable rather than guessed. The stub keeps the same API so the
/// UI degrades to "not available" instead of showing stale values.
@MainActor
final class ClockMonitor: ObservableObject {
    @Published var clustersMHz: [String: Double] = [:]
    @Published var samplerFailed = true
    @Published var peaksMHz: [String: Double] = [:]

    func start() { samplerFailed = true }
    func pause() {}
    func resume() {}
    var peakSuperGHz: Double? { nil }
    var peakPerformanceGHz: Double? { nil }
    var peakEfficiencyGHz: Double? { nil }
    let chip: String = ""
}
#endif
