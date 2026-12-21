import Foundation

/// Your own words and corrections, stored as plain text files you can edit:
///   ~/Library/Application Support/WaoAo/my-words.txt     one word or phrase per line (boosts recognition)
///   ~/Library/Application Support/WaoAo/corrections.txt  "heard => wanted" per line (fixes mistakes afterwards)
final class Vocabulary {
    static let shared = Vocabulary()

    let folder: URL
    var wordsURL: URL { folder.appendingPathComponent("my-words.txt") }
    var correctionsURL: URL { folder.appendingPathComponent("corrections.txt") }

    /// Strings handed to the recogniser as hints (Apple suggests keeping this under about 100).
    private(set) var contextual: [String] = []
    private var rules: [(regex: NSRegularExpression, replacement: String)] = []

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("WaoAo", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        seedIfNeeded()
        reload()
    }

    // MARK: Loading

    func reload() {
        var hints: [String] = []
        var seen = Set<String>()
        func addHint(_ s: String) {
            let key = s.lowercased()
            if !s.isEmpty, !seen.contains(key) { seen.insert(key); hints.append(s) }
        }

        for line in lines(of: wordsURL) { addHint(line) }

        var newRules: [(regex: NSRegularExpression, replacement: String)] = []
        var pairs: [(String, String)] = []
        for line in lines(of: correctionsURL) {
            let parts = line.components(separatedBy: "=>")
            guard parts.count == 2 else { continue }
            let heard = parts[0].trimmingCharacters(in: .whitespaces)
            let wanted = parts[1].trimmingCharacters(in: .whitespaces)
            guard !heard.isEmpty, !wanted.isEmpty else { continue }
            pairs.append((heard, wanted))
            addHint(wanted)
        }
        // Longest phrases first, so "git hub" wins over a shorter rule.
        pairs.sort { $0.0.count > $1.0.count }
        for (heard, wanted) in pairs {
            let escaped = NSRegularExpression.escapedPattern(for: heard)
                .replacingOccurrences(of: " ", with: "\\s+")
            let pattern = "(?<![\\p{L}\\p{N}])" + escaped + "(?![\\p{L}\\p{N}])"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                newRules.append((regex, NSRegularExpression.escapedTemplate(for: wanted)))
            }
        }

        contextual = Array(hints.prefix(100))
        rules = newRules
    }

    /// Fix known mistakes in a transcript.
    func apply(_ text: String) -> String {
        var result = text
        for rule in rules {
            let range = NSRange(result.startIndex..., in: result)
            result = rule.regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: rule.replacement)
        }
        return result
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
            # Words and phrases you say often. One per line. Lines starting with # are ignored.
            # These nudge the recogniser toward your vocabulary. Add your own below.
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
            # Fix words the recogniser gets wrong. Format:  what it heard => what you meant
            # Matching ignores capital letters and works on whole words only.
            kid hub => GitHub
            kit hub => GitHub
            git hub => GitHub
            get hub => GitHub
            kid lab => GitLab
            git lab => GitLab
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
