import Foundation

/// Canonical unit keys: g, kg, mg, ml, l, tsp, tbsp, cup, floz, oz, lb, clove, pinch, dash,
/// can, slice, bunch, handful, piece, sprig, stick.
public enum UnitCatalog {
    private static let table: [String: String] = {
        var t: [String: String] = [:]
        func add(_ key: String, _ names: [String]) { for n in names { t[n] = key } }
        add("g", ["g", "gr", "gram", "grams", "gramme", "grammes"])
        add("kg", ["kg", "kgs", "kilo", "kilos", "kilogram", "kilograms", "kilogramme", "kilogrammes"])
        add("mg", ["mg", "milligram", "milligrams"])
        add("ml", ["ml", "millilitre", "millilitres", "milliliter", "milliliters", "cc"])
        add("l", ["l", "litre", "litres", "liter", "liters"])
        add("tsp", ["tsp", "tsps", "teaspoon", "teaspoons"])
        add("tbsp", ["tbsp", "tbsps", "tablespoon", "tablespoons", "tbs", "tbl", "tbls"])
        add("cup", ["cup", "cups"])
        add("floz", ["fl oz", "fl. oz", "fl.oz", "floz", "fluid ounce", "fluid ounces", "fl ounce", "fl ounces"])
        add("oz", ["oz", "ounce", "ounces"])
        add("lb", ["lb", "lbs", "pound", "pounds"])
        add("clove", ["clove", "cloves"])
        add("pinch", ["pinch", "pinches"])
        add("dash", ["dash", "dashes"])
        add("can", ["can", "cans", "tin", "tins"])
        add("slice", ["slice", "slices"])
        add("bunch", ["bunch", "bunches"])
        add("handful", ["handful", "handfuls"])
        add("piece", ["piece", "pieces", "pc", "pcs"])
        add("sprig", ["sprig", "sprigs"])
        add("stick", ["stick", "sticks"])
        return t
    }()

    /// "grams" → "g", "Tablespoons" → "tbsp", "T" → "tbsp", "t" → "tsp"; nil if not a unit.
    public static func normalize(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s == "T" { return "tbsp" }
        if s == "t" { return "tsp" }
        s = s.lowercased()
        if s.hasSuffix("."), s != "fl." { s.removeLast() }
        // collapse inner whitespace
        s = s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return table[s]
    }

    private static let abbreviations: Set<String> = ["g", "kg", "mg", "ml", "l", "tsp", "tbsp", "oz", "lb"]

    /// Display form: ("tbsp", plural) → "tbsp", ("cup", true) → "cups", ("clove", true) → "cloves".
    public static func displayName(_ unit: String, plural: Bool) -> String {
        if unit == "floz" { return "fl oz" }
        if abbreviations.contains(unit) || !plural { return unit }
        switch unit {
        case "pinch", "dash", "bunch": return unit + "es"
        default: return unit + "s"
        }
    }
}
