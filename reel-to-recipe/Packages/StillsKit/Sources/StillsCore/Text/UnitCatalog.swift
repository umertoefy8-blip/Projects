import Foundation

// STUB — owned by the text agent. Keep the public signatures; replace the bodies.
/// Canonical unit keys: g, kg, mg, ml, l, tsp, tbsp, cup, floz, oz, lb, clove, pinch, dash,
/// can, slice, bunch, handful, piece, sprig, stick.
public enum UnitCatalog {
    /// "grams" → "g", "Tablespoons" → "tbsp", "T" → "tbsp", "t" → "tsp"; nil if not a unit.
    public static func normalize(_ raw: String) -> String? { nil }

    /// Display form: ("tbsp", plural) → "tbsp", ("cup", true) → "cups", ("clove", true) → "cloves".
    public static func displayName(_ unit: String, plural: Bool) -> String { unit }
}
