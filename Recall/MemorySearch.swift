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
            category = memory.categoryRaw
        }
    }

    private static let filler: Set<String> = [
        "find", "show", "me", "my", "the", "a", "an", "where", "is", "are",
        "with", "for", "from", "about", "please", "i", "saved", "of", "and", "can", "you"
    ]
    private static let synonyms = [
        "receipt": ["receipts", "invoice", "subtotal"],
        "flight": ["boarding", "airplane", "travel"],
        "recipe": ["ingredients", "cooking"]
    ]

    static func tokens(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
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
        func match(_ term: String) -> Int {
            let candidates = [term] + (synonyms[term] ?? [])
            for (words, weight) in [(title, 5), (metadata, 3), (text, 2)] {
                if candidates.contains(where: { candidate in
                    words.contains(candidate) || (candidate.count >= 3 && words.contains { $0.hasPrefix(candidate) })
                }) { return weight }
            }
            return 0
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
