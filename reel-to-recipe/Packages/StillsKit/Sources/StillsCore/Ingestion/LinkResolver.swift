import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Expands short links (vm.tiktok.com, youtu.be, pin.it, fb.watch, …) and strips tracking
/// parameters, returning a canonical post URL.
public struct LinkResolver: Sendable {
    private let http: any HTTPClient

    public init(http: any HTTPClient = URLSessionHTTPClient()) {
        self.http = http
    }

    /// Never throws: returns the best URL it could get (the input on failure).
    public func resolve(_ url: URL) async -> URL {
        var current = url
        if let direct = Self.expandYouTubeShortLink(current) {
            current = direct
        } else if Self.isShortLink(current) {
            var request = URLRequest(url: current)
            request.httpMethod = "GET"
            request.timeoutInterval = 8
            request.setValue("Stills/0.1", forHTTPHeaderField: "User-Agent")
            if let (_, response) = try? await http.send(request), let final = response.url {
                current = final
            }
        }
        return Self.stripTracking(current)
    }

    // MARK: - Helpers

    static func expandYouTubeShortLink(_ url: URL) -> URL? {
        guard let host = url.host?.lowercased(), host == "youtu.be" || host == "www.youtu.be" else { return nil }
        let id = url.pathComponents.filter { $0 != "/" }.first ?? ""
        guard !id.isEmpty else { return nil }
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "www.youtube.com"
        comps.path = "/watch"
        var items = [URLQueryItem(name: "v", value: id)]
        if let t = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "t" }) {
            items.append(t)
        }
        comps.queryItems = items
        return comps.url
    }

    static func isShortLink(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let path = url.path
        switch host {
        case "vm.tiktok.com", "vt.tiktok.com", "pin.it", "fb.watch", "instagr.am": return true
        case "tiktok.com", "www.tiktok.com", "m.tiktok.com": return path.hasPrefix("/t/")
        default: return host.hasSuffix(".pin.it") || host.hasSuffix(".fb.watch")
        }
    }

    static func isTrackingParameter(_ name: String) -> Bool {
        let n = name.lowercased()
        if n.hasPrefix("utm_") { return true }
        return trackingNames.contains(n)
    }

    private static let trackingNames: Set<String> = [
        "igsh", "igshid", "is_from_webapp", "sender_device", "_r", "_t", "si", "feature",
        "share_id", "share_app_id", "share_item_id", "share_link_id", "mibextid", "fbclid", "gclid",
        "refer", "ref", "ref_src", "_d", "u_code", "timestamp", "user_id", "sec_user_id", "social_share_type",
        "utm", "app", "pp",
    ]

    static func stripTracking(_ url: URL) -> URL {
        guard var comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = comps.queryItems, !items.isEmpty
        else { return url }
        let kept = items.filter { !isTrackingParameter($0.name) }
        if kept.count == items.count { return url }
        comps.queryItems = kept.isEmpty ? nil : kept
        return comps.url ?? url
    }
}
