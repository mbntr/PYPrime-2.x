import SwiftUI
import AppKit

/// The CLT toolchain lacks the SwiftUI macro plugin, so @State is unavailable;
/// tiny ObservableObject holders carry the same per-view state.
final class ExpansionState: ObservableObject {
    @Published var isExpanded = false
}

final class PaneState: ObservableObject {
    @Published var rightTab = 0
    @Published var confirmClear = false
}

/// Full tier name for a live clock channel, resolved against the
/// running chip — the channel letter is not a tier (on M5, PCPU is the
/// super tier and MCPU the second tier). See SystemInfo.tierLabel.
private func clusterLabel(_ name: String, chip: String) -> String {
    switch SystemInfo.tierLabel(chip: chip, channel: name) {
    case "S": return "Super"
    case "P": return "Performance"
    case "E": return "Efficiency"
    case "M": return "Medium"
    default: return name
    }
}

// MARK: - Window chrome

/// Enforces the fixed 892×620 design size. This used to live only in
/// WindowStyler as a one-shot first-appearance pin, and the delegate
/// version still fought itself: `windowWillResize` handed back
/// (892, 620) as a *frame* size, but the frame is (892, 648) — content
/// plus the title bar — so AppKit shrank the content to 592pt and
/// `windowDidResize` then saw "frame == fixed" and never corrected it.
/// The veto now returns the *current* frame size whatever was
/// requested, `windowDidResize` compares the *content* size, and
/// `minSize`/`maxSize` (frame sizes, not content sizes) go through
/// `frameRect(forContentRect:)`. AppDelegate re-installs all of this
/// whenever the window becomes key, since SwiftUI re-asserts its own
/// window management on activation.
enum FixedWindow {
    static let contentSize = NSSize(width: 892, height: 620)

    final class Delegate: NSObject, NSWindowDelegate {
        /// Veto every resize: hand back the current frame size.
        func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
            sender.frame.size
        }

        func windowDidResize(_ notification: Notification) {
            guard let window = notification.object as? NSWindow,
                  window.contentLayoutRect.size != FixedWindow.contentSize else { return }
            window.setContentSize(FixedWindow.contentSize)
        }
    }

    static let delegate = Delegate()

    static func apply(_ window: NSWindow) {
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear

        // Fixed-size design: no .resizable style, and every bound
        // pinned. No state restoration either — a previously enlarged
        // frame must not come back on launch.
        window.styleMask.remove(.resizable)
        let frameSize = window.frameRect(
            forContentRect: NSRect(origin: .zero, size: contentSize)).size
        window.minSize = frameSize
        window.maxSize = frameSize
        window.contentMinSize = contentSize
        window.contentMaxSize = contentSize
        window.isRestorable = false
        window.delegate = delegate
        if window.contentLayoutRect.size != contentSize {
            window.setContentSize(contentSize)
            window.center()
        }
    }
}

/// Re-asserts FixedWindow whenever SwiftUI creates or activates a
/// window, since WindowStyler's updateNSView only runs on view updates.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { note in
            if let window = note.object as? NSWindow { FixedWindow.apply(window) }
        }
        NSApplication.shared.windows.forEach(FixedWindow.apply)
    }
}

/// Frosted-glass chrome: full-size content under a transparent title bar,
/// hidden title text, and no opaque window background — the VisualEffectView
/// underneath paints the real desktop blur. Size enforcement lives in
/// FixedWindow (see above); this is just the first-appearance backstop.
struct WindowStyler: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard let window = view.window else {
            DispatchQueue.main.async { [weak view] in
                guard let view, let window = view.window else { return }
                FixedWindow.apply(window)
            }
            return
        }
        FixedWindow.apply(window)
    }
}

/// Real macOS vibrancy: blurs whatever is behind the window.
struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}

// MARK: - Shared components

/// Frosted card: subtle fill plus hairline stroke, adapts to light/dark mode.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
            )
    }
}

/// One label/value row inside a card.
struct InfoRow<Trailing: View>: View {
    let label: String
    @ViewBuilder var trailing: Trailing

    init(_ label: String, @ViewBuilder trailing: () -> Trailing) {
        self.label = label
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 10)
            trailing
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }
}

extension InfoRow where Trailing == Text {
    init(_ label: String, value: String) {
        self.init(label) { Text(value) }
    }
}

