// The founder report flow (internal builds only, see FounderReporter): a note, then the share sheet with one zip.
// Saved under Documents/playtest-reports/<id>/ (report.json, screen.png, ride-end.png, README.txt) and zipped beside it
// as <id>.zip. The newest 30 are kept. Nothing is uploaded: the share sheet is the only way out, and Jack picks where.
import UIKit
import SurfCore

enum FounderReportSheet {
    static var folder: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("playtest-reports", isDirectory: true)
    }
    static let keep = 30

    /// Asks for a note and shares the report. `screen` is a PNG of the screen when the report was asked for.
    /// `done` runs when the flow closes (shared, saved or cancelled), so the game can resume.
    static func present(from vc: UIViewController, reporter: FounderReporter, screen: Data?, done: @escaping () -> Void) {
        guard let cur = reporter.current() else {
            let a = UIAlertController(title: "Report a problem", message: "No ride yet. Surf a wave, then shake the phone on the results screen (or mid-ride).", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .cancel) { _ in done() })
            vc.present(a, animated: true)
            return
        }
        let report = cur.report, ridePicture = cur.ridePicture
        let seconds = String(format: "%.1f", Double(report.end.ticks) / 60)
        let what = report.end.finished ? "\(report.end.outcome) after \(seconds) s" : "ride in progress, \(seconds) s in"
        let a = UIAlertController(title: "Report a problem",
                                  message: "This ride: \(what), \(report.ride.boardClass), \(report.ride.stance) \(report.ride.side), wave \(report.ride.wave.heightMm / 305) ft.\nWhat went wrong?",
                                  preferredStyle: .alert)
        a.addTextField { t in
            t.placeholder = "e.g. wiped out at the top turn, I was nowhere near the lip"
            t.autocapitalizationType = .sentences
            t.accessibilityIdentifier = "founderReportNote"
        }
        a.addAction(UIAlertAction(title: "Share report", style: .default) { _ in
            let note = a.textFields?.first?.text ?? ""
            guard let zip = save(report, note: note, screen: screen, ridePicture: ridePicture) else { done(); return }
            let share = UIActivityViewController(activityItems: [zip], applicationActivities: nil)
            share.popoverPresentationController?.sourceView = vc.view
            share.popoverPresentationController?.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 1, height: 1)
            share.completionWithItemsHandler = { _, _, _, _ in done() }
            vc.present(share, animated: true)
        })
        a.addAction(UIAlertAction(title: "Save on phone only", style: .default) { _ in
            _ = save(report, note: a.textFields?.first?.text ?? "", screen: screen, ridePicture: ridePicture)
            done()
        })
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in done() })
        vc.present(a, animated: true)
    }

    /// Writes the report folder and its zip; returns the zip (or the folder, if zipping failed).
    @discardableResult
    static func save(_ report0: PlaytestReport, note: String, screen: Data?, ridePicture: Data?) -> URL? {
        guard let root = folder else { return nil }
        var report = report0
        report.note = note
        let dir = root.appendingPathComponent(report.id, isDirectory: true)
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            var pictures: [String] = []
            if let s = screen { try s.write(to: dir.appendingPathComponent("screen.png")); pictures.append("screen.png") }
            if let p = ridePicture { try p.write(to: dir.appendingPathComponent("ride-end.png")); pictures.append("ride-end.png") }
            report.pictures = pictures
            try report.encoded(pretty: false).write(to: dir.appendingPathComponent("report.json"), options: .atomic)
            let seed = report.ride.wave.seed.map { String($0) } ?? "-"
            let wipe = report.end.wipeout ?? "none", said = note.isEmpty ? "(none)" : note
            let readme = """
            SURF.EXE playtest report \(report.id)
            Build \(report.build.version) (\(report.build.build)), commit \(report.build.commit), \(report.build.configuration)
            Rules \(report.rules.stamp), data \(report.rules.dataHash)
            Ride: \(report.end.outcome), \(report.end.ticks) ticks, score \(report.end.scoreMilli), wipeout \(wipe)
            Board \(report.ride.boardClass), \(report.ride.stance) \(report.ride.direction) (\(report.ride.side)), wave \(report.ride.waveSource) seed \(seed)
            Note: \(said)

            For the team: tools/founder-report/README.md (summary, regression fixture, capture tape).
            """
            try readme.write(to: dir.appendingPathComponent("README.txt"), atomically: true, encoding: .utf8)
        } catch {
            return nil
        }
        prune(root)
        return zip(dir) ?? dir
    }

    /// Zips a folder with the system's own archiver (a coordinated read "for uploading" hands back a zip).
    static func zip(_ dir: URL) -> URL? {
        var out: URL?
        var err: NSError?
        NSFileCoordinator().coordinate(readingItemAt: dir, options: [.forUploading], error: &err) { tmp in
            let dest = dir.deletingLastPathComponent().appendingPathComponent("surfexe-report-\(dir.lastPathComponent).zip")
            try? FileManager.default.removeItem(at: dest)
            if (try? FileManager.default.copyItem(at: tmp, to: dest)) != nil { out = dest }
        }
        return err == nil ? out : nil
    }

    /// Keeps the newest `keep` reports (folders and zips).
    static func prune(_ root: URL) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        let folders = items.filter { $0.hasDirectoryPath }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in folders.dropFirst(keep) {
            try? fm.removeItem(at: old)
            try? fm.removeItem(at: root.appendingPathComponent("surfexe-report-\(old.lastPathComponent).zip"))
        }
    }
}
