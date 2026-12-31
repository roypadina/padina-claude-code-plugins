import AppKit
@testable import PadinaDesignSystem
import SwiftUI
import XCTest
@testable import PopupKit

final class PopupGestureTests: XCTestCase {
    @MainActor
    func testButtonClickFiresOnceThroughFourPoints() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let frame = fixture.panel.frame
        let button = fixture.point(.button)

        try fixture.send(.leftMouseDown, at: button)
        XCTAssertEqual(fixture.clicks, 0)
        try fixture.send(.leftMouseDragged, at: button.offset(dx: 4))
        try fixture.send(.leftMouseUp, at: button.offset(dx: 4))

        XCTAssertEqual(fixture.clicks, 1)
        XCTAssertEqual(fixture.taps, 0)
        XCTAssertEqual(fixture.panel.frame, frame)
        XCTAssertTrue(fixture.dragChanges.isEmpty)
    }

    @MainActor
    func testButtonDragMovesWithoutClickingAndNextClickWorks() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let frame = fixture.panel.frame
        let button = fixture.point(.button)

        try fixture.send(.leftMouseDown, at: button)
        try fixture.send(.leftMouseDragged, at: button.offset(dx: 5))
        XCTAssertEqual(fixture.panel.frame, frame.offsetBy(dx: 5, dy: 0))
        try fixture.send(.leftMouseDragged, at: button.offset(dx: 30, dy: 12))
        try fixture.send(.leftMouseUp, at: button.offset(dx: 30, dy: 12))

        XCTAssertEqual(fixture.panel.frame, frame.offsetBy(dx: 30, dy: 12))
        XCTAssertEqual(fixture.clicks, 0)
        XCTAssertEqual(fixture.taps, 0)
        XCTAssertEqual(fixture.dragChanges, [true, false])
        try fixture.click(.button)
        XCTAssertEqual(fixture.clicks, 1)
        XCTAssertEqual(fixture.taps, 0)
    }

    @MainActor
    func testMouseUpBeyondThresholdConsumesCoalescedDrag() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let frame = fixture.panel.frame
        let start = fixture.point(.button)

        try fixture.send(.leftMouseDown, at: start)
        try fixture.send(.leftMouseUp, at: start.offset(dx: 3, dy: 3))

        XCTAssertEqual(fixture.panel.frame, frame.offsetBy(dx: 3, dy: 3))
        XCTAssertEqual(fixture.dragChanges, [true, false])
        XCTAssertEqual(fixture.clicks, 0)
        XCTAssertEqual(fixture.taps, 0)
    }

    @MainActor
    func testCardDragMovesWithoutTapping() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        try fixture.click(.card)
        XCTAssertEqual(fixture.taps, 1)

        let frame = fixture.panel.frame
        try fixture.drag(.card, dx: -28, dy: -11)

        XCTAssertEqual(fixture.panel.frame, frame.offsetBy(dx: -28, dy: -11))
        XCTAssertEqual(fixture.taps, 1)
        XCTAssertEqual(fixture.clicks, 0)
    }

    @MainActor
    func testMenuButtonOpensMenuAndItsItemRunsAfterDrag() async throws {
        let fixture = Fixture()
        defer { fixture.close() }

        try fixture.drag(.menu, dx: -24, dy: -15)
        XCTAssertEqual(fixture.menus, [])
        try fixture.click(.menu)

        XCTAssertEqual(fixture.menus, [["Tomorrow"]])
        XCTAssertEqual(fixture.menuSelections, 1)
        XCTAssertEqual(fixture.taps, 0)
    }

    @MainActor
    func testDragHoldsHideTimerAndReleasesOnlyItsOwnHold() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let start = fixture.point(.card)
        XCTAssertFalse(fixture.held)

        try fixture.send(.leftMouseDown, at: start)
        XCTAssertFalse(fixture.held)
        fixture.cardHovered = true
        try fixture.send(.leftMouseDragged, at: start.offset(dx: 20))
        fixture.cardHovered = false
        XCTAssertTrue(fixture.held)
        try fixture.send(.leftMouseUp, at: start.offset(dx: 20))
        XCTAssertFalse(fixture.held)

        fixture.cardHovered = true
        try fixture.drag(.card, dx: 20)
        XCTAssertTrue(fixture.held)
        fixture.cardHovered = false
        XCTAssertFalse(fixture.held)
        XCTAssertEqual(fixture.dragChanges, [true, false, true, false])
    }

    @MainActor
    func testDragInterruptsFrameAnimationAndResizeDoesNotAnimateDuringDrag() async throws {
        let fixture = Fixture()
        defer { fixture.close() }

        let original = fixture.panel.frame
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            fixture.move.setFrame(original.offsetBy(dx: 220, dy: 0), on: fixture.panel, animated: true)
        }, completionHandler: nil)
        try await Task.sleep(for: .milliseconds(30))
        let start = fixture.point(.card)
        let frameAtPress = fixture.panel.frame
        XCTAssertLessThan(frameAtPress.minX, original.minX + 220)

        try fixture.send(.leftMouseDown, at: start)
        try fixture.send(.leftMouseDragged, at: start.offset(dx: 30))
        let dragged = frameAtPress.offsetBy(dx: 30, dy: 0)
        XCTAssertEqual(fixture.panel.frame, dragged)
        let taller = dragged.insetBy(dx: 0, dy: -20).offsetBy(dx: 0, dy: -20)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            fixture.move.setFrame(taller, on: fixture.panel, animated: true)
        }, completionHandler: nil)
        XCTAssertEqual(fixture.panel.frame, taller)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(fixture.panel.frame, taller)
        try fixture.send(.leftMouseUp, at: start.offset(dx: 30))
    }
}

