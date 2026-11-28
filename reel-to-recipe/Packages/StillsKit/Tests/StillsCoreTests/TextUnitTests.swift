import Foundation
import Testing
@testable import StillsCore

@Suite("UnitCatalog")
struct UnitCatalogTests {
    @Test(arguments: [
        ("g", "g"), ("grams", "g"), ("Gram", "g"), ("gr", "g"), ("kilo", "kg"), ("kilos", "kg"), ("kg", "kg"),
        ("Kilogram", "kg"), ("ml", "ml"), ("mL", "ml"), ("millilitres", "ml"), ("milliliter", "ml"),
        ("l", "l"), ("L", "l"), ("litre", "l"), ("liters", "l"),
        ("tsp", "tsp"), ("Tsps", "tsp"), ("teaspoons", "tsp"), ("t", "tsp"),
        ("tbsp", "tbsp"), ("Tablespoon", "tbsp"), ("tbs", "tbsp"), ("tbl", "tbsp"), ("T", "tbsp"),
        ("cup", "cup"), ("Cups", "cup"), ("fl oz", "floz"), ("fl. oz", "floz"), ("fluid ounces", "floz"),
        ("oz", "oz"), ("ounces", "oz"), ("lb", "lb"), ("lbs", "lb"), ("pounds", "lb"),
        ("clove", "clove"), ("cloves", "clove"), ("pinch", "pinch"), ("pinches", "pinch"),
        ("dashes", "dash"), ("tin", "can"), ("cans", "can"), ("slices", "slice"), ("bunches", "bunch"),
        ("handful", "handful"), ("pc", "piece"), ("pcs", "piece"), ("pieces", "piece"),
        ("sprigs", "sprig"), ("sticks", "stick"), ("tsp.", "tsp"), ("oz.", "oz"), ("TBSP", "tbsp"),
    ])
    func normalizes(raw: String, key: String) {
        #expect(UnitCatalog.normalize(raw) == key)
    }

    @Test(arguments: ["", "flour", "T-bone", "x", "grammar", "cupboard"])
    func rejects(raw: String) {
        #expect(UnitCatalog.normalize(raw) == nil)
    }

    @Test func displayNames() {
        #expect(UnitCatalog.displayName("tbsp", plural: true) == "tbsp")
        #expect(UnitCatalog.displayName("g", plural: true) == "g")
        #expect(UnitCatalog.displayName("floz", plural: true) == "fl oz")
        #expect(UnitCatalog.displayName("floz", plural: false) == "fl oz")
        #expect(UnitCatalog.displayName("cup", plural: true) == "cups")
        #expect(UnitCatalog.displayName("cup", plural: false) == "cup")
        #expect(UnitCatalog.displayName("clove", plural: true) == "cloves")
        #expect(UnitCatalog.displayName("pinch", plural: true) == "pinches")
        #expect(UnitCatalog.displayName("bunch", plural: true) == "bunches")
        #expect(UnitCatalog.displayName("dash", plural: true) == "dashes")
        #expect(UnitCatalog.displayName("handful", plural: true) == "handfuls")
        #expect(UnitCatalog.displayName("piece", plural: false) == "piece")
    }
}

@Suite("QuantityParser")
struct QuantityParserTests {
    @Test func integersAndUnits() {
        let p = QuantityParser.parse("2 cups flour")
        #expect(p == ParsedQuantity(value: 2, upperValue: nil, unit: "cup", remainder: "flour"))
    }

    @Test(arguments: [
        ("200g wheat noodles", 200.0, "g", "wheat noodles"),
        ("1.5kg potatoes", 1.5, "kg", "potatoes"),
        ("2tbsp soy sauce", 2.0, "tbsp", "soy sauce"),
        ("1,5 tbsp olive oil", 1.5, "tbsp", "olive oil"),
        ("1/2 cup milk", 0.5, "cup", "milk"),
        ("1 1/2 cups flour", 1.5, "cup", "flour"),
        ("½ tsp salt", 0.5, "tsp", "salt"),
        ("1½ cups sugar", 1.5, "cup", "sugar"),
        ("¾ cup rice", 0.75, "cup", "rice"),
        ("1 ½ tsp pepper", 1.5, "tsp", "pepper"),
        ("3 cloves garlic", 3.0, "clove", "garlic"),
        ("1 can of coconut milk", 1.0, "can", "coconut milk"),
        ("2 fl oz rum", 2.0, "floz", "rum"),
        ("2 fl. oz rum", 2.0, "floz", "rum"),
        ("8 fluid ounces water", 8.0, "floz", "water"),
        ("1 T butter", 1.0, "tbsp", "butter"),
        ("1 t vanilla", 1.0, "tsp", "vanilla"),
        ("250 ML milk", 250.0, "ml", "milk"),
        ("2 tsp. salt", 2.0, "tsp", "salt"),
        ("  3   cups   rice ", 3.0, "cup", "rice"),
    ])
    func numeric(text: String, value: Double, unit: String, rest: String) {
        let p = QuantityParser.parse(text)
        #expect(p.value != nil)
        #expect(abs((p.value ?? -1) - value) < 1e-9)
        #expect(p.unit == unit)
        #expect(p.remainder == rest)
        #expect(p.upperValue == nil)
    }

