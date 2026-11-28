import Foundation

// STUB — owned by the text agent. Keep the public signatures; replace the bodies.
public enum UnitConverter {
    /// Convert between metric and US customary for mass and volume. Spoons, counts and
    /// unknown units are returned unchanged.
    public static func convert(_ value: Double, unit: String, to system: UnitSystem) -> (value: Double, unit: String) {
        (value, unit)
    }
}
