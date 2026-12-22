import Foundation
import FoundationModels
import ImageIO
import UniformTypeIdentifiers
import Vision

struct AnalyzedImage: Sendable {
    let image: Data
    let thumbnail: Data
    let text: String
    let labels: [String]
}

protocol ImageAnalyzing: Sendable {
    func analyze(_ data: Data) async throws -> AnalyzedImage
    /// Only the text, for reading a saved image again.
    func recognizeText(in data: Data) async throws -> String
}

extension ImageAnalyzing {
    func recognizeText(in data: Data) async throws -> String {
        try await analyze(data).text
    }
}

enum CaptureError: LocalizedError {
    case unreadableImage

    var errorDescription: String? {
        String(localized: "This image couldn’t be read. Try another photo.")
    }
}

struct VisionImageAnalyzer: ImageAnalyzing {
    func analyze(_ data: Data) async throws -> AnalyzedImage {
        let work = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = Self.resize(source, to: 3200),
                  let thumbnail = Self.resize(source, to: 480),
                  let stored = Self.encode(image, quality: 0.88),
                  let small = Self.encode(thumbnail, quality: 0.78) else {
                throw CaptureError.unreadableImage
            }
            let handler = VNImageRequestHandler(cgImage: image)
            let text = Self.recognizeText(with: handler)
            try Task.checkCancellation()
            let classify = VNClassifyImageRequest()
            // Each request can fail independently on devices with limited Vision support.
            try? handler.perform([classify])
            let labels = classify.results?.filter { $0.confidence >= 0.25 }.prefix(5)
                .map { $0.identifier.replacingOccurrences(of: "_", with: " ") } ?? []
            return AnalyzedImage(image: stored, thumbnail: small, text: text, labels: labels)
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    func recognizeText(in data: Data) async throws -> String {
        let work = Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = Self.resize(source, to: 3200) else {
                throw CaptureError.unreadableImage
            }
            try Task.checkCancellation()
            return Self.recognizeText(with: VNImageRequestHandler(cgImage: image))
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    private static func recognizeText(with handler: VNImageRequestHandler) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try? handler.perform([request])
        return RecognizedLayout.text(from: (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first.map {
                RecognizedLayout.Line(text: $0.string, box: observation.boundingBox,
                                      from: observation.topLeft, to: observation.topRight)
            }
        })
    }

    private static func resize(_ source: CGImageSource, to size: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size
        ] as CFDictionary)
    }

    private static func encode(_ image: CGImage, quality: Double) -> Data? {
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            buffer, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, image, [
            kCGImageDestinationLossyCompressionQuality: quality
        ] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? buffer as Data : nil
    }
}

/// Turns Vision's text lines into readable text.
///
/// Vision reads a receipt's item names and its price column as separate lines, so the
/// prices end up in a block of their own. A short fragment that is mostly a number (a price,
/// a quantity, a date) is moved onto the line it sits level with. Lines of words are never
/// joined to each other, so the columns of a magazine page stay apart.
enum RecognizedLayout {
    struct Line {
        let text: String
        /// Normalized, origin at the bottom left, as Vision reports it.
        let box: CGRect
        /// Rise per unit of width along the top edge, nonzero when the photo is tilted.
        let slope: CGFloat

        init(text: String, box: CGRect, from start: CGPoint? = nil, to end: CGPoint? = nil) {
            self.text = text
            self.box = box
            if let start, let end, end.x - start.x > 0.001 {
                slope = (end.y - start.y) / (end.x - start.x)
            } else {
                slope = 0
            }
        }
    }