/// Rounded stat box for the summary row.
struct StatBox: View {
    let value: String
    let label: String
    var tint: Color? = nil

    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint ?? Color.primary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

/// Bordered dropdown pill — the one control used by both Sieve size and Runs,
/// so the two configuration rows open the same kind of menu dialogue.
struct MenuPill: View {
    let title: String

    var body: some View {
        // Single trailing disclosure chevron is drawn by the menu style itself —
        // no custom icon here, otherwise the pill shows two chevron affordances.
        Text(title)
            .monospacedDigit()
            .fontWeight(.medium)
            .frame(minWidth: 30)
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
        )
    }
}

/// Dropdown pill picker — the one control used by both Sieve size and Runs,
/// so the two configuration rows open the same kind of menu dialogue.
struct MenuPillPicker<Option: Hashable>: View {
    let options: [Option]
    let currentTitle: String
    let isSelected: (Option) -> Bool
    let title: (Option) -> String
    let onSelect: (Option) -> Void
    var disabled = false

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    onSelect(option)
                } label: {
                    HStack {
                        Text(title(option))
                        if isSelected(option) {
                            Spacer()
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            MenuPill(title: currentTitle)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(disabled)
    }
}

/// Scrollable list inside the standard framed card — shared by the Results
/// and History tabs so the two lists cannot drift apart visually.
struct FramedList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 0) { content }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.03))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
                )
                .padding(.horizontal, 14)
                .padding(.top, 12)
        }
    }
}

struct ContentView: View {
    @StateObject var engine: BenchmarkEngine
    @StateObject var clock: ClockMonitor
    @StateObject var history: HistoryStore
    let info: SystemInfo
    @StateObject private var pane = PaneState()
    @StateObject private var coresState = ExpansionState()
    @StateObject private var memoryState = ExpansionState()
    @StateObject private var memoryProbe = MemoryProbe()

    var body: some View {
        ZStack {
            VisualEffectView()
            HStack(spacing: 0) {
                leftPane
                    .frame(width: 430)
                Divider()
                rightPane
                    .frame(width: 460)
            }
            .frame(width: 892, height: 620)
        }
        .background(WindowStyler())
        .onAppear { clock.start() }
        .onChange(of: engine.isRunning) { running in
            running ? clock.pause() : clock.resume()
        }
    }

    // MARK: Left — configuration and system info

    /// Plain-text breakdown like "4P · 6E" so the bar colours are decodable
    /// without hovering, matching the P/E notation used on the Clock rate row.
    private var coresSummaryText: String {
        // Only called when the kernel reports labelled classes.
        info.coreClusters
            .map { "\($0.count)\($0.label)" }
            .joined(separator: " · ")
    }

    private var coresTooltip: String {
        // No labelled classes (e.g. Intel: no perflevel keys) — plain total.
        guard info.coreClusters.contains(where: { !$0.label.isEmpty }) else {
            return "\(info.coresTotal) cores"
        }
        return info.coreClusters.map { cluster in
            let kind: String
            switch cluster.label {
            case "S": kind = "Super"
            case "P": kind = "Performance"
            case "E": kind = "Efficiency"
            default: kind = "Level-\(cluster.level)"
            }
            return "\(cluster.count) \(kind) \(cluster.count == 1 ? "core" : "cores")"
        }.joined(separator: ", ")
    }

    private func clusterColor(_ cluster: CoreCluster) -> Color {
        switch cluster.label {
        case "S": return .purple   // super
        case "P": return .orange   // performance
        case "E": return .teal     // efficiency — deliberately not the green used for valid runs
        default: return Color.secondary.opacity(0.7)
        }
    }

    /// Pill map beside the core count. Up to 24 cores it is one pill per
    /// core — the class counts stay legible at a glance. Past that (M5
    /// Ultra and beyond) one pill per core would overflow the row, so the
    /// map becomes a fixed-width density bar: one segment per core, but
    /// each cluster gets a width proportional to its share of the total,
    /// so the S/P split still reads instantly and the exact counts stay
    /// in the "(24S · 24P)" summary beside it.
    @ViewBuilder
    private var corePillMap: some View {
        if info.coresTotal <= 24 {
            HStack(spacing: 4) {
                ForEach(info.coreClusters, id: \.level) { cluster in
                    HStack(spacing: 2) {
                        ForEach(0..<cluster.count, id: \.self) { _ in
                            Capsule().fill(clusterColor(cluster)).frame(width: 3, height: 10)
                        }
                    }
                }
            }
        } else {
            let budget = 132.0  // total width of the density bar, in points
            HStack(spacing: 4) {
                ForEach(info.coreClusters, id: \.level) { cluster in
                    let clusterWidth = budget * Double(cluster.count) / Double(max(info.coresTotal, 1))
                    let segment = max(1.0, (clusterWidth - Double(cluster.count - 1)) / Double(max(cluster.count, 1)))
                    HStack(spacing: 1) {
                        ForEach(0..<cluster.count, id: \.self) { _ in
                            Capsule().fill(clusterColor(cluster)).frame(width: segment, height: 10)
                        }
                    }
                }
            }
        }
    }

