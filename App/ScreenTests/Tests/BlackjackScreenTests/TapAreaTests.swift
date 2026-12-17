import SwiftUI
import XCTest

@testable import BlackjackScreen

/// Words are Parlor's buttons, so their touch areas have to be bigger than they are.
final class TapAreaTests: XCTestCase {
    /// Caption, body and title text, at the default text size.
    private let words = [
        CGRect(x: 0, y: 0, width: 57, height: 17),
        CGRect(x: 0, y: 0, width: 20, height: 22),
        CGRect(x: 0, y: 0, width: 52, height: 29),
    ]

    func testEveryWordGetsAFingertipSizedArea() {
        for word in words {
            for reach in [TapReach.even, .up, .down] {
                let area = TapArea(reach: reach).path(in: word).boundingRect
                XCTAssertGreaterThanOrEqual(area.width, 44 - 0.01)
                XCTAssertGreaterThanOrEqual(area.height, 44 - 0.01)
                XCTAssertTrue(area.insetBy(dx: -0.01, dy: -0.01).contains(word))
            }
        }
    }

    func testStackedRowsDoNotOverlap() {
        for upper in words.dropFirst() {
            for lower in words.dropFirst() {
                let below = lower.offsetBy(dx: 0, dy: upper.maxY + 16)
                let top = TapArea(reach: .up).path(in: upper).boundingRect
                let bottom = TapArea(reach: .down).path(in: below).boundingRect
                XCTAssertLessThanOrEqual(top.maxY, bottom.minY + 0.01)
            }
        }
    }

    func testAWordThatIsAlreadyBigIsLeftAlone() {
        let big = CGRect(x: 10, y: 10, width: 120, height: 60)
        XCTAssertEqual(TapArea(reach: .up).path(in: big).boundingRect, big)
    }
}
