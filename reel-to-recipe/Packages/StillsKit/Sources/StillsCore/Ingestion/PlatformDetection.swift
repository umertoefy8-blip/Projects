import Foundation

// STUB — owned by the ingestion agent. Keep the public signature; replace the body.
extension Platform {
    /// Which platform a post URL belongs to (short links included).
    public static func detect(from url: URL) -> Platform { .other }
}
