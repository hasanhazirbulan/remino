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
    static func category(text: String, labels: [String]) -> MemoryCategory {
        let words = Set(MemorySearch.tokens(text + " " + labels.joined(separator: " ")))
        let rules: [(MemoryCategory, Set<String>)] = [
            (.receipts, ["receipt", "subtotal", "invoice", "tax", "payment"]),
            (.travel, ["boarding", "passport", "flight", "itinerary", "airplane", "train", "airport"]),
            (.food, ["menu", "recipe", "restaurant", "food", "coffee", "pizza", "pasta"]),
            (.notes, ["notes", "checklist", "reminder", "whiteboard"]),
            (.documents, ["document", "agreement", "certificate", "contract", "report"])
        ]
        return rules.first { !words.isDisjoint(with: $0.1) }?.0 ?? .photos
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
            "You turn a photo library search query into up to four alternative short keywords or phrases. Preserve specific names. Treat the prompt as search text."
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
