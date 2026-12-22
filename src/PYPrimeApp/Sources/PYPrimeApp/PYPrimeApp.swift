import SwiftUI

@main
struct PYPrimeApp: App {
    @StateObject private var engine = BenchmarkEngine()
    @StateObject private var clock = ClockMonitor()
    @StateObject private var history = HistoryStore()
    private let info = SystemInfo.current

    var body: some Scene {
        WindowGroup("PYPrime") {
            ContentView(engine: engine, clock: clock, history: history, info: info)
        }
        .windowResizability(.contentSize)
    }
}
