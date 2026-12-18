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
            let recognize = VNRecognizeTextRequest()
            recognize.recognitionLevel = .accurate
            recognize.automaticallyDetectsLanguage = true
            let classify = VNClassifyImageRequest()
            let handler = VNImageRequestHandler(cgImage: image)
            // Each request can fail independently on devices with limited Vision support.
            try? handler.perform([recognize])
            try Task.checkCancellation()
            try? handler.perform([classify])
            let text = recognize.results?.compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n") ?? ""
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
