import SwiftUI

@main
struct PYPrimeApp: App {
    // Re-asserts the fixed window size on every activation (see
    // FixedWindow in ContentView.swift).
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var engine = BenchmarkEngine()
    @StateObject private var clock = ClockMonitor()
    @StateObject private var history = HistoryStore()
    private let info = SystemInfo.current

    var body: some Scene {
        WindowGroup("PYPrime") {
            ContentView(engine: engine, clock: clock, history: history, info: info)
        }
        // Fixed 892×620 window: .contentSize plus the NSWindow clamps in
        // WindowStyler (no .resizable style, min/max = content size).
        .windowResizability(.contentSize)
    }
}
