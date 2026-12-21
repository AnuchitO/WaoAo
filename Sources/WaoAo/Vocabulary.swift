import Foundation

/// Your words and corrections, plus what the app has learned by itself.
///   ~/Library/Application Support/WaoAo/my-words.txt     one word or phrase per line (optional, you can edit it)
///   ~/Library/Application Support/WaoAo/corrections.txt  "heard => wanted" per line (optional)
final class Vocabulary {
    static let shared = Vocabulary()

    let folder: URL
    var wordsURL: URL { folder.appendingPathComponent("my-words.txt") }
    var correctionsURL: URL { folder.appendingPathComponent("corrections.txt") }

    /// Strings handed to the recogniser as hints (Apple suggests keeping this under about 100).
    private(set) var contextual: [String] = []
    /// Lower-cased single words we know about, used to count what you actually say.
    private(set) var knownWords: Set<String> = []

    private var rules: [(regex: NSRegularExpression, replacement: String)] = []
    private var phoneticTable: [String: String] = [:]

    private static let functionWords: Set<String> = [
        "is", "are", "the", "a", "an", "to", "of", "in", "it", "and", "or", "for", "on", "at", "as", "be",
        "we", "he", "she", "you", "i", "my", "our", "this", "that", "with", "was", "has", "have", "not", "no", "so", "if"
    ]

    var phoneticEnabled: Bool {
        (UserDefaults.standard.object(forKey: "phonetic") as? Bool) ?? true
    }

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("WaoAo", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        seedIfNeeded()
        reload()
    }

    // MARK: Loading

    func reload() {
        let auto = AutoLearn.shared
        var seen = Set<String>()
        var ordered: [String] = []
        func add(_ s: String, to list: inout [String]) {
            let key = s.lowercased()
            if !s.isEmpty, seen.insert(key).inserted { list.append(s) }
        }

        // Your own words, most-used first.
        let userWords = lines(of: wordsURL)
        let rankedUser = userWords.enumerated().sorted { a, b in
            let ua = auto.usageCount(of: a.element), ub = auto.usageCount(of: b.element)
            return ua != ub ? ua > ub : a.offset < b.offset
        }.map { $0.element }
        for w in rankedUser { add(w, to: &ordered) }

        // Corrections: build rules and remember the wanted words.
        var pairs: [(String, String)] = []
        for line in lines(of: correctionsURL) {
            let parts = line.components(separatedBy: "=>")
            guard parts.count == 2 else { continue }
            let heard = parts[0].trimmingCharacters(in: .whitespaces)
            let wanted = parts[1].trimmingCharacters(in: .whitespaces)
            guard !heard.isEmpty, !wanted.isEmpty else { continue }
            pairs.append((heard, wanted))
            add(wanted, to: &ordered)
        }
        pairs.sort { $0.0.count > $1.0.count }   // longest phrases first
        var newRules: [(regex: NSRegularExpression, replacement: String)] = []
        for (heard, wanted) in pairs {
            let escaped = NSRegularExpression.escapedPattern(for: heard).replacingOccurrences(of: " ", with: "\\s+")
            let pattern = "(?<![\\p{L}\\p{N}])" + escaped + "(?![\\p{L}\\p{N}])"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                newRules.append((regex, NSRegularExpression.escapedTemplate(for: wanted)))
            }
        }

        // Sound-alike table: only from words you chose (not from names found on the Mac).
        var table: [String: String] = [:]
        for term in ordered where letters(term).count >= 5 {
            let key = phoneticKey(letters(term))
            if table[key] == nil { table[key] = term }
        }

        // Names found on this Mac fill the remaining hint slots, most-used first.
        let learned = auto.harvested.sorted { a, b in
            let ua = auto.usageCount(of: a), ub = auto.usageCount(of: b)
            return ua != ub ? ua > ub : a.lowercased() < b.lowercased()
        }
        var all = ordered
        for n in learned { add(n, to: &all) }

        var known = Set<String>()
        for term in all where !term.contains(" ") { known.insert(term.lowercased()) }