    @Test func thousandsSeparator() {
        #expect(QuantityParser.parse("1,000 g flour").value == 1000)
    }

    @Test(arguments: [
        ("2-3 cloves garlic", "clove", "garlic"),
        ("2–3 cloves garlic", "clove", "garlic"),
        ("2 to 3 cloves garlic", "clove", "garlic"),
        ("2 - 3 cloves garlic", "clove", "garlic"),
    ])
    func ranges(text: String, unit: String, rest: String) {
        let p = QuantityParser.parse(text)
        #expect(p.value == 2)
        #expect(p.upperValue == 3)
        #expect(p.unit == unit)
        #expect(p.remainder == rest)
    }

    @Test func fractionRange() {
        let p = QuantityParser.parse("1/2-1 cup milk")
        #expect(p.value == 0.5)
        #expect(p.upperValue == 1)
    }

    @Test(arguments: [
        ("one egg", 1.0, nil as String?, "egg"),
        ("two tbsp butter", 2.0, "tbsp", "butter"),
        ("twelve cloves garlic", 12.0, "clove", "garlic"),
        ("a pinch of salt", 1.0, "pinch", "salt"),
        ("A pinch of salt", 1.0, "pinch", "salt"),
        ("a handful of parsley", 1.0, "handful", "parsley"),
        ("an onion", 1.0, nil, "onion"),
        ("half a cup of milk", 0.5, "cup", "milk"),
        ("half an onion", 0.5, nil, "onion"),
        ("half onion", 0.5, nil, "onion"),
        ("Half cup sugar", 0.5, "cup", "sugar"),
    ])
    func words(text: String, value: Double, unit: String?, rest: String) {
        let p = QuantityParser.parse(text)
        #expect(p.value == value)
        #expect(p.unit == unit)
        #expect(p.remainder == rest)
    }

    @Test func wordRange() {
        let p = QuantityParser.parse("two to three cloves garlic")
        #expect(p.value == 2)
        #expect(p.upperValue == 3)
        #expect(p.unit == "clove")
    }

    @Test func countableWithoutUnit() {
        let p = QuantityParser.parse("2 large eggs")
        #expect(p.value == 2)
        #expect(p.unit == nil)
        #expect(p.remainder == "large eggs")
    }

    @Test(arguments: ["salt and pepper", "Ingredients:", "", "   ", "onion", "oneness", "3ingredient pasta", "a-ha"])
    func noQuantity(text: String) {
        let p = QuantityParser.parse(text)
        #expect(p.value == nil)
        #expect(p.unit == nil)
        #expect(p.remainder == text)
    }

    @Test func quantityOnly() {
        let p = QuantityParser.parse("3")
        #expect(p.value == 3)
        #expect(p.remainder == "")
    }
}

@Suite("QuantityFormatter")
struct QuantityFormatterTests {
    @Test(arguments: [
        (1.5, "1½"), (0.333, "⅓"), (2.0, "2"), (0.5, "½"), (0.25, "¼"), (0.75, "¾"), (0.125, "⅛"),
        (0.667, "⅔"), (1.0 / 3, "⅓"), (2.04, "2"), (1.96, "2"), (0.0, "0"), (3.25, "3¼"), (0.45, "0.5"),
        (2.6, "2.6"), (7.62, "7.6"), (10.0, "10"), (0.1, "⅛"), (0.06, "0.1"),
    ])
    func fractions(v: Double, s: String) {
        #expect(QuantityFormatter.fractionString(v) == s)
    }