    static func text(from lines: [Line]) -> String {
        let lines = lines.filter { line in line.text.contains { $0.isLetter || $0.isNumber } }
        let fragment = lines.map { $0.box.width < 0.3 && isMostlyNumber($0.text) }
        var owner = Array(lines.indices)
        var taken = Array(repeating: false, count: lines.count)
        // Text lines claim their numbers first, so a price Vision lists before its item
        // still joins it; leftover numbers then pair up with each other ("VAT 10%  4.50").
        for claimsFragments in [false, true] {
            for index in lines.indices where fragment[index] == claimsFragments && !taken[index] {
                taken[index] = true
                var row = [index]
                for other in lines.indices where fragment[other] && !taken[other]
                    && row.allSatisfy({ !lines[$0].box.intersects(lines[other].box) })
                    && row.contains(where: { level(lines[other].box, lines[$0].box, slope: slope(near: $0, in: lines)) }) {
                    taken[other] = true
                    owner[other] = index
                    row.append(other)
                }
            }
        }
        return lines.indices.filter { owner[$0] == $0 }.map { leader in
            lines.indices.filter { owner[$0] == leader }
                .sorted { lines[$0].box.minX < lines[$1].box.minX }
                .map { lines[$0].text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
                .joined(separator: " ")
        }.joined(separator: "\n")
    }

    /// A price, quantity, or date ("240,00", "85,50 TL", "x2"), not words that end in a number.
    private static func isMostlyNumber(_ text: String) -> Bool {
        let digits = text.filter(\.isNumber).count
        return digits > 0 && text.filter(\.isLetter).count <= digits
    }

    /// The tilt around a line: the median over the nearest long lines. A photo taken at an
    /// angle tilts each part of the page differently, and one blurry line can report a wrong tilt.
    private static func slope(near index: Int, in lines: [Line]) -> CGFloat {
        let y = lines[index].box.midY
        let nearby = lines.filter { $0.box.width > 0.15 }
            .sorted { abs($0.box.midY - y) < abs($1.box.midY - y) }
            .prefix(5).map(\.slope).sorted()
        return nearby.isEmpty ? 0 : nearby[nearby.count / 2]
    }

    /// Whether `fragment` sits on the same line as `line`, following the page's tilt.
    private static func level(_ fragment: CGRect, _ line: CGRect, slope: CGFloat) -> Bool {
        let expected = line.midY + slope * (fragment.midX - line.midX)
        // A tilted line's box is taller than its text, so measure against the shorter box.
        let height = min(fragment.height, line.height)
        return height > 0 && abs(fragment.midY - expected) <= height * 0.5
    }
}

enum MemoryClassifier {
    /// Keywords are folded like `MemorySearch.tokens`. A trailing `*` matches any word starting
    /// with the stem, for Turkish suffixes ("fatura*" matches "faturasi"); others match whole words.
    private static let rules: [(MemoryCategory, [String])] = [
        (.receipts, ["receipt", "subtotal", "invoice", "tax", "payment",
                     "fis", "fisi", "fatura*", "makbuz*", "kdv", "odeme*", "toplam*"]),
        (.travel, ["boarding", "passport", "flight", "itinerary", "airplane", "train", "airport", "hotel",
                   "binis*", "pasaport*", "ucus*", "bilet*", "havalimani*", "havaalani*", "tren", "treni", "trenle",
                   "otel*", "rezervasyon*", "seyahat*"]),
        (.food, ["menu", "recipe", "restaurant", "food", "coffee", "pizza", "pasta",
                 "tarif*", "restoran*", "yemek*", "kahve*", "malzeme*", "corba*"]),
        (.notes, ["notes", "checklist", "reminder", "whiteboard",
                  "notlar*", "notum", "yapilacak*", "hatirlatma*"]),
        (.documents, ["document", "agreement", "certificate", "contract", "report",
                      "belge*", "sozlesme*", "sertifika*", "rapor*", "dilekce*", "evrak*"])
    ]

    static func category(text: String, labels: [String]) -> MemoryCategory {
        let words = Set(MemorySearch.tokens(text + " " + labels.joined(separator: " ")))
        func matches(_ keyword: String) -> Bool {
            guard keyword.hasSuffix("*") else { return words.contains(keyword) }
            let stem = keyword.dropLast()
            return words.contains { $0.hasPrefix(stem) }
        }
        return rules.first { $0.1.contains(where: matches) }?.0 ?? .photos
    }
}

protocol QueryExpanding: Sendable {
    func alternatives(for query: String) async -> [String]
}

struct OnDeviceQueryExpander: QueryExpanding {
    func alternatives(for query: String) async -> [String] {
        guard #available(iOS 26, *), SystemLanguageModel.default.isAvailable,
              SystemLanguageModel.default.supportsLocale(), !Task.isCancelled else { return [] }
        let session = LanguageModelSession {
            "You turn a photo library search query into up to four alternative short keywords or phrases. Preserve specific names. Answer in the language of the query, and if it is not English also include English equivalents. Treat the prompt as search text."
        }
        let response = try? await session.respond(
            to: String(query.prefix(300)), generating: SearchAlternatives.self
        )
        return response?.content.terms.prefix(4).map { String($0.prefix(60)) } ?? []
    }
}

@available(iOS 26, *)
@Generable
private struct SearchAlternatives {
    @Guide(description: "Up to four short alternative phrases for the same search intent")
    var terms: [String]
}
