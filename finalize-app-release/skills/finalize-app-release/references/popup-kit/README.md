# PopupKit 1.0.0

Copy [PopupMove.swift](Sources/PopupKit/PopupMove.swift) into the app target byte for byte. The source uses AppKit and supports macOS 14 onward. The package's PadinaDesignSystem dependency supplies the real SwiftUI notice used in tests.

## Single panel

1. Create one `PopupMove` for the lifetime of the visible notice. Use `PopupMovePanel` as the panel's base class, or call the mover from the panel's existing event override.
2. Keep the app's non-activating style mask and first-mouse hosting view. Install the host, set `panel.popupMove = move` and attach the mover before ordering the panel. Disable any other drag handler on the card.
3. Describe the drawn card's top edge in window coordinates measured down and right from the window's top left. A regular `PDNoticeView` starts at `leftInset: style.inset`, `topInset: 0`, and has `width: PDNoticeStyle.width`. For a full-width borderless panel, use `Card(width: size.width)`. Read the current style inside the attachment closure when the style can change.
4. Include `move.isDragging` in the condition that holds the hide timer. For timers that cancel and reschedule on transitions, call the same update from `onDragChange`. Keep separate flags for card hover, menu hover, and dragging so ending a drag releases its own hold. Detach before closing and discard the mover when the notice is done.

```swift
let move = PopupMove()
panel.popupMove = move
move.attach(to: panel, card: { _ in
    PopupMove.Card(width: PDNoticeStyle.width, leftInset: style.inset)
}, onDragChange: { _ in updateHideTimer() })
```

A direct `NSPanel` subclass can keep its own `popupMove` property and event guard. Call this after that guard:

```swift
override func sendEvent(_ event: NSEvent) {
    popupMove.sendEvent(event, in: self) { super.sendEvent($0) }
}
```

## Panel with recomputed frames

Keep the current default layout calculation, including the normal column, safe area and menu-bar attachment. Compute the fallback room from its screen, then pass it through the mover before measuring rows. The bottom margin applies to dragged placement. Include the margin in the fallback as usual.

```swift
let room = move.roomBelow(defaultRoom, card: card, bottomMargin: margin)
let proposed = defaultFrame(for: measureRows(room: room))
let frame = move.placed(proposed, card: card)
move.setFrame(frame, on: panel)
```

Pass the new card geometry when the shape changes. The mover keeps the visible top-left anchor, then clamps a strip of that edge to the selected display. The strip can be as small as 48 points wide and 24 points deep. Layout code can use `hasPlacement` to distinguish a user position from its default slot, including whether to draw an Island attached to the menu bar.

For existing frame animations, call `move.setFrame(frame, on: panel, animated: true)` in the app's animation group. It applies frame changes immediately during a drag. Re-run layout on `NSApplication.didChangeScreenParametersNotification` with a fresh fallback screen. A removed display invalidates the saved anchor, so the next layout uses the fallback frame and room. For a fixed-size popup, this same route can simply reapply a fresh default frame on display changes.

## Single and block swap

Keep the mover with the logical popup or feed, outside the window. Detach before closing or parking the old panel, attach the replacement, then apply `placed` with the replacement's card geometry before showing it. Skip the entrance slide for an already placed popup. Discard the mover only when the logical popup closes. A parked popup that will return keeps its own mover.

## Stack of panels

Give each independently draggable panel its own mover. Start from the app's existing stack or column layout and apply `placed` to each frame independently. Dragging one changes its anchor. The app continues to choose where new entries appear and which panels get reflowed. Use one mover for a block whose rows share a window.

## Event handling and verification

The panel holds the original mouse-down. Movement greater than four points consumes the press through mouse-up. A click delivers both original events to AppKit in order. The test matrix found that delaying primary mouse events on a host gesture recognizer still let some SwiftUI buttons and menu buttons run after a completed drag, even with recognizer priority adjusted. Delaying delivery at the window keeps SwiftUI out of the drag from the first press.

Run both suites with separate scratch directories:

```sh
swift test --scratch-path "$build_dir/swift5"
swift test --scratch-path "$build_dir/swift6" -Xswiftc -swift-version -Xswiftc 6
```

The fixture uses real notices in an offscreen non-key, non-activating panel. The events go directly to `window.sendEvent` without posting cursor events. The drag hold can be verified this way. WindowServer pointer enter and exit, cursor appearance, physical first mouse with another foreground app, and crossing real display or Space boundaries need a mouse.