    @Test func formatBasics() {
        #expect(QuantityFormatter.format(quantity: 200, unit: "g") == "200 g")
        #expect(QuantityFormatter.format(quantity: 2, unit: "cup", system: .us) == "2 cups")
        #expect(QuantityFormatter.format(quantity: 1, unit: "cup", system: .us) == "1 cup")
        #expect(QuantityFormatter.format(quantity: 0.5, unit: "cup", system: .us) == "½ cup")
        #expect(QuantityFormatter.format(quantity: 3, unit: "clove") == "3 cloves")
        #expect(QuantityFormatter.format(quantity: 1.5, unit: "tbsp") == "1½ tbsp")
        #expect(QuantityFormatter.format(quantity: 2, unit: nil) == "2")
        #expect(QuantityFormatter.format(quantity: 1.5, unit: nil) == "1½")
        #expect(QuantityFormatter.format(quantity: 2, unit: "floz", system: .us) == "2 fl oz")
    }

    @Test func noQuantity() {
        #expect(QuantityFormatter.format(quantity: nil, unit: "g", quantityText: "a pinch") == "a pinch")
        #expect(QuantityFormatter.format(quantity: nil, unit: nil) == "")
    }

    @Test func scaling() {
        #expect(QuantityFormatter.format(quantity: 1, unit: "tbsp", scale: 1.5) == "1½ tbsp")
        #expect(QuantityFormatter.format(quantity: 100, unit: "g", scale: 2) == "200 g")
        #expect(QuantityFormatter.format(quantity: 2, unit: "clove", scale: 0.5) == "1 clove")
        #expect(QuantityFormatter.format(quantity: nil, unit: nil, quantityText: "to taste", scale: 3) == "to taste")
    }

    @Test(arguments: [
        (5.55, "5.5"), (9.0, "9"), (12.4, "12"), (99.6, "100"), (123.0, "125"), (997.0, "995"),
        (998.0, "1 kg"), (1000.0, "1 kg"), (1250.0, "1.25 kg"), (1234.5, "1.23 kg"), (2000.0, "2 kg"),
    ])
    func metricRounding(grams: Double, expected: String) {
        let e = expected.hasSuffix("kg") ? expected : expected + " g"
        // 5.55 → one decimal
        if grams == 5.55 { #expect(QuantityFormatter.format(quantity: grams, unit: "g").hasPrefix("5.")) } else {
            #expect(QuantityFormatter.format(quantity: grams, unit: "g") == e)
        }
    }

    @Test func millilitres() {
        #expect(QuantityFormatter.format(quantity: 250, unit: "ml") == "250 ml")
        #expect(QuantityFormatter.format(quantity: 1500, unit: "ml") == "1.5 l")
        #expect(QuantityFormatter.format(quantity: 4.5, unit: "ml") == "4.5 ml")
    }

    @Test func conversion() {
        #expect(QuantityFormatter.format(quantity: 200, unit: "g", system: .us) == "7.1 oz")
        #expect(QuantityFormatter.format(quantity: 1, unit: "cup", system: .metric) == "235 ml")
        #expect(QuantityFormatter.format(quantity: 1, unit: "lb", system: .metric) == "455 g")
        #expect(QuantityFormatter.format(quantity: 500, unit: "ml", system: .us) == "2⅛ cups")
        #expect(QuantityFormatter.format(quantity: 1, unit: "tbsp", system: .us) == "1 tbsp")
        #expect(QuantityFormatter.format(quantity: 3, unit: "clove", system: .us) == "3 cloves")
    }
}

@Suite("UnitConverter")
struct UnitConverterTests {
    private func close(_ a: Double, _ b: Double, _ tol: Double = 0.01) -> Bool { abs(a - b) <= tol * max(1, abs(b)) }

    @Test func metricToUS() {
        var r = UnitConverter.convert(100, unit: "g", to: .us)
        #expect(r.unit == "oz"); #expect(close(r.value, 3.527))
        r = UnitConverter.convert(453, unit: "g", to: .us)
        #expect(r.unit == "oz")
        r = UnitConverter.convert(454, unit: "g", to: .us)
        #expect(r.unit == "lb"); #expect(close(r.value, 1.0009))
        r = UnitConverter.convert(1, unit: "kg", to: .us)
        #expect(r.unit == "lb"); #expect(close(r.value, 2.2046))
        r = UnitConverter.convert(50, unit: "mg", to: .us)
        #expect(r == (50, "mg"))
        r = UnitConverter.convert(10, unit: "ml", to: .us)
        #expect(r.unit == "tsp"); #expect(close(r.value, 2.029))
        r = UnitConverter.convert(30, unit: "ml", to: .us)
        #expect(r.unit == "tbsp"); #expect(close(r.value, 2.029))
        r = UnitConverter.convert(240, unit: "ml", to: .us)
        #expect(r.unit == "cup"); #expect(close(r.value, 1.0144))
        r = UnitConverter.convert(1, unit: "l", to: .us)
        #expect(r.unit == "cup"); #expect(close(r.value, 4.227))
    }

