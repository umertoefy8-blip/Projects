import Foundation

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
    static let unicodeFractions: [Character: Double] = [
        "½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3,
        "⅛": 0.125, "⅜": 0.375, "⅝": 0.625, "⅞": 0.875,
        "⅕": 0.2, "⅖": 0.4, "⅗": 0.6, "⅘": 0.8, "⅙": 1.0 / 6, "⅚": 5.0 / 6,
    ]

    private static let wordNumbers: [String: Double] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
    ]

    /// Parse a leading quantity + unit. Handles integers, decimals (incl. "1,5"), simple and
    /// mixed fractions ("1 1/2"), unicode fractions ("½", "1½"), ranges ("2-3", "2 to 3"),
    /// glued units ("200g") and words ("a", "one", "half", "a pinch of").
    public static func parse(_ text: String) -> ParsedQuantity {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = Array(t)
        let none = ParsedQuantity(remainder: text)
        guard let first = c.first else { return none }

        var value: Double
        var upper: Double?
        var i: Int
        var glued = false  // true when a letter run may directly follow the number

        if first.isLetter {
            let (w, end) = readWord(c, 0)
            let lw = w.lowercased()
            if lw == "a" || lw == "an" {
                guard end < c.count, c[end] == " " else { return none }
                value = 1
                i = end
            } else if lw == "half" {
                value = 0.5
                i = end
                // "half a cup", "half an onion"
                let j = skipSpaces(c, i)
                let (w2, e2) = readWord(c, j)
                if j > i, w2.lowercased() == "a" || w2.lowercased() == "an", e2 < c.count, c[e2] == " " {
                    i = e2
                }
            } else if let v = wordNumbers[lw] {
                guard end >= c.count || c[end] == " " else { return none }
                value = v
                i = end
            } else {
                return none
            }
            if let (u, ue) = readUnit(c, i, requireSpace: true) {
                return finish(c, value, nil, u, ue)
            }
            // word number followed by a range, e.g. "two to three cloves"
            if lw != "a", lw != "an", lw != "half", let (up, ni) = readRange(c, i) {
                upper = up
                i = ni
                if let (u, ue) = readUnit(c, i, requireSpace: true) {
                    return finish(c, value, upper, u, ue)
                }
            }
            return finish(c, value, upper, nil, i)
        }

        guard let (v, ni) = scanNumber(c, 0) else { return none }
        value = v
        i = ni
        glued = true
        if let (up, n2) = readRange(c, i) {
            upper = up
            i = n2
        }
        if glued, i < c.count, c[i].isLetter {
            // glued letters must be a unit ("200g"), else this isn't a quantity ("3ingredient")
            guard let (u, ue) = readUnit(c, i, requireSpace: false) else { return none }
            return finish(c, value, upper, u, ue)
        }
        if let (u, ue) = readUnit(c, i, requireSpace: false) {
            return finish(c, value, upper, u, ue)
        }
        return finish(c, value, upper, nil, i)
    }

    // MARK: - Helpers

    private static func finish(_ c: [Character], _ value: Double, _ upper: Double?, _ unit: String?, _ end: Int) -> ParsedQuantity {
        var rest = String(c[min(end, c.count)...]).trimmingCharacters(in: .whitespaces)
        // drop a following "of"
        let lower = rest.lowercased()
        if lower == "of" {
            rest = ""
        } else if lower.hasPrefix("of ") {
            rest = String(rest.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        }
        return ParsedQuantity(value: value, upperValue: upper, unit: unit, remainder: rest)
    }

    private static func skipSpaces(_ c: [Character], _ i: Int) -> Int {
        var j = i
        while j < c.count, c[j] == " " || c[j] == "\t" { j += 1 }
        return j
    }

    private static func readWord(_ c: [Character], _ i: Int) -> (String, Int) {
        var j = i
        while j < c.count, c[j].isLetter { j += 1 }
        return (String(c[i..<j]), j)
    }

    /// Reads a unit starting at `i` (after optional spaces). Returns (key, endIndex).
    private static func readUnit(_ c: [Character], _ i: Int, requireSpace: Bool) -> (String, Int)? {
        let j = skipSpaces(c, i)
        if requireSpace, j == i, i < c.count { return nil }
        guard j < c.count, c[j].isLetter else { return nil }
        let (w, e) = readWord(c, j)
        var end = e
        let lw = w.lowercased()
        // two-word forms: "fl oz", "fl. oz", "fluid ounce(s)"
        if lw == "fl" || lw == "fluid" {
            var k = e
            if k < c.count, c[k] == "." { k += 1 }
            k = skipSpaces(c, k)
            let (w2, e2) = readWord(c, k)
            if !w2.isEmpty, UnitCatalog.normalize("fl oz") == "floz",
               ["oz", "ounce", "ounces"].contains(w2.lowercased()) {
                end = e2
                if end < c.count, c[end] == "." { end += 1 }
                return ("floz", end)
            }
            return nil
        }
        // a following word boundary is required so "gram" isn't read from "grammar"
        guard let key = UnitCatalog.normalize(w) else { return nil }
        if end < c.count, c[end] == ".", UnitCatalog.normalize(w + ".") != nil { end += 1 }
        return (key, end)
    }

    /// Range separator ("-", "–", "—", "to") followed by a number.
    private static func readRange(_ c: [Character], _ i: Int) -> (Double, Int)? {
        var j = skipSpaces(c, i)
        guard j < c.count else { return nil }
        if "-–—".contains(c[j]) {
            j = skipSpaces(c, j + 1)
        } else if c[j] == "t" || c[j] == "T", j + 2 < c.count, c[j + 1].lowercased() == "o", c[j + 2] == " ", j > i {
            j = skipSpaces(c, j + 2)
        } else {
            return nil
        }
        guard let (v, e) = scanNumber(c, j) else { return nil }
        return (v, e)
    }

    /// A number at `i`: digits with decimals, fractions, mixed numbers, unicode fractions or one…twelve.
    private static func scanNumber(_ c: [Character], _ i: Int) -> (Double, Int)? {
        guard i < c.count else { return nil }
        if let f = unicodeFractions[c[i]] { return (f, i + 1) }
        if c[i].isLetter {
            let (w, e) = readWord(c, i)
            if let v = wordNumbers[w.lowercased()] { return (v, e) }
            return nil
        }
        guard c[i].isASCIIDigit else { return nil }
        var j = i
        var digits = ""
        while j < c.count, c[j].isASCIIDigit { digits.append(c[j]); j += 1 }
        var isInteger = true
        if j + 1 < c.count, c[j] == "." || c[j] == ",", c[j + 1].isASCIIDigit {
            var k = j + 1
            var frac = ""
            while k < c.count, c[k].isASCIIDigit { frac.append(c[k]); k += 1 }
            if c[j] == "," && frac.count == 3 && !(k < c.count && c[k].isASCIIDigit) && digits.count <= 3 {
                // thousands separator: 1,000
                digits += frac
            } else {
                digits += "." + frac
                isInteger = false
            }
            j = k
        }
        var v = Double(digits) ?? 0
        if isInteger {
            if j < c.count, let f = unicodeFractions[c[j]] {
                return (v + f, j + 1)
            }
            // simple fraction: digits "/" digits
            if j + 1 < c.count, c[j] == "/", c[j + 1].isASCIIDigit {
                var k = j + 1
                var den = ""
                while k < c.count, c[k].isASCIIDigit { den.append(c[k]); k += 1 }
                if let d = Double(den), d != 0 { return (v / d, k) }
                return (v, j)
            }
            // mixed number: "1 1/2" or "1 ½"
            let s = skipSpaces(c, j)
            if s > j, s < c.count {
                if let f = unicodeFractions[c[s]] { return (v + f, s + 1) }
                if c[s].isASCIIDigit {
                    var k = s
                    var num = ""
                    while k < c.count, c[k].isASCIIDigit { num.append(c[k]); k += 1 }
                    if k + 1 < c.count, c[k] == "/", c[k + 1].isASCIIDigit {
                        var m = k + 1
                        var den = ""
                        while m < c.count, c[m].isASCIIDigit { den.append(c[m]); m += 1 }
                        if let n = Double(num), let d = Double(den), d != 0 {
                            v += n / d
                            return (v, m)
                        }
                    }
                }
            }
        }
        return (v, j)
    }
}

extension Character {
    var isASCIIDigit: Bool { self >= "0" && self <= "9" }
}
