import Foundation
import Testing
@testable import SnapmarkCore

@Suite struct CaptureHistoryTests {
    private func tempHistory(limit: Int) -> CaptureHistory {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("snapmark-history-\(UUID().uuidString)")
        return CaptureHistory(folder: dir, limit: limit)
    }

    @Test func newestFirstAndPrunedToLimit() throws {
        let h = tempHistory(limit: 3)
        defer { h.clear() }
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<5 {
            try h.add(Data([UInt8(i)]), date: base.addingTimeInterval(Double(i)))
        }
        let entries = h.entries()
        #expect(entries.count == 3)
        let first = try Data(contentsOf: entries[0])
        let last = try Data(contentsOf: entries[2])
        #expect(first == Data([4]))
        #expect(last == Data([2]))
        #expect(CaptureHistory.date(of: entries[0]) == base.addingTimeInterval(4))
    }

    @Test func sameMomentKeepsBothNewestFirst() throws {
        let h = tempHistory(limit: 5)
        defer { h.clear() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try h.add(Data([1]), date: now)
        try h.add(Data([2]), date: now)
        let entries = h.entries()
        #expect(entries.count == 2)
        let newest = try Data(contentsOf: entries[0])
        #expect(newest == Data([2]))
    }

    @Test func clearRemovesEverything() throws {
        let h = tempHistory(limit: 5)
        try h.add(Data([1]))
        h.clear()
        #expect(h.entries().isEmpty)
    }
}
