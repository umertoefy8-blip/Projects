import Foundation

public enum UnitConverter {
    static let gramsPerOz = 28.3495
    static let gramsPerLb = 453.592
    static let mlPerTsp = 4.92892
    static let mlPerTbsp = 14.7868
    static let mlPerCup = 236.588
    static let mlPerFlOz = 29.5735

    /// Convert between metric and US customary for mass and volume. Spoons, counts and
    /// unknown units are returned unchanged.
    public static func convert(_ value: Double, unit: String, to system: UnitSystem) -> (value: Double, unit: String) {
        switch system {
        case .us:
            switch unit {
            case "g":
                return value < 454 ? (value / gramsPerOz, "oz") : (value / gramsPerLb, "lb")
            case "kg":
                return (value * 1000 / gramsPerLb, "lb")
            case "ml":
                if value < 15 { return (value / mlPerTsp, "tsp") }
                if value < 60 { return (value / mlPerTbsp, "tbsp") }
                return (value / mlPerCup, "cup")
            case "l":
                return (value * 1000 / mlPerCup, "cup")
            default:
                return (value, unit)
            }
        case .metric:
            switch unit {
            case "oz": return (value * gramsPerOz, "g")
            case "lb":
                let g = value * gramsPerLb
                return g >= 1000 ? (g / 1000, "kg") : (g, "g")
            case "cup": return (value * mlPerCup, "ml")
            case "floz": return (value * mlPerFlOz, "ml")
            default: return (value, unit)
            }
        }
    }
}
