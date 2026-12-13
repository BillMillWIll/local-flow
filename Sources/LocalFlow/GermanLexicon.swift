import AppKit

/// Uses the German spelling dictionary of macOS to tell ordinary words from
/// names: "klein" and "essen" are words, "bilal" and "shopify" are not.
@MainActor
enum GermanLexicon {
    /// Lowercase forms of `words` that macOS knows as German words. Empty
    /// when the German dictionary is missing; then every spelling is fixed
    /// as before.
    static func ordinaryWords(among words: [String]) -> Set<String> {
        let checker = NSSpellChecker.shared
        guard checker.availableLanguages.contains("de") else { return [] }
        var ordinary = Set<String>()
        for word in words {
            let lowercase = word.lowercased()
            guard lowercase != word, !lowercase.contains(" ") else { continue }
            let misspelled = checker.checkSpelling(
                of: lowercase,
                startingAt: 0,
                language: "de",
                wrap: false,
                inSpellDocumentWithTag: 0,
                wordCount: nil
            )
            if misspelled.location == NSNotFound {
                ordinary.insert(lowercase)
            }
        }
        return ordinary
    }
}
