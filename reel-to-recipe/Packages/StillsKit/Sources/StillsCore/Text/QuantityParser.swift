import Foundation

// STUB — owned by the text agent. Keep the public signatures; replace the bodies.
/// A quantity read from the start of a phrase ("1 1/2 cups flour" → 1.5, "cup", "flour").
public struct ParsedQuantity: Sendable, Equatable {
    public var value: Double?
    /// Upper bound of a range ("2-3 cloves" → value 2, upperValue 3).
    public var upperValue: Double?
    /// Normalised unit key (see `UnitCatalog`), nil for countable items.
    public var unit: String?
    /// Text after the quantity and unit.
    public var remainder: String

    public init(value: Double? = nil, upperValue: Double? = nil, unit: String? = nil, remainder: String) {
        self.value = value
        self.upperValue = upperValue
        self.unit = unit
        self.remainder = remainder
    }
}

public enum QuantityParser {
    /// Parse a leading quantity + unit. Handles integers, decimals (incl. "1,5"), simple and
    /// mixed fractions ("1 1/2"), unicode fractions ("½", "1½"), ranges ("2-3", "2 to 3"),
    /// glued units ("200g") and words ("a", "one", "half", "a pinch of").
    public static func parse(_ text: String) -> ParsedQuantity { ParsedQuantity(remainder: text) }
}
