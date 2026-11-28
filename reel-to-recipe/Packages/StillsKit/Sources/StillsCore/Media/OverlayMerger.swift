import Foundation

// STUB — owned by the writing agent. Keep the public signature; replace the body.
public enum OverlayMerger {
    /// Merge per-frame OCR into time ranges: near-identical text in consecutive samples becomes
    /// one overlay; persistent watermarks (handle, platform name) and 1–2 character noise are
    /// dropped. `sampleInterval` is the seconds between OCR samples.
    public static func merge(_ observations: [TextObservation], sampleInterval: Double) -> [TextOverlay] { [] }
}