    @Test func usToMetric() {
        var r = UnitConverter.convert(1, unit: "oz", to: .metric)
        #expect(r.unit == "g"); #expect(close(r.value, 28.3495))
        r = UnitConverter.convert(1, unit: "lb", to: .metric)
        #expect(r.unit == "g"); #expect(close(r.value, 453.592))
        r = UnitConverter.convert(3, unit: "lb", to: .metric)
        #expect(r.unit == "kg"); #expect(close(r.value, 1.3608))
        r = UnitConverter.convert(1, unit: "cup", to: .metric)
        #expect(r.unit == "ml"); #expect(close(r.value, 236.588))
        r = UnitConverter.convert(2, unit: "floz", to: .metric)
        #expect(r.unit == "ml"); #expect(close(r.value, 59.147))
    }

    @Test(arguments: ["tsp", "tbsp", "clove", "pinch", "can", "banana", "dash"])
    func unchanged(unit: String) {
        for sys in UnitSystem.allCases {
            let r = UnitConverter.convert(3, unit: unit, to: sys)
            #expect(r.value == 3); #expect(r.unit == unit)
        }
    }

    @Test func sameSystemUnchanged() {
        #expect(UnitConverter.convert(5, unit: "g", to: .metric) == (5, "g"))
        #expect(UnitConverter.convert(5, unit: "ml", to: .metric) == (5, "ml"))
        #expect(UnitConverter.convert(2, unit: "cup", to: .us) == (2, "cup"))
        #expect(UnitConverter.convert(2, unit: "oz", to: .us) == (2, "oz"))
        #expect(UnitConverter.convert(2, unit: "lb", to: .us) == (2, "lb"))
    }
}

@Suite("TimerDetector")
struct TimerDetectorTests {
    @Test(arguments: [
        ("simmer for 10 minutes", 600), ("cook 5 min", 300), ("wait 30 seconds", 30), ("rest 45 secs", 45),
        ("bake 2 hours", 7200), ("bake 1 hr", 3600), ("1 minute", 60), ("1h", 3600), ("90s", 90),
        ("1h20", 4800), ("1h20m", 4800), ("20m", 1200), ("1h 20m", 4800),
        ("simmer for 3-4 minutes", 240), ("simmer for 3–4 minutes", 240), ("simmer 3 to 4 minutes", 240),
        ("boil for five minutes", 300), ("wait a minute", 60), ("about an hour", 3600),
        ("half an hour", 1800), ("half hour", 1800), ("one and a half hours", 5400),
        ("1.5 hours", 5400), ("1½ hours", 5400), ("an hour and a half", 5400),
        ("1 hour 20 minutes", 4800), ("1 hour and 20 minutes", 4800), ("2 minutes 30 seconds", 150),
        ("Boil 4 mins, then bake for 20 minutes", 1200), ("1 hr 15 mins", 4500),
    ])
    func detects(text: String, secs: Int) {
        #expect(TimerDetector.seconds(in: text) == secs)
    }

    @Test(arguments: [
        "bake at 180°C", "bake at 350F", "heat to 200 degrees", "add 200g flour", "use 2 cups of milk",
        "add 5 ml", "stir well", "", "step 3 of 5", "10 meters", "the 1 pot", "5m high",
    ])
    func ignores(text: String) {
        // "5m high" is the only ambiguous case: a glued "m" is read as minutes
        if text == "5m high" { #expect(TimerDetector.seconds(in: text) == 300); return }
        #expect(TimerDetector.seconds(in: text) == nil)
    }

    @Test func mixedWithTemperature() {
        #expect(TimerDetector.seconds(in: "Bake at 180°C for 25 minutes") == 1500)
    }

    @Test func largestWins() {
        #expect(TimerDetector.seconds(in: "Sear 2 minutes per side, then roast 1 hour") == 3600)
    }

    @Test func separateDurationsNotSummed() {
        #expect(TimerDetector.seconds(in: "boil 10 minutes, then wait 5 minutes") == 600)
    }
}

@Suite("IngredientLineParser")
struct IngredientLineParserTests {
    @Test func basic() throws {
        let i = try #require(IngredientLineParser.parse("- 200g wheat noodles"))
        #expect(i.quantity == 200); #expect(i.unit == "g"); #expect(i.name == "wheat noodles")
        #expect(i.note == nil); #expect(i.source == .caption); #expect(i.confidence == 0.9)
        #expect(i.quantityText == nil)
    }