    private var coresTrailing: some View {
        HStack(spacing: 7) {
            Text("\(info.coresTotal)")
                .font(.system(.body, design: .monospaced))
            // Only show the (4P · 6E) summary and pill map when the kernel
            // reports labelled core classes; Intel reports none, so it just
            // shows the total count.
            if info.coreClusters.contains(where: { !$0.label.isEmpty }) {
                Text("(\(coresSummaryText))")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(.secondary)
                // Per-core pill map (see corePillMap). The row expands to
                // live per-cluster clocks.
                corePillMap
            }
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { coresState.isExpanded.toggle() }
            } label: {
                // Small glyph, glyph-width wide so it right-aligns with
                // the other InfoRow values (no dead space to its right),
                // 18pt tall so it doesn't make the Cores row taller
                // than every other InfoRow.
                Image(systemName: coresState.isExpanded ? "minus" : "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 11, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .help(coresTooltip)
    }

    /// Published maximum for a cluster, or the highest clock observed this
    /// session prefixed with ≥ when the chip isn't in the table yet.
    private func clusterMaxText(_ name: String) -> (text: String, help: String?) {
        let observed = clock.peaksMHz[name]
        let published = info.maxGHz(forChannel: name)
        if let published {
            return (String(format: "max %.2f GHz", published), nil)
        }
        if let observed {
            return (String(format: "≥ %.2f GHz", observed / 1000),
                    "No published maximum for this chip yet — highest clock observed this session.")
        }
        return ("", nil)
    }

    private var coresExpansion: some View {
        VStack(alignment: .leading, spacing: 5) {
            if clock.samplerFailed {
                if let maxGHz = info.intelMaxGHz {
                    // Intel exposes no live per-cluster telemetry, but
                    // the OS does publish the maximum frequency.
                    HStack(spacing: 8) {
                        Text("Maximum")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "max %.2f GHz", maxGHz))
                            .fontWeight(.medium)
                            .help("Published maximum from the OS (hw.cpufrequency_max)")
                    }
                    .font(.system(size: 11, design: .monospaced))
                } else {
                    Text("Clock telemetry unavailable on this system.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if clock.clustersMHz.isEmpty {
                Text("Reading clocks…")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(clock.clustersMHz.keys.sorted(), id: \.self) { name in
                    let mhz = clock.clustersMHz[name] ?? 0
                    let maxInfo = clusterMaxText(name)
                    HStack(spacing: 8) {
                        Text(clusterLabel(name, chip: info.chip))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.2f GHz", mhz / 1000))
                            .fontWeight(.medium)
                            .help("Live frequency of this core cluster")
                        if !maxInfo.text.isEmpty {
                            Text(maxInfo.text)
                                .foregroundStyle(.tertiary)
                                .help(maxInfo.help ?? "Published maximum clock")
                        }
                    }
                    .font(.system(size: 11, design: .monospaced))
                }
                if engine.isRunning {
                    Text("Live sampling pauses during a benchmark.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 1)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 7)
        .transition(.opacity)
    }

    private var memoryTrailing: some View {
        HStack(spacing: 7) {
            Text(info.memoryText)
                .font(.system(.body, design: .monospaced))
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { memoryState.isExpanded.toggle() }
                // Run the probe on expand, like the live clocks under
                // Cores — but never during a benchmark, or the probe
                // itself would skew the measurement.
                if memoryState.isExpanded && !engine.isRunning {
                    memoryProbe.measure()
                }
            } label: {
                Image(systemName: memoryState.isExpanded ? "minus" : "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 11, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .help("Measure sequential memory bandwidth and pointer-chase latency")
    }

    private var memoryExpansion: some View {
        VStack(alignment: .leading, spacing: 5) {
            if engine.isRunning {
                Text("Pause the benchmark to measure memory.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else if memoryProbe.isMeasuring {
                Text("Measuring memory…")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else if let r = memoryProbe.result {
                memoryMetricRow("Sequential read", String(format: "%.2f GB/s", r.readGBs),
                                "Multi-threaded sequential read over 256 MiB (larger than the L3), best of three passes")
                memoryMetricRow("Sequential write", String(format: "%.2f GB/s", r.writeGBs),
                                "Multi-threaded sequential write over 256 MiB (larger than the L3), best of three passes")
                memoryMetricRow("Pointer-chase latency", String(format: "%.1f ns", r.latencyNs),
                                "Data-dependent pointer chase over a 48 MiB chain — an upper bound on unloaded access latency")
            } else {
                Text("No measurement yet.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 7)
        .transition(.opacity)
    }

    private func memoryMetricRow(_ label: String, _ value: String, _ help: String) -> some View {
        HStack(spacing: 8) {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.medium).help(help)
        }
        .font(.system(size: 11, design: .monospaced))
    }

    private var maxClockTrailing: some View {
        Group {
            if let intelMaxHz = info.intelMaxHz {
                // Intel Macs: hw.cpufrequency_max is the one published figure
                // (the key does not exist on Apple Silicon).
                Text(String(format: "%.2f GHz", intelMaxHz / 1_000_000_000))
                    .font(.system(.body, design: .monospaced))
            } else if info.maxSuperGHz != nil || info.maxPerfGHz != nil || info.maxEffGHz != nil {
                // Whichever published maxima the chip table carries, in
                // S · P · E order (most chips have only P and E).
                let published: [String] = [
                    info.maxSuperGHz.map { String(format: "%.2f GHz S", $0) },
                    info.maxPerfGHz.map { String(format: "%.2f GHz P", $0) },
                    info.maxEffGHz.map { String(format: "%.2f GHz E", $0) },
                ].compactMap { $0 }
                Text(published.joined(separator: " · "))
                    .font(.system(.body, design: .monospaced))
            } else {
                // Fallback for chips not in the published table yet: the
                // highest clocks observed this session, prefixed with ≥ so
                // it reads as a lower bound rather than a guessed number.
                let parts: [String] = [
                    clock.peakSuperGHz.map { String(format: "≥ %.2f GHz S", $0) },
                    clock.peakPerformanceGHz.map { String(format: "≥ %.2f GHz P", $0) },
                    clock.peakEfficiencyGHz.map { String(format: "≥ %.2f GHz E", $0) },
                ].compactMap { $0 }
                if parts.isEmpty {
                    // Telemetry permanently unavailable (e.g. Intel) rather
                    // than still warming up.
                    Text(clock.samplerFailed ? "Not available" : "Reading…")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.tertiary)
                } else {
                    Text(parts.joined(separator: " · "))
                        .font(.system(.body, design: .monospaced))
                        .help("No published maximum for this chip yet — showing the highest clocks observed this session.")
                }
            }
        }
    }

    private var leftPane: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    // Wordmark — top left, tucked under the traffic lights.
                    VStack(alignment: .leading, spacing: 1) {
                        Text("PYPRIME 2")
                            .font(.system(size: 21, weight: .bold))
                            .italic()
                            .tracking(1.4)
                        Text("v\(appBuildNumber) alpha")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.top, 28) // clears the traffic-light buttons
                    .padding(.bottom, 2)

                    Text("System")
                        .font(.headline)

                    Card {
                        VStack(spacing: 0) {
                            // Every datapoint in the System card is
                            // monospace, matching the Cores / Clock rate
                            // rows; only the labels stay in the system font.
                            InfoRow("SoC") { Text(info.chip).font(.system(.body, design: .monospaced)) }
                            Divider()
                            InfoRow("Cores") { coresTrailing }
                            if coresState.isExpanded { coresExpansion }
                            Divider()
                            InfoRow("Clock rate") { maxClockTrailing }
                            Divider()
                            InfoRow("Memory") { memoryTrailing }
                            if memoryState.isExpanded { memoryExpansion }
                            Divider()
                            InfoRow("macOS") { Text(info.macOS).font(.system(.body, design: .monospaced)) }
                            Divider()
                            InfoRow("Benchmark version") { Text(info.benchmarkVersion).font(.system(.body, design: .monospaced)) }
                        }
                    }

                    Text("Benchmark")
                        .font(.headline)
                        .padding(.top, 8)

                    Card {
                        VStack(spacing: 0) {
                            // Sieve size — label left, dropdown pill right.
                            HStack(spacing: 12) {
                                Text("Sieve size").foregroundStyle(.secondary)
                                Spacer(minLength: 10)
                                MenuPillPicker(options: engine.sizes,
                                               currentTitle: engine.selectedSize?.id ?? "—",
                                               isSelected: { $0.id == engine.selectedSizeID },
                                               title: { $0.id },
                                               onSelect: { engine.selectedSizeID = $0.id },
                                               disabled: engine.isRunning)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)

                            Divider()
                            if let size = engine.selectedSize {
                                InfoRow("Sieve allocation", value: formatBytes(size.bytes))
                                Divider()
                            }

                            if engine.guardBlocked {
                                guardRow("Sieve exceeds half of physical memory — this size is disabled.",
                                         systemImage: "xmark.octagon.fill", color: .red)
                                Divider()
                            } else if engine.guardWarning {
                                guardRow("Sieve exceeds a quarter of physical memory — expect slower, less stable runs.",
                                         systemImage: "exclamationmark.triangle.fill", color: .orange)
                                Divider()
                            }

                            // Runs — same dropdown dialogue as the sieve size.
                            HStack(spacing: 12) {
                                Text("Runs").foregroundStyle(.secondary)
                                Spacer(minLength: 10)
                                MenuPillPicker(options: Array(1...21),
                                               currentTitle: "\(engine.runCount)",
                                               isSelected: { $0 == engine.runCount },
                                               title: { "\($0)" },
                                               onSelect: { engine.runCount = $0 },
                                               disabled: engine.isRunning)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)

                            if engine.isRunning {
                                Divider()
                                InfoRow("Progress", value: engine.progressText)
                                Divider()
                                HStack(spacing: 12) {
                                    ProgressView(value: engine.progress)
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                            } else if !engine.statusMessage.isEmpty {
                                Divider()
                                InfoRow("Status", value: engine.statusMessage)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }

            Divider()

            // Pinned action bar — the primary action lives at the bottom of the pane.
            HStack(spacing: 8) {
                if engine.isRunning {
                    Button("Cancel", role: .destructive) { engine.cancel() }
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                } else {
                    Button("Start benchmark") { engine.start() }
                        .buttonStyle(.borderedProminent)
                        .disabled(engine.guardBlocked)
                        .keyboardShortcut(.defaultAction)
                    Button("Clear results") { engine.reset() }
                        .disabled(engine.results.isEmpty)
                    Spacer()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }

    private func guardRow(_ text: String, systemImage: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).foregroundStyle(color)
            Text(text).font(.callout).foregroundStyle(color)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: Right — wordmark, results / history

    private var rightPane: some View {
        VStack(spacing: 0) {
            Picker("", selection: $pane.rightTab) {
                Text("Results").tag(0)
                Text("History").tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 8)

            Divider()

            if pane.rightTab == 0 {
                currentResults
            } else {
                historyList
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var currentResults: some View {
        VStack(spacing: 0) {
            if engine.results.isEmpty {
                ScrollView {
                    emptyState("No runs yet.",
                               "Configure a size on the left and press Start benchmark.")
                }
            } else {
                FramedList {
                    ForEach(Array(engine.results.enumerated()), id: \.element.id) { index, result in
                        RunRow(run: result.run, valid: result.valid, prime: result.prime,
                               seconds: result.seconds, steps: result.steps,
                               shade: index % 2 == 0)
                    }
                }

                if let sum = engine.summary {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            StatBox(value: String(format: "%.3f", sum.best), label: "Best (s)")
                            StatBox(value: String(format: "%.3f", sum.mean), label: "Mean (s)")
                            StatBox(value: String(format: "± %.3f", sum.stdDev), label: "Std dev (s)")
                            StatBox(value: "\(sum.validCount)/\(sum.runCount)",
                                    label: "Valid",
                                    tint: sum.validCount == engine.runCount ? .green : .red)
                        }
                        HStack {
                            Spacer()
                            Button("Copy result") { engine.copyResult() }
                            Button("Save to history") { saveCurrent() }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private var historyList: some View {
        VStack(spacing: 0) {
            if history.sessions.isEmpty {
                ScrollView {
                    emptyState("No saved results.",
                               "Finish a benchmark and press Save to history.")
                }
            } else {
                FramedList {
                    ForEach(Array(history.sessions.enumerated()), id: \.element.id) { index, session in
                        HistoryRow(session: session, shade: index % 2 == 0) {
                            history.delete(session)
                        }
                    }
                }
                HStack {
                    Spacer()
                    Button("Clear all…", role: .destructive) { pane.confirmClear = true }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
        .confirmationDialog("Delete all saved results?", isPresented: $pane.confirmClear,
                            titleVisibility: .visible) {
            Button("Clear all", role: .destructive) { history.clearAll() }
        }
    }

    private func saveCurrent() {
        guard let session = engine.makeSession() else { return }
        history.add(session)
        pane.rightTab = 1
    }

    private func emptyState(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 6) {
            Spacer().frame(height: 60)
            Text(title).font(.headline).foregroundStyle(.secondary)
            Text(subtitle).font(.callout).foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 40)
    }
}

// MARK: - Rows

/// One benchmark run, expandable to per-step timings. Zebra-shaded rows.
struct RunRow: View {
    let run: Int
    let valid: Bool
    let prime: UInt64
    let seconds: Double
    let steps: [StepSample]
    var shade = false

    @StateObject private var expansion = ExpansionState()

    var body: some View {
        VStack(spacing: 0) {
            // Header — plus/minus expander, bold coloured run label, monospaced numbers.
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { expansion.isExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: expansion.isExpanded ? "minus" : "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 11)
                    Text("Run \(run)")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(valid ? Color.green : Color.red)
                        .help(valid ? "Valid run — prime found" : "Invalid run — no prime found")
                    Spacer()
                    // Fixed-width right-aligned columns so the prime counts
                    // and times stack into one monospace table down the rows.
                    Text(formatNumber(prime))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 96, alignment: .trailing)
                        .lineLimit(1)
                    Text(String(format: "%.3f s", seconds))
                        .font(.system(.body, design: .monospaced))
                        .fontWeight(.medium)
                        .frame(width: 92, alignment: .trailing)
                }
                .padding(.vertical, 7)
                .padding(.horizontal, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expansion.isExpanded {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(steps.enumerated()), id: \.element.step) { index, sample in
                        let previous = index > 0 ? steps[index - 1].elapsed : 0
                        HStack {
                            Text("Step \(sample.step)").foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "+%.3f s", sample.elapsed - previous))
                            Text(String(format: "%.3f s", sample.elapsed))
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(.caption, design: .monospaced))
                    }
                    if steps.isEmpty {
                        Text("No step data recorded.").font(.callout).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, 8)
                .padding(.leading, 29)
                .padding(.trailing, 14)
                .transition(.opacity)
            }
        }
        .background(shade ? Color.primary.opacity(0.045) : Color.clear)
    }
}

/// One saved session in the history tab, expandable to its runs.
struct HistoryRow: View {
    let session: SavedSession
    var shade = false
    let onDelete: () -> Void

    @StateObject private var expansion = ExpansionState()

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            // Header — plus/minus expander as a Button (like RunRow); the
            // trash button is a sibling control, not nested inside a tap
            // gesture, so deleting a session cannot toggle expansion.
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { expansion.isExpanded.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: expansion.isExpanded ? "minus" : "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 11)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Self.formatter.string(from: session.date)).fontWeight(.medium)
                            Text("\(session.sizeID) · \(session.validCount)/\(session.runCount) valid · mean \(String(format: "%.3f", session.mean)) s · best \(String(format: "%.3f", session.best)) s")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                Button(role: .destructive) { onDelete() } label: {
                    Image(systemName: "trash")
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help("Delete this session")
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 14)

            if expansion.isExpanded {
                VStack(spacing: 0) {
                    ForEach(session.runs) { run in
                        RunRow(run: run.run, valid: run.valid, prime: run.prime,
                               seconds: run.seconds,
                               steps: run.steps.map { StepSample(step: $0.step, elapsed: $0.elapsed) },
                               shade: run.run % 2 == 0)
                    }
                }
                .padding(.top, 6)
                .transition(.opacity)
            }
        }
        .background(shade ? Color.primary.opacity(0.045) : Color.clear)
    }
}
