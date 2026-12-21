import Foundation

/// Learns your vocabulary by itself, so there is nothing to maintain. Everything stays on this Mac.
///  - harvest: names of apps and project folders on this Mac become recognition hints
///  - usage: words you actually dictate are ranked higher next time
///  - struggle: words the recogniser was unsure about, kept as a practice list
final class AutoLearn {
    static let shared = AutoLearn()

    private struct Stored: Codable {
        var usage: [String: Int] = [:]
        var struggle: [String: Int] = [:]
    }

    private let folder: URL
    private var storeURL: URL { folder.appendingPathComponent("learned.json") }
    var struggleReportURL: URL { folder.appendingPathComponent("struggle-words.txt") }

    /// Names found on this Mac. Used only as recognition hints, never to rewrite your text.
    private(set) var harvested: [String] = []
    private var usage: [String: Int] = [:]
    private var struggle: [String: Int] = [:]
    private var saveWork: DispatchWorkItem?

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("WaoAo", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: storeURL),
           let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            usage = stored.usage
            struggle = stored.struggle
        }
    }

    var summary: String {
        "Learned so far: \(harvested.count) names from this Mac, \(usage.count) words you use"
    }

    var learnFromMacEnabled: Bool {
        (UserDefaults.standard.object(forKey: "learnFromMac") as? Bool) ?? true
    }

    func usageCount(of term: String) -> Int { usage[term.lowercased()] ?? 0 }

    // MARK: Names on this Mac

    func refreshHarvest() {
        guard learnFromMacEnabled else {
            harvested = []
            Vocabulary.shared.reload()
            return
        }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let fm = FileManager.default
            func list(_ path: String) -> [String] { (try? fm.contentsOfDirectory(atPath: path)) ?? [] }
            let home = NSHomeDirectory()
            var names: [String] = []

            for dir in ["/Applications", home + "/Applications"] {
                for item in list(dir) where item.hasSuffix(".app") { names.append(String(item.dropLast(4))) }
            }
            let goRoot = home + "/go/src/github.com"
            for org in list(goRoot) where !org.hasPrefix(".") {
                names.append(org)
                for repo in list(goRoot + "/" + org) where !repo.hasPrefix(".") { names.append(repo) }
            }
            for item in list(home + "/CascadeProjects") where !item.hasPrefix(".") { names.append(item) }
            for pkg in list("/opt/homebrew/Cellar") where !pkg.hasPrefix(".") { names.append(pkg) }

            var seen = Set<String>()
            var tidy: [String] = []
            for raw in names {
                let name = raw.trimmingCharacters(in: .whitespaces)
                guard name.count >= 3, name.count <= 30, name.rangeOfCharacter(from: .letters) != nil else { continue }
                if seen.insert(name.lowercased()).inserted { tidy.append(name) }
            }
            let result = tidy
            DispatchQueue.main.async {
                self?.harvested = result
                Vocabulary.shared.reload()
            }
        }
    }

    // MARK: Learning from what you say

    /// Count the known words you just dictated, so frequent ones get priority.
    func recordUsage(of text: String) {
        let known = Vocabulary.shared.knownWords
        var changed = false
        for token in text.components(separatedBy: CharacterSet.alphanumerics.inverted) where !token.isEmpty {
            let key = token.lowercased()
            if known.contains(key) { usage[key, default: 0] += 1; changed = true }
        }
        if changed { scheduleSave() }
    }

    /// Remember words the recogniser was unsure about (a hint that pronunciation may need work).
    func recordConfidence(_ items: [(String, Float)]) {
        var changed = false
        for (word, confidence) in items where confidence > 0 && confidence < 0.45 {
            let clean = word.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
            guard clean.count >= 3 else { continue }
            struggle[clean, default: 0] += 1
            changed = true
        }
        if changed { scheduleSave(); writeStruggleReport() }
    }

    func ensureStruggleReport() {
        if !FileManager.default.fileExists(atPath: struggleReportURL.path) { writeStruggleReport() }
    }

    private func writeStruggleReport() {
        let top = struggle.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(40)
        var text = "# Words WaoAo was unsure it heard correctly, most often first.\n"
        text += "# Try saying these slowly and clearly. This file updates by itself.\n\n"
        if top.isEmpty { text += "(nothing yet: keep dictating and it will fill in)\n" }
        for (word, count) in top { text += "\(word)   (\(count)x)\n" }
        try? text.write(to: struggleReportURL, atomically: true, encoding: .utf8)
    }

    // MARK: Saving

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.save() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    private func save() {
        let stored = Stored(usage: usage, struggle: struggle)
        if let data = try? JSONEncoder().encode(stored) { try? data.write(to: storeURL, options: .atomic) }
    }
}
