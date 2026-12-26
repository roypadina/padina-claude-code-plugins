// GuideKit template — copy once into the app target as GuideContent.swift; from then on the app owns it.
import PadinaDesignSystem
import SwiftUI

/// The app's side of the guide kit (GuideState.swift + GuideWindow.swift are vendored and identical everywhere): the
/// adapter, the pages and their pictures. A change users can see updates this file in the same change: a `news` page
/// stamped NEXT (or, for a feature that has one, an updated stamp of NEXT plus a changed line), every `tour` page
/// that describes it, and the CHANGELOG.
@MainActor
enum GuideApp {
    static let name = "Example"
    /// The shared look with the app's accent (the app's own `PDTheme`): the guide window's colours.
    static let theme = PDTheme()
    /// The app's site page, else its GitHub releases.
    static let releaseNotes = URL(string: "https://github.com/OWNER/REPO/releases")!
    /// Marketing version (CFBundleShortVersionString).
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    /// Other windows the guide waits for: Welcome, the support card, a modal sheet, a hotkey being recorded.
    static var isBusy: Bool { false }
    /// How the app shows an accessory window (LSUIElement apps: activate + order front).
    static func present(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// A release with Added/Changed entries that deliberately gets no What's New page: set to that version.
    static let reviewedFor = "1.0.0"

    static let tour: [GuidePage] = [
        GuidePage(tour: "menu-bar", introduced: "1.0.0",
                  title: "Example lives in the menu bar",
                  text: "Click its icon to see everything it does. Help › Example Guide opens this guide again.",
                  picture: "The menu bar with the app's icon and its menu.", art: .menuBar)
    ]

    /// What's New pages, one per feature worth showing after an update. The adoption release starts with the
    /// standard page that points existing users at the tour.
    static let news: [GuidePage] = [
        GuidePage(news: "guide", introduced: "1.0.0",
                  title: "New: the Example Guide",
                  text: "A short guide walks through what Example does. Open it any time from Help › Example Guide.",
                  picture: "The first page of the Example Guide.", art: .menuBar, guide: "menu-bar")
    ]
}

/// One picture per page; a What's New page adds its case here and its view in `GuidePicture`.
enum GuideArt: CaseIterable { case menuBar }

/// One page's picture: the app's own views with made-up, fixed data (stable renders), inert, fits 512 × 250.
struct GuidePicture: View {
    let art: GuideArt

    var body: some View {
        switch art {
        case .menuBar:
            Label("Example", systemImage: "menubar.rectangle")
                .font(.title2)
                .padding()
                .background(.bar, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