        contextual = Array(all.prefix(100))
        knownWords = known
        rules = newRules
        phoneticTable = table
    }

    // MARK: Fixing text

    /// Fix known mistakes in a transcript.
    func apply(_ text: String) -> String {
        var result = text
        for rule in rules {
            let range = NSRange(result.startIndex..., in: result)
            result = rule.regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: rule.replacement)
        }
        return phoneticEnabled ? phoneticFix(result) : result
    }

    /// Replace runs of one to three English words that sound like one of your words ("kid hub" -> "GitHub").
    private func phoneticFix(_ text: String) -> String {
        guard !phoneticTable.isEmpty,
              let wordRegex = try? NSRegularExpression(pattern: "[A-Za-z]+") else { return text }
        let ns = text as NSString
        let matches = wordRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var replacements: [(NSRange, String)] = []
        var i = 0
        while i < matches.count {
            var replaced = false
            var len = min(3, matches.count - i)
            while len >= 1 {
                let window = Array(matches[i..<(i + len)])
                var contiguous = true
                if len > 1 {
                    for j in 1..<len {
                        let gapStart = window[j - 1].range.location + window[j - 1].range.length
                        let gap = NSRange(location: gapStart, length: window[j].range.location - gapStart)
                        if gap.length != 1 || ns.substring(with: gap) != " " { contiguous = false; break }
                    }
                }
                if contiguous {
                    let words = window.map { ns.substring(with: $0.range) }
                    let joined = words.joined().lowercased()
                    let hasFunctionWord = words.contains { Vocabulary.functionWords.contains($0.lowercased()) }
                    if !hasFunctionWord, joined.count >= 4,
                       let term = phoneticTable[phoneticKey(joined)],
                       letters(term).lowercased() != joined {
                        let first = window[0].range
                        let last = window[len - 1].range
                        let range = NSRange(location: first.location, length: last.location + last.length - first.location)
                        replacements.append((range, term))
                        i += len
                        replaced = true
                        break
                    }
                }
                len -= 1
            }
            if !replaced { i += 1 }
        }
        guard !replacements.isEmpty else { return text }
        let out = NSMutableString(string: text)
        for (range, term) in replacements.reversed() { out.replaceCharacters(in: range, with: term) }
        return out as String
    }

    private func letters(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.filter { CharacterSet.letters.contains($0) }))
    }

    /// Collapses letters that sound alike, so "kid hub" and "GitHub" share a key.
    private func phoneticKey(_ s: String) -> String {
        var out = ""
        for ch in s.lowercased() {
            let m: Character
            switch ch {
            case "g", "k", "c", "q": m = "k"
            case "d", "t": m = "t"
            case "b", "p": m = "p"
            case "v", "f": m = "f"
            case "z", "s": m = "s"
            case "e", "i", "y": m = "i"
            case "o", "u": m = "u"
            default: m = ch
            }
            if out.last != m { out.append(m) }
        }
        return out
    }

    private func lines(of url: URL) -> [String] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    // MARK: First-run files

    private func seedIfNeeded() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: wordsURL.path) {
            let words = """
            # Optional: words and phrases you say often, one per line. Lines starting with # are ignored.
            # WaoAo also learns names from your Mac and from what you say, so you don't have to add much here.
            GitHub
            GitLab
            Git
            Kubernetes
            Docker
            Terraform
            TypeScript
            JavaScript
            Golang
            Kotlin
            Spring Boot
            Next.js
            Node.js
            PostgreSQL
            MySQL
            Redis
            Kafka
            GCP
            API
            JSON
            YAML
            CI/CD
            pull request
            merge request
            repository
            microservice
            Playwright
            Claude
            Anthropic
            WaoAo

            """
            try? words.write(to: wordsURL, atomically: true, encoding: .utf8)
        }
        if !fm.fileExists(atPath: correctionsURL.path) {
            let corrections = """
            # Optional: fix a specific mistake. Format:  what it heard => what you meant
            # Matching ignores capital letters and works on whole words only.
            # Sound-alike words such as "kid hub" are also fixed automatically.
            type script => TypeScript
            java script => JavaScript
            go lang => Golang
            node js => Node.js
            next js => Next.js

            """
            try? corrections.write(to: correctionsURL, atomically: true, encoding: .utf8)
        }
    }
}
