import Foundation

extension Platform {
    /// Which platform a post URL belongs to (short links included).
    public static func detect(from url: URL) -> Platform {
        guard let host = url.host?.lowercased() else { return .other }
        func matches(_ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }

        if matches("tiktok.com") { return .tiktok }
        if matches("instagram.com") || matches("instagr.am") { return .instagram }
        if matches("youtube.com") || matches("youtu.be") { return .youtube }
        if matches("facebook.com") || matches("fb.watch") || matches("fb.com") { return .facebook }
        if matches("pin.it") { return .pinterest }
        let labels = host.split(separator: ".").map(String.init)
        // pinterest.<tld> or pinterest.co.uk, with optional subdomains (www, uk, …).
        if let idx = labels.firstIndex(of: "pinterest"), idx < labels.count - 1 { return .pinterest }
        return .other
    }
}
