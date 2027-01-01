import Foundation
import HistoryKit

// Prime a separate process's index, then keep it alive across the test's rewrite.
func writeAfterRewrite() throws {
    let args = CommandLine.arguments
    guard args.count == 4 else { exit(2) }
    let history = NoticeHistory(url: URL(fileURLWithPath: args[1]))
    let ready = URL(fileURLWithPath: args[2])
    let go = args[3]
    let deleted = NoticeHistory.id(from: "deleted")
    guard history.loadNow().entries.contains(where: { $0.id == deleted }) else { exit(3) }
    try Data().write(to: ready)
    let limit = Date().addingTimeInterval(10)
    while !FileManager.default.fileExists(atPath: go) {
        guard Date() < limit else { exit(4) }
        Thread.sleep(forTimeInterval: 0.01)
    }
    history.stepNow(deleted, NoticeStep(what: .acted, who: .you, code: "copied"))
    for i in 0..<30 {
        history.beginNow(NoticeEntry(id: NoticeHistory.id(from: "child-\(i)"), kind: "test", title: "Child \(i)",
                                     steps: [NoticeStep(what: .shown, who: .app)]))
    }
    let shared = NoticeEntry(id: NoticeHistory.id(from: "shared"), kind: "test", title: "Shared")
    history.presentNow(shared)
}

try writeAfterRewrite()
