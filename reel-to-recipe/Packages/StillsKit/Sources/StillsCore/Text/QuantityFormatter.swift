import Foundation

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
    ) -> String {
        guard let quantity else { return quantityText ?? "" }
        let scaled = quantity * scale
        guard let unit, !unit.isEmpty else { return fractionString(scaled) }
        var (v, u) = UnitConverter.convert(scaled, unit: unit, to: system)
        var number: String
        switch u {
        case "g", "ml":
            if v >= 1000 {
                v /= 1000
                u = (u == "g") ? "kg" : "l"
                number = trimmed(v, decimals: 2)
            } else if v < 10 {
                number = trimmed(v, decimals: 1)
            } else if v < 100 {
                number = String(Int(v.rounded()))
            } else {
                let r = (v / 5).rounded() * 5
                if r >= 1000 {
                    v = r / 1000
                    u = (u == "g") ? "kg" : "l"
                    number = trimmed(v, decimals: 2)
                } else {
                    number = String(Int(r))
                }
            }
        case "kg", "l":
            number = trimmed(v, decimals: 2)
        case "mg":
            number = trimmed(v, decimals: 1)
        default:
            number = fractionString(v)
        }
        let plural = (Double(number) ?? v) > 1 || v > 1
        return "\(number) \(UnitCatalog.displayName(u, plural: plural))"
    }

    private static let fractions: [(Double, String)] = [
        (0, ""), (0.125, "⅛"), (0.25, "¼"), (1.0 / 3, "⅓"), (0.5, "½"),
        (2.0 / 3, "⅔"), (0.75, "¾"), (1, ""),
    ]

    /// "1.5" → "1½", "0.333" → "⅓", "2.0" → "2"; values with no close fraction keep one decimal.
    public static func fractionString(_ value: Double) -> String {
        guard value.isFinite else { return "" }
        if value < 0 { return "-" + fractionString(-value) }
        var whole = value.rounded(.down)
        let frac = value - whole
        if let best = fractions.min(by: { abs($0.0 - frac) < abs($1.0 - frac) }), abs(best.0 - frac) <= 0.04 {
            if best.0 == 1 { whole += 1 }
            let w = Int(whole)
            if best.1.isEmpty { return String(w) }
            return w == 0 ? best.1 : "\(w)\(best.1)"
        }
        return trimmed(value, decimals: 1)
    }

    private static func trimmed(_ v: Double, decimals: Int) -> String {
        var s = String(format: "%.\(decimals)f", v)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s
    }
}
