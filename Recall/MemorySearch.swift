import Foundation

enum MemorySearch {
    /// A memory's searchable words, tokenized once so each query only compares sets.
    struct Entry: Sendable {
        let title: Set<String>
        let metadata: Set<String>
        let text: Set<String>

        init(title: String, notes: String, tags: [String], text: String, category: String) {
            self.title = Set(MemorySearch.tokens(title))
            metadata = Set(MemorySearch.tokens(notes + " " + tags.joined(separator: " ") + " " + category))
            self.text = Set(MemorySearch.tokens(text))
        }

        init(_ memory: Memory) {
            self.init(Source(memory))
        }

        init(_ source: Source) {
            self.init(title: source.title, notes: source.notes, tags: source.tags, text: source.text,
                      category: source.category)
        }
    }

    /// The raw strings of a memory, read on the main actor and tokenized elsewhere.
    struct Source: Sendable {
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
    fileprivate static let synonyms = [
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

    fileprivate static func terms(_ query: String) -> [String] {
        let all = tokens(query)
        let keywords = all.filter { !filler.contains($0) }
        return Array(Set(keywords.isEmpty ? all : keywords))
    }

    /// A query prepared once: its terms, each with direct and stemmed candidates.
    struct Query: Sendable {
        struct Term: Sendable {
            let direct: [String]
            let stemmed: [String]
        }
        let direct: [Term]
        let alternatives: [[Term]]

        init(_ query: String, alternatives: [String] = []) {
            func prepare(_ phrase: String) -> [Term] {
                MemorySearch.terms(phrase).map { term in
                    Term(direct: [term] + (MemorySearch.synonyms[term] ?? []),
                         stemmed: MemorySearch.stems(term).dropFirst().flatMap { [$0] + (MemorySearch.synonyms[$0] ?? []) })
                }
            }
            direct = prepare(query)
            self.alternatives = alternatives.map(prepare)
        }
    }

    static func score(_ entry: Entry, query: String, alternatives: [String] = []) -> Int {
        score(entry, Query(query, alternatives: alternatives))
    }

    static func score(_ entry: Entry, _ query: Query) -> Int {
        func weight(_ candidates: [String], minimumPrefix: Int) -> Int {
            for (words, weight) in [(entry.title, 5), (entry.metadata, 3), (entry.text, 2)] {
                if candidates.contains(where: { candidate in
                    words.contains(candidate)
                        || (candidate.count >= minimumPrefix && words.contains { $0.hasPrefix(candidate) })
                }) { return weight }
            }
            return 0
        }
        func match(_ term: Query.Term) -> Int {
            let direct = weight(term.direct, minimumPrefix: 3)
            if direct > 0 { return direct }
            // Suffix stripping only as a fallback, so "pasta" never widens to "pas".
            // Short stems match whole words only: "pas" must not reach "passport".
            return weight(term.stemmed, minimumPrefix: 4)
        }
        func scorePhrase(_ terms: [Query.Term]) -> Int {
            guard !terms.isEmpty else { return 0 }
            var total = 0
            for term in terms {
                let value = match(term)
                if value == 0 { return 0 }
                total += value
            }
            return total
        }
        let direct = scorePhrase(query.direct)
        if direct > 0 { return 100 + direct }
        return query.alternatives.map(scorePhrase).max() ?? 0
    }

    /// One memory in the search index.
    struct Indexed<ID: Hashable & Sendable>: Sendable {
        let id: ID
        let createdAt: Date
        let entry: Entry
    }

    /// Matching ids, best score first and newest first among equals. Safe to call off the main actor.
    static func rank<ID>(_ index: [Indexed<ID>], query: String, alternatives: [String] = []) -> [ID] {
        let prepared = Query(query, alternatives: alternatives)
        return index.compactMap { item -> (Indexed<ID>, Int)? in
            let value = score(item.entry, prepared)
            return value > 0 ? (item, value) : nil
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.createdAt > $1.0.createdAt }
        .map(\.0.id)
    }
}
