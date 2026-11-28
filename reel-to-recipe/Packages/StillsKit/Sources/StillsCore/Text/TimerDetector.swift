import Foundation

public enum TimerDetector {
    private struct Token {
        var text: String       // lowercased
        var isNumber: Bool
        var spaceBefore: Bool
    }

    private static let words: [String: Double] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
        "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "fifteen": 15,
        "twenty": 20, "thirty": 30, "forty": 40, "forty-five": 45, "sixty": 60,
    ]

    private static func unitSeconds(_ w: String, glued: Bool) -> Double? {
        switch w {
        case "sec", "secs", "second", "seconds": return 1
        case "min", "mins", "minute", "minutes": return 60
        case "hr", "hrs", "hour", "hours": return 3600
        case "h": return glued ? 3600 : nil
        case "m": return glued ? 60 : nil
        case "s": return glued ? 1 : nil
        default: return nil
        }
    }

    private static func tokenize(_ text: String) -> [Token] {
        let c = Array(text.lowercased())
        var out: [Token] = []
        var i = 0
        var space = true
        while i < c.count {
            let ch = c[i]
            if ch.isWhitespace { space = true; i += 1; continue }
            if ch.isASCIIDigit {
                var j = i
                while j < c.count, c[j].isASCIIDigit { j += 1 }
                while j + 1 < c.count, c[j] == "." || c[j] == "," || c[j] == "/", c[j + 1].isASCIIDigit {
                    j += 1
                    while j < c.count, c[j].isASCIIDigit { j += 1 }
                }
                out.append(Token(text: String(c[i..<j]), isNumber: true, spaceBefore: space))
                i = j
            } else if QuantityParser.unicodeFractions[ch] != nil {
                out.append(Token(text: String(ch), isNumber: true, spaceBefore: space))
                i += 1
            } else if ch.isLetter {
                var j = i
                while j < c.count, c[j].isLetter || (c[j] == "-" && j + 1 < c.count && c[j + 1].isLetter && words[String(c[i..<j])] != nil) { j += 1 }
                out.append(Token(text: String(c[i..<j]), isNumber: false, spaceBefore: space))
                i = j
            } else {
                out.append(Token(text: String(ch), isNumber: false, spaceBefore: space))
                i += 1
            }
            space = false
        }
        return out
    }

    private static func numberValue(_ t: String) -> Double? {
        if let f = QuantityParser.unicodeFractions[t.first!], t.count == 1 { return f }
        if t.contains("/") {
            let p = t.split(separator: "/")
            if p.count == 2, let a = Double(p[0]), let b = Double(p[1]), b != 0 { return a / b }
            return nil
        }
        return Double(t.replacingOccurrences(of: ",", with: "."))
    }

    /// Parses a number (with mixed fractions, "and a half", ranges → upper bound) at `i`.
    private static func parseNumber(_ t: [Token], _ i: Int, allowRange: Bool = true) -> (value: Double, next: Int, digits: Bool)? {
        guard i < t.count else { return nil }
        var j = i
        var v: Double
        var digits = false
        let tok = t[i]
        if tok.isNumber {
            guard var base = numberValue(tok.text) else { return nil }
            digits = true
            j += 1
            if j < t.count, t[j].isNumber, let f = numberValue(t[j].text), f < 1,
               QuantityParser.unicodeFractions[t[j].text.first!] != nil || t[j].text.contains("/"),
               base == base.rounded() {
                base += f
                j += 1
            }
            v = base
        } else if let w = words[tok.text] {
            v = w
            j += 1
        } else if tok.text == "a" || tok.text == "an" {
            v = 1
            j += 1
        } else if tok.text == "half" {
            v = 0.5
            j += 1
            if j + 1 < t.count, t[j].text == "a" || t[j].text == "an", unitSeconds(t[j + 1].text, glued: false) != nil { j += 1 }
        } else {
            return nil
        }
        if v != 0.5 || !(tok.text == "half") {
            // "one and a half", "2 and a half"
            if j + 2 < t.count, t[j].text == "and", t[j + 1].text == "a", t[j + 2].text == "half" {
                v += 0.5
                j += 3
            } else if j + 1 < t.count, t[j].text == "and", t[j + 1].text == "half" {
                v += 0.5
                j += 2
            }
        }
        if allowRange, j + 1 < t.count, ["-", "–", "—", "to"].contains(t[j].text),
           let up = parseNumber(t, j + 1, allowRange: false) {
            return (up.value, up.next, digits)
        }
        return (v, j, digits)
    }

    /// Seconds of the longest duration mentioned in a step ("simmer for 3–4 minutes" → 240,
    /// "1 hour 20 min" → 4800, "half an hour" → 1800); nil when none.
    public static func seconds(in text: String) -> Int? {
        let t = tokenize(text)
        var best = 0.0
        var i = 0
        while i < t.count {
            guard let (v, next, digits) = parseNumber(t, i) else { i += 1; continue }
            let tokenGlued = digits && next < t.count && !t[next].spaceBefore
            guard next < t.count, let unit = unitSeconds(t[next].text, glued: tokenGlued) else { i += 1; continue }
            var total = v * unit
            var j = next + 1
            var lastUnit = unit
            // trailing "and a half": "an hour and a half"
            if j + 2 < t.count, t[j].text == "and", t[j + 1].text == "a", t[j + 2].text == "half" {
                total += unit / 2
                j += 3
            }
            // adjacent smaller-unit compounds: "1 hour 20 minutes", "1h20m", "1h20"
            while j < t.count {
                var k = j
                if t[k].text == "and" { k += 1 }
                guard let (v2, n2, d2) = parseNumber(t, k, allowRange: false) else { break }
                if n2 < t.count, let u2 = unitSeconds(t[n2].text, glued: d2 && !t[n2].spaceBefore), u2 < lastUnit {
                    total += v2 * u2
                    lastUnit = u2
                    j = n2 + 1
                } else if lastUnit == 3600, t[next].text == "h", d2, !t[k].spaceBefore, k == j {
                    total += v2 * 60  // "1h20"
                    lastUnit = 60
                    j = n2
                    break
                } else {
                    break
                }
            }
            best = max(best, total)
            i = max(j, i + 1)
        }
        return best > 0 ? Int(best.rounded()) : nil
    }
}
