import Foundation

// STUB — owned by the text agent. Keep the public signature; replace the body.
public enum IngredientLineParser {
    /// Parse one caption line such as "- 200g wheat noodles", "3 cloves garlic, minced" or
    /// "• 1 tbsp chili flakes (or more)". Returns nil for lines that are not ingredients
    /// (headings, hashtags, sentences). Result has `source: .caption`.
    public static func parse(_ line: String) -> IngredientDraft? { nil }
}