@MainActor
final class Fixture {
    final class Panel: PopupMovePanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    enum Spot {
        case button, card, menu

        // The action-row and header centers in the 0.1.9 Island fixture.
        var fromTopLeft: NSPoint {
            switch self {
            case .button: NSPoint(x: 115, y: 107)
            case .card: NSPoint(x: 220, y: 20)
            case .menu: NSPoint(x: 179, y: 107)
            }
        }
    }

    static let card = PopupMove.Card(width: PDNoticeStyle.width, leftInset: PDNoticeStyle.island.inset)
    let panel: Panel
    let move: PopupMove
    let floats = PDFloatPanels()
    var clicks = 0
    var taps = 0
    var cardHovered = false
    var menus: [[String]] = []
    var menuSelections = 0
    var dragChanges: [Bool] = []
    var held: Bool { cardHovered || move.isDragging }
    private var eventNumber = 0

    static var origin: NSPoint {
        NSPoint(x: (NSScreen.screens.map(\.frame.maxX).max() ?? 0) + 2_000, y: 2_000)
    }

    static var display: PopupMove.Display {
        let frame = NSRect(x: origin.x - 1_000, y: origin.y - 1_000, width: 4_000, height: 4_000)
        return PopupMove.Display(id: 1, frame: frame, visibleFrame: frame)
    }

    init(move: PopupMove? = nil, origin: NSPoint? = nil) {
        _ = NSApplication.shared
        self.move = move ?? PopupMove(displays: { [Fixture.display] })
        let rect = NSRect(origin: origin ?? Self.origin, size: PDNoticeStyle.island.windowSize)
        panel = Panel(contentRect: rect, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hidesOnDeactivate = false

        var content = PDNotice("Update available", role: .news, symbol: "bell")
        content.primary = PDNoticeAction("Open", prominent: true, tip: "") { [weak self] in self?.clicks += 1 }
        content.actions = [PDNoticeAction("Later", tip: "", menu: [
            PDMenuItem("Tomorrow") { [weak self] in self?.menuSelections += 1 }
        ])]
        let root = PDNoticeView(content, style: .island,
                                onTap: { [weak self] in self?.taps += 1 },
                                onDismiss: {},
                                onHover: { [weak self] in self?.cardHovered = $0 })
            .environment(\.pdFloats, floats.floats)
        let host = PDFirstMouseHostingView(rootView: root)
        host.sizingOptions = []
        panel.contentView = host
        panel.popupMove = self.move
        self.move.attach(to: panel, card: { _ in Self.card }) { [weak self] in self?.dragChanges.append($0) }

        // The real menu button reaches PDFloatPanels. Capture its NSMenu without opening a child on a real display.
        floats.event = {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                             context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)
        }
        floats.popUp = { [weak self] menu, _ in
            self?.menus.append(menu.items.map(\.title))
            menu.performActionForItem(at: 0)
        }
        panel.setFrame(rect, display: false)
        guard NSScreen.screens.allSatisfy({ !$0.frame.intersects(panel.frame) }) else {
            XCTFail("Fixture must stay offscreen")
            return
        }
        panel.orderFrontRegardless()
        floats.attach(panel)
        host.layoutSubtreeIfNeeded()
        validatePanel()
    }

    func close() {
        move.detach()
        floats.detach(panel)
        panel.contentView = nil
        panel.close()
    }

    func point(_ spot: Spot) -> NSPoint {
        let point = spot.fromTopLeft
        return NSPoint(x: panel.frame.minX + point.x, y: panel.frame.maxY - point.y)
    }

    func click(_ spot: Spot) throws {
        let point = point(spot)
        try send(.leftMouseDown, at: point)
        try send(.leftMouseUp, at: point)
    }

    func drag(_ spot: Spot, dx: CGFloat, dy: CGFloat = 0) throws {
        let point = point(spot)
        let end = point.offset(dx: dx, dy: dy)
        try send(.leftMouseDown, at: point)
        try send(.leftMouseDragged, at: end)
        try send(.leftMouseUp, at: end)
    }

    func send(_ type: NSEvent.EventType, at screenPoint: NSPoint) throws {
        eventNumber += 1
        let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: panel.convertPoint(fromScreen: screenPoint),
                                                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: panel.windowNumber, context: nil, eventNumber: eventNumber,
                                                    clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
        panel.sendEvent(event)
        validatePanel()
    }

    private func validatePanel() {
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertFalse(panel.isKeyWindow)
        XCTAssertTrue(NSScreen.screens.allSatisfy { !$0.frame.intersects(panel.frame) })
    }
}

extension NSPoint {
    func offset(dx: CGFloat, dy: CGFloat = 0) -> NSPoint {
        NSPoint(x: x + dx, y: y + dy)
    }
}
