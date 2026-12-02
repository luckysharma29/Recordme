import XCTest
@testable import RecordmeCore

final class AutoExportTests: XCTestCase {
    func test_REQ_EXP_004_namesAreStableAndTagged() {
        let id = UUID(uuidString: "A1B2C3D4-0000-0000-0000-000000000000")!
        let r = Recording(id: id, title: "Weekly sync: Q4/Budget", startedAt: Date(timeIntervalSince1970: 1_796_220_300), source: .teams)
        let utc = TimeZone(identifier: "UTC")!
        let name = AutoExportNaming.fileName(for: r, format: .markdown, timeZone: utc)
        XCTAssertEqual(name, "2026-12-02 1405 Weekly sync- Q4-Budget [a1b2c3d4].md")
        XCTAssertEqual(AutoExportNaming.audioFileName(for: r, timeZone: utc), "2026-12-02 1405 Weekly sync- Q4-Budget [a1b2c3d4].m4a")
        XCTAssertTrue(AutoExportNaming.isExport(of: id, fileName: name))
        XCTAssertTrue(AutoExportNaming.isExport(of: id, fileName: "2026-12-01 0900 Old title [a1b2c3d4].srt"))
        XCTAssertFalse(AutoExportNaming.isExport(of: UUID(), fileName: name))
    }

    func test_sanitize() {
        XCTAssertEqual(AutoExportNaming.sanitize("  ..  "), "Recording")
        XCTAssertEqual(AutoExportNaming.sanitize("a*b?c#d"), "a-b-c-d")
        XCTAssertEqual(AutoExportNaming.sanitize(String(repeating: "x", count: 200)).count, 80)
    }
}
