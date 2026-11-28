import Foundation

// STUB — owned by the text agent. Keep the public signatures; replace the bodies.
public enum QuantityFormatter {
    /// The amount column shown in the UI, e.g. "200 g", "1½ tbsp", "3 cloves", "2".
    /// `scale` multiplies the quantity (servings scaler). Falls back to `quantityText` when
    /// there is no number; returns "" when there is nothing to show. Units are converted to
    /// `system` with `UnitConverter`.
    public static func format(
        quantity: Double?,
        unit: String?,
        quantityText: String? = nil,
        scale: Double = 1,
        system: UnitSystem = .metric
    ) -> String { quantityText ?? "" }

    /// "1.5" → "1½", "0.333" → "⅓", "2.0" → "2"; values with no close fraction keep one decimal.
    public static func fractionString(_ value: Double) -> String { String(value) }
}
