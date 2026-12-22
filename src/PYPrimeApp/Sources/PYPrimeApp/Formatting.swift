import Foundation

func formatBytes(_ bytes: Int) -> String {
    if bytes < 1024 { return "\(bytes) B" }
    if bytes < 1024 * 1024 { return String(format: "%.1f KB", Double(bytes) / 1024) }
    if bytes < 1024 * 1024 * 1024 { return String(format: "%.1f MB", Double(bytes) / 1024 / 1024) }
    return String(format: "%.2f GB", Double(bytes) / 1024 / 1024 / 1024)
}

private let numberFormatter: NumberFormatter = {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    return f
}()

func formatNumber(_ value: UInt64) -> String {
    numberFormatter.string(from: NSNumber(value: value)) ?? String(value)
}
