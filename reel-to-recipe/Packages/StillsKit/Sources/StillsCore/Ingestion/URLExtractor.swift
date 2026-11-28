import Foundation

public enum URLExtractor {
    // http(s)://… or a bare www./domain/path token. Stops at whitespace and angle brackets.
    private static let pattern: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?i)(?:\bhttps?://[^\s<>]+|(?<![@\w./-])(?:www\.[a-z0-9-]+(?:\.[a-z0-9-]+)+|(?:[a-z0-9-]+\.)+(?:com|am|it|be|watch|co|net|org)(?=/))[^\s<>]*)"#
    )

    private static let trailing: Set<Character> = [
        ".", ",", ";", ":", "!", "?", ")", "]", "}", "\"", "'", "”", "’", "»", "›", ">", "*",
    ]

    /// The first http(s) URL in `text` (shared text often reads "caption… https://…").
    public static func firstURL(in text: String) -> URL? {
        guard let pattern else { return nil }
        let ns = text as NSString
        let matches = pattern.matches(in: text, range: NSRange(location: 0, length: ns.length))
        for match in matches {
            var candidate = ns.substring(with: match.range)
            while let last = candidate.last, trailing.contains(last) {
                candidate.removeLast()
            }
            guard !candidate.isEmpty else { continue }
            let lower = candidate.lowercased()
            if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
                candidate = "https://" + candidate
            }
            guard let url = URL(string: candidate),
                  let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
                  let host = url.host, host.contains(".")
            else { continue }
            return url
        }
        return nil
    }
}
