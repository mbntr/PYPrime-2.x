import Foundation

/// One sieve step inside a saved run (cumulative seconds).
struct SavedStep: Codable {
    let step: Int
    let elapsed: Double
}

/// One run inside a saved session.
struct SavedRun: Codable, Identifiable {
    let id: UUID
    let run: Int
    let valid: Bool
    let prime: UInt64
    let seconds: Double
    let steps: [SavedStep]

    init(run: Int, valid: Bool, prime: UInt64, seconds: Double, steps: [SavedStep]) {
        self.id = UUID()
        self.run = run
        self.valid = valid
        self.prime = prime
        self.seconds = seconds
        self.steps = steps
    }
}

/// A complete benchmark session, persisted to disk.
struct SavedSession: Codable, Identifiable {
    let id: UUID
    let date: Date
    let chip: String
    let macOS: String
    let sizeID: String
    let limit: UInt64
    let runCount: Int
    let validCount: Int
    let best: Double
    let mean: Double
    let stdDev: Double
    let runs: [SavedRun]

    init(date: Date, chip: String, macOS: String, sizeID: String, limit: UInt64,
         runCount: Int, validCount: Int, best: Double, mean: Double, stdDev: Double,
         runs: [SavedRun]) {
        self.id = UUID()
        self.date = date
        self.chip = chip
        self.macOS = macOS
        self.sizeID = sizeID
        self.limit = limit
        self.runCount = runCount
        self.validCount = validCount
        self.best = best
        self.mean = mean
        self.stdDev = stdDev
        self.runs = runs
    }
}

/// Loads/saves benchmark sessions from ~/Library/Application Support/PYPrime.
final class HistoryStore: ObservableObject {
    @Published private(set) var sessions: [SavedSession] = []

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory,
                                           in: .userDomainMask)[0]
            .appendingPathComponent("PYPrime", isDirectory: true)
        return dir.appendingPathComponent("history.json")
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let decoded = try? Self.decoder.decode([SavedSession].self, from: data)
        else { return }
        sessions = decoded
    }

    func add(_ session: SavedSession) {
        sessions.insert(session, at: 0)
        persist()
    }

    func delete(_ session: SavedSession) {
        sessions.removeAll { $0.id == session.id }
        persist()
    }

    func clearAll() {
        sessions = []
        persist()
    }

    private func persist() {
        let dir = Self.fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? Self.encoder.encode(sessions) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }
}
