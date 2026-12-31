import AppKit
import PadinaDesignSystem
import SwiftUI
import XCTest
@testable import UpdateKit

@MainActor
final class UpdateRenderTests: XCTestCase {
    func testOffscreenRenders() throws {
        guard let folder = ProcessInfo.processInfo.environment["RENDER_KIT"] else { return }
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let originalName = PDApp.name
        let originalIcon = PDApp.icon
        PDApp.name = "Harbor"
        PDApp.icon = NSImage(systemSymbolName: "sailboat.fill", accessibilityDescription: nil)
        defer { PDApp.name = originalName; PDApp.icon = originalIcon }
        for (look, appearance, scheme) in [("light", NSAppearance.Name.aqua, ColorScheme.light),
                                           ("dark", .darkAqua, .dark)] {
            for (count, automatic) in [(1, false), (7, false), (3, true)] {
                let card = makeUpdateCard(name: "Harbor", icon: nil, version: "2.7.0", count: count, automaticInstall: automatic,
                                          showWhatsNew: {}, openReleaseNotes: {}, snooze: { _ in })
                let view = PDNoticeView(card, style: .island, onDismiss: {})
                try capture(view, width: PDNoticeStyle.island.windowSize.width, height: 156,
                            appearance: appearance, scheme: scheme,
                            to: directory.appendingPathComponent("popup-\(count)-\(look).png"))
            }

            let settings: [(String, Bool, UpdateChoice, Bool, String?)] = [
                ("ready", true, .rightAway, false, "2.7.0"), ("weekly", true, .weekly, false, nil),
                ("never-ready", true, .never, true, "2.7.0"), ("checks-off", false, .rightAway, false, nil)
            ]
            for (label, checks, choice, automatic, version) in settings {
                let view = UpdateSettingsRows(checks: .constant(checks), choice: .constant(choice), automaticInstall: automatic,
                                              version: version, canCheck: true, showWhatsNew: {}, openReleaseNotes: {}, check: {})
                    .padding(20)
                try capture(view, width: 520, height: nil, appearance: appearance, scheme: scheme,
                            to: directory.appendingPathComponent("settings-\(label)-\(look).png"))
            }
            let text = try XCTUnwrap(UpdateNotice.releaseNotes("""
            ## [2.7.0] - 2026-12-31
            ### Added
            - **Pop-ups move.** Drag one to where you want it.
            ### Fixed
            - A pop-up no longer covers the menu bar.

            ## [2.6.0] - 2026-12-20
            ### Added
            - **Snooze.** Send a pop-up away for 10 minutes, an hour or until tomorrow.

            ## [2.5.1] - 2026-12-12
            ### Fixed
            - The panel opens on the display you are working on.
            """, newerThan: "2.5.0", upTo: "2.7.0"))
            try capture(Text(AttributedString(text)).foregroundStyle(.primary).padding(16), width: 520, height: nil,
                        appearance: appearance, scheme: scheme, to: directory.appendingPathComponent("notes-\(look).png"))
        }
    }

    private func capture(_ view: some View, width: CGFloat, height: CGFloat?, appearance: NSAppearance.Name,
                         scheme: ColorScheme, to url: URL) throws {
        let theme = PDTheme()
        let host = NSHostingView(rootView: view.frame(width: width, height: height, alignment: .top)
            .environment(\.colorScheme, scheme).environment(\.controlActiveState, .key).background(theme.window))
        let window = NSWindow(contentRect: NSRect(x: -16_000, y: -16_000, width: width, height: height ?? 200),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        window.setContentSize(NSSize(width: width, height: height ?? ceil(host.fittingSize.height)))
        host.layoutSubtreeIfNeeded()
        let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        try XCTUnwrap(image.representation(using: .png, properties: [:])).write(to: url)
        window.close()
    }
}
