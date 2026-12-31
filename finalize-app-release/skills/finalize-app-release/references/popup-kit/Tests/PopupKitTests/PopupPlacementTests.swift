import AppKit
import XCTest
@testable import PopupKit

final class PopupPlacementTests: XCTestCase {
    @MainActor
    func testResizeAndRestyleKeepTheVisibleAnchorAndRoom() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        try fixture.drag(.card, dx: 72, dy: -89)
        let moved = fixture.panel.frame
        let anchorX = moved.minX + Fixture.card.leftInset
        let anchorY = moved.maxY
        let restyled = PopupMove.Card(width: 380, leftInset: 8, topInset: 16)
        let defaultFrame = NSRect(x: Fixture.origin.x, y: Fixture.origin.y, width: 410, height: 510)

        let frame = fixture.move.placed(defaultFrame, card: restyled)
        fixture.move.setFrame(frame, on: fixture.panel)
        XCTAssertEqual(fixture.panel.frame.size, defaultFrame.size)
        XCTAssertEqual(fixture.panel.frame.minX + restyled.leftInset, anchorX)
        XCTAssertEqual(fixture.panel.frame.maxY - restyled.topInset, anchorY)
        XCTAssertEqual(fixture.move.roomBelow(123, card: restyled, bottomMargin: 12), anchorY - Fixture.display.visibleFrame.minY - 12)
    }

    @MainActor
    func testClampUsesTheVisibleTopStripAndNotTheShadowOrWindowHeight() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let visible = Fixture.display.visibleFrame
        try fixture.drag(.card, dx: -3_000, dy: -4_000)
        let left = fixture.panel.frame

        XCTAssertEqual(left.minX + Fixture.card.leftInset + Fixture.card.width, visible.minX + 48)
        XCTAssertEqual(left.maxY, visible.minY + 24)
        XCTAssertLessThan(left.minY, visible.minY)
        XCTAssertEqual(fixture.move.roomBelow(123, card: Fixture.card), 24)

        let restyled = PopupMove.Card(width: 380, leftInset: 8, topInset: 16)
        let frame = fixture.move.placed(left.insetBy(dx: 0, dy: -40), card: restyled)
        XCTAssertEqual(frame.minX + restyled.leftInset + restyled.width, visible.minX + 48)
        XCTAssertEqual(frame.maxY - restyled.topInset, visible.minY + 24)
    }

    @MainActor
    func testSecondDisplayAndRemovalRestoreAppDefault() async throws {
        let first = Fixture.display
        let secondFrame = first.frame.offsetBy(dx: first.frame.width, dy: 0)
        let second = PopupMove.Display(id: 2, frame: secondFrame, visibleFrame: secondFrame.insetBy(dx: 0, dy: 40))
        var displays = [first, second]
        let move = PopupMove(displays: { displays })
        let fixture = Fixture(move: move)
        defer { fixture.close() }
        let defaultFrame = fixture.panel.frame

        try fixture.drag(.card, dx: 3_500)
        XCTAssertTrue(move.hasPlacement)
        XCTAssertTrue(fixture.panel.frame.intersects(second.frame))
        XCTAssertEqual(move.placed(defaultFrame, card: Fixture.card), fixture.panel.frame)
        displays = [first]
        XCTAssertEqual(move.placed(defaultFrame, card: Fixture.card), defaultFrame)
        XCTAssertEqual(move.roomBelow(321, card: Fixture.card), 321)
        XCTAssertFalse(move.hasPlacement)
        displays = [first, second]
        XCTAssertEqual(move.placed(defaultFrame, card: Fixture.card), defaultFrame)
    }

    @MainActor
    func testWindowReplacementKeepsPlacementAndStackEntriesStayIndependent() async throws {
        let first = Fixture()
        let stacked = Fixture(origin: Fixture.origin.offset(dx: 0, dy: -380))
        defer { stacked.close() }
        let original = first.panel.frame
        let other = stacked.panel.frame

        try first.drag(.card, dx: -130, dy: -100)
        let dragged = first.panel.frame
        first.close()
        let replacement = Fixture(move: first.move)
        defer { replacement.close() }

        let larger = original.insetBy(dx: 0, dy: -45)
        let replacementFrame = first.move.placed(larger, card: Fixture.card)
        first.move.setFrame(replacementFrame, on: replacement.panel)
        XCTAssertEqual(replacement.panel.frame.minX, dragged.minX)
        XCTAssertEqual(replacement.panel.frame.maxY, dragged.maxY)
        XCTAssertEqual(replacement.panel.frame.height, larger.height)
        XCTAssertEqual(stacked.panel.frame, other)
        XCTAssertEqual(stacked.move.placed(other, card: Fixture.card), other)
        XCTAssertEqual(PopupMove().placed(original, card: Fixture.card), original)

        try replacement.drag(.card, dx: 12, dy: -8)
        XCTAssertEqual(replacement.panel.frame, replacementFrame.offsetBy(dx: 12, dy: -8))
    }
}
