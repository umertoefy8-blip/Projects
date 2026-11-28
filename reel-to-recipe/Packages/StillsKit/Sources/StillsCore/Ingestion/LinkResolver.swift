import Foundation

// STUB — owned by the ingestion agent. Keep the public signature; replace the body.
/// Expands short links (vm.tiktok.com, youtu.be, pin.it, fb.watch, …) and strips tracking
/// parameters, returning a canonical post URL.
public struct LinkResolver: Sendable {
    public init(http: any HTTPClient = URLSessionHTTPClient()) {}

    /// Never throws: returns the best URL it could get (the input on failure).
    public func resolve(_ url: URL) async -> URL { url }
}
