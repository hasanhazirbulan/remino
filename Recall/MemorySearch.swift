import Foundation

enum MemorySearch {
    struct Entry {
        let title: String
        let notes: String
        let tags: [String]
        let text: String
        let category: String

        init(_ memory: Memory) {
            title = memory.title
            notes = memory.notes
            tags = memory.tags
            text = memory.extractedText
            // Both the stored English key and the localized title, so "receipts" and "fişler" both match.
            category = memory.categoryRaw + " " + String(localized: memory.category.title)
        }
    }

    // All words below are folded (lowercase ASCII, as `tokens` returns them).
    private static let filler: Set<String> = [
        "find", "show", "me", "my", "the", "a", "an", "where", "is", "are",
        "with", "for", "from", "about", "please", "i", "saved", "of", "and", "can", "you",
        "bul", "goster", "bana", "benim", "nerede", "nerde", "ile", "icin", "ve", "bir", "olan",
        "su", "bu", "lutfen", "hani", "kaydettigim"
    ]
    /// Turkish queries also reach English image labels and English text, and the reverse.
    private static let synonyms = [
        "receipt": ["receipts", "invoice", "subtotal", "fis", "fatura", "makbuz"],
        "flight": ["boarding", "airplane", "travel", "ucus", "binis", "bilet"],
        "recipe": ["ingredients", "cooking", "tarif", "malzemeler"],
        "fis": ["fatura", "makbuz", "receipt", "subtotal"],
        "fatura": ["fis", "makbuz", "invoice", "receipt"],
        "ucus": ["binis", "bilet", "flight", "boarding", "airplane"],
        "seyahat": ["travel", "ucus", "flight", "otel", "hotel"],
        "tarif": ["recipe", "malzemeler", "ingredients"],
        "yemek": ["food", "meal", "restoran", "restaurant"],
        "kahve": ["coffee", "cafe"],
        "belge": ["document", "evrak"],
        "not": ["note", "notes"]
    ]
    /// Common Turkish suffixes (folded), longest first, so "faturalarım" can also match "fatura".
    private static let suffixes = [
        "lerimiz", "larimiz", "leriniz", "lariniz", "sinden", "sundan", "lerim", "larim", "lerin", "larin",
        "sinde", "sunda", "sinin", "sunun", "leri", "lari", "deki", "daki", "teki", "taki", "nden", "ndan",
        "sini", "sunu", "sina", "suna", "inde", "unda", "ler", "lar", "den", "dan", "ten", "tan",
        "nin", "nun", "ini", "unu", "ina", "una", "yla", "yle", "im", "in", "si", "su", "ni", "nu",
        "de", "da", "te", "ta", "yi", "yu", "ya", "ye", "i", "u", "a", "e"
    ]

    static func tokens(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            // Dotless ı has no diacritic to fold, but OCR of "KAHVALTI" lowercases to "kahvalti".
            .replacingOccurrences(of: "ı", with: "i")
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// The word and its stems after removing up to two Turkish suffixes, keeping at least three letters.
    static func stems(_ word: String) -> [String] {
        var result = [word]
        var frontier = [word]
        for _ in 0..<2 {
            var next: [String] = []
            for current in frontier {
                for suffix in suffixes where current.count - suffix.count >= 3 && current.hasSuffix(suffix) {
                    let stem = String(current.dropLast(suffix.count))
                    if !result.contains(stem) { result.append(stem); next.append(stem) }
                }
            }
            frontier = next
        }
        return result
    }

    private static func terms(_ query: String) -> [String] {
        let all = tokens(query)
        let keywords = all.filter { !filler.contains($0) }
        return Array(Set(keywords.isEmpty ? all : keywords))
    }

    static func score(_ entry: Entry, query: String, alternatives: [String] = []) -> Int {
        let title = Set(tokens(entry.title))
        let metadata = Set(tokens(entry.notes + " " + entry.tags.joined(separator: " ") + " " + entry.category))
        let text = Set(tokens(entry.text))
        func weight(_ candidates: [String], minimumPrefix: Int = 3) -> Int {
            for (words, weight) in [(title, 5), (metadata, 3), (text, 2)] {
                if candidates.contains(where: { candidate in
                    words.contains(candidate)
                        || (candidate.count >= minimumPrefix && words.contains { $0.hasPrefix(candidate) })
                }) { return weight }
            }
            return 0
        }
        func match(_ term: String) -> Int {
            let direct = weight([term] + (synonyms[term] ?? []))
            if direct > 0 { return direct }
            // Suffix stripping only as a fallback, so "pasta" never widens to "pas" and matches "passport".
            // Short stems match whole words only: "pas" must not reach "passport".
            return weight(stems(term).dropFirst().flatMap { [$0] + (synonyms[$0] ?? []) }, minimumPrefix: 4)
        }
        func scorePhrase(_ phrase: String) -> Int {
            let weights = terms(phrase).map(match)
            guard weights.allSatisfy({ $0 > 0 }) else { return 0 }
            return weights.reduce(0, +)
        }
        let direct = scorePhrase(query)
        if direct > 0 { return 100 + direct }
        return alternatives.map(scorePhrase).max() ?? 0
    }
}