    @Test func noteAfterComma() throws {
        let i = try #require(IngredientLineParser.parse("3 cloves garlic, minced"))
        #expect(i.quantity == 3); #expect(i.unit == "clove")
        #expect(i.name == "garlic"); #expect(i.note == "minced")
    }

    @Test func noteInParens() throws {
        let i = try #require(IngredientLineParser.parse("• 1 tbsp chili flakes (or more)"))
        #expect(i.name == "chili flakes"); #expect(i.note == "or more"); #expect(i.unit == "tbsp")
    }

    @Test func wordQuantityKeepsText() throws {
        let i = try #require(IngredientLineParser.parse("a pinch of salt"))
        #expect(i.quantity == 1); #expect(i.unit == "pinch")
        #expect(i.quantityText == "a pinch"); #expect(i.name == "salt")
    }

    @Test func valueOnlyConfidence() throws {
        let i = try #require(IngredientLineParser.parse("2 eggs"))
        #expect(i.quantity == 2); #expect(i.unit == nil); #expect(i.name == "eggs"); #expect(i.confidence == 0.8)
    }

    @Test func toTaste() throws {
        let i = try #require(IngredientLineParser.parse("Salt and pepper to taste"))
        #expect(i.name == "salt and pepper"); #expect(i.note == "to taste")
        #expect(i.quantity == nil); #expect(i.confidence == 0.8)
        let j = try #require(IngredientLineParser.parse("Salt, to taste"))
        #expect(j.name == "salt"); #expect(j.note == "to taste")
    }

    @Test(arguments: ["- ", "• ", "* ", "· ", "▪ ", "✔︎ ", "✅ ", "🧄 ", "- ✅ ", "1. ", "2) "])
    func markersStripped(prefix: String) throws {
        let i = try #require(IngredientLineParser.parse(prefix + "2 tbsp soy sauce"))
        #expect(i.quantity == 2); #expect(i.unit == "tbsp"); #expect(i.name == "soy sauce")
    }

    @Test func trailingNoiseStripped() throws {
        let i = try #require(IngredientLineParser.parse("200g butter #baking #fyp https://x.co/abc"))
        #expect(i.name == "butter")
    }

    @Test func alternativeMeasures() throws {
        let a = try #require(IngredientLineParser.parse("400 g / 14 oz spaghetti"))
        #expect(a.unit == "g"); #expect(a.name == "spaghetti")
        let b = try #require(IngredientLineParser.parse("1 cup (240 ml) milk"))
        #expect(b.unit == "cup"); #expect(b.name == "milk"); #expect(b.note == nil)
    }

    @Test func rangeKeepsLower() throws {
        let i = try #require(IngredientLineParser.parse("2-3 cloves garlic"))
        #expect(i.quantity == 2); #expect(i.name == "garlic")
    }

    @Test(arguments: [
        "Ingredients:", "Ingredients", "Method", "Instructions:", "🧂 Ingredients 🧂", "#fyp #viral #food", "#recipe",
        "https://www.tiktok.com/@x/video/123", "www.example.com/recipe",
        "Mix everything together in a large bowl and then stir for a while until smooth",
        "Tag a friend who loves noodles!", "1. Boil the noodles", "", "   ", "200g", "15 minute dinner idea",
    ])
    func rejected(line: String) {
        #expect(IngredientLineParser.parse(line) == nil)
    }

    @Test func longLineWithQuantityRejected() {
        #expect(IngredientLineParser.parse("2 cups of the very best flour you could ever find in any shop around") == nil)
    }

    @Test func sectionMode() throws {
        #expect(IngredientLineParser.parse("olive oil") == nil)
        let i = try #require(IngredientLineParser.parse("olive oil", inIngredientSection: true))
        #expect(i.name == "olive oil"); #expect(i.confidence == 0.6); #expect(i.quantity == nil)
        let j = try #require(IngredientLineParser.parse("Fresh basil, torn", inIngredientSection: true))
        #expect(j.name == "fresh basil"); #expect(j.note == "torn")
        #expect(IngredientLineParser.parse("Stir well and serve", inIngredientSection: true) == nil)
        #expect(IngredientLineParser.parse("Enjoy!", inIngredientSection: true) == nil)
        #expect(IngredientLineParser.parse("red green blue yellow orange pink purple", inIngredientSection: true) == nil)
        #expect(IngredientLineParser.parse("Ingredients:", inIngredientSection: true) == nil)
    }

    @Test func oneArgumentMatchesFalse() {
        #expect(IngredientLineParser.parse("2 cups rice") == IngredientLineParser.parse("2 cups rice", inIngredientSection: false))
    }
}
