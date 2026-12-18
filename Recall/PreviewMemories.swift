import SwiftData
import UIKit

enum PreviewMemories {
    @MainActor
    static func insert(into context: ModelContext) throws {
        let turkish = Locale.preferredLanguages.first?.hasPrefix("tr") == true
        let samples = turkish ? turkishSamples : englishSamples
        for (index, sample) in samples.enumerated() {
            let (title, note, text, tags, category, color, favorite) = sample
            let image = makeImage(text, color: color)
            context.insert(Memory(title: title, notes: note, tags: tags, extractedText: text,
                                  category: category, imageData: image, thumbnailData: image,
                                  createdAt: .now.addingTimeInterval(Double(-index) * 86_400),
                                  isFavorite: favorite))
        }
        try context.save()
    }

    private typealias Sample = (String, String, String, [String], MemoryCategory, UIColor, Bool)

    /// Used when the interface is Turkish, for Turkish App Store screenshots.
    private static let turkishSamples: [Sample] = [
        ("Lizbon Biniş Kartı", "Havalimanında lazım olacak.",
         "LISBON AIR\nUçuş LA 214 · Kapı 12\nIST → LIS · 08:45", ["Portekiz", "havalimanı"], .travel, .systemIndigo, true),
        ("Köşe Kafe Fişi", "Cumartesi pazarından sonra kahvaltı.",
         "KÖŞE KAFE\n2 Filtre Kahve   80,00\nIspanaklı Börek   95,00\nARA TOPLAM   175,00", ["kahve", "hafta sonu"], .receipts, .systemTeal, false),
        ("Limonlu Kekikli Makarna", "Tarif kutusundan hızlı bir akşam yemeği.",
         "LİMONLU MAKARNA\nLimon kabuğu, kekik ve\nzeytinyağı ekleyin.", ["akşam yemeği", "tarif"], .food, .systemOrange, false),
        ("Stüdyo Kontrol Listesi", "Gelecek haftaki çekim için fikirler.",
         "STÜDYO LİSTESİ\nFon · Piller · Işık ölçer", ["stüdyo", "planlama"], .notes, .systemPurple, false)
    ]

    private static let englishSamples: [Sample] = [
            ("Lisbon Boarding Pass", "Keep this for the airport.",
             "LISBON AIR\nFlight LA 214 · Gate 12\nIST → LIS · 08:45", ["Portugal", "airport"], .travel, .systemIndigo, true),
            ("Corner Café Receipt", "Breakfast after the Saturday market.",
             "CORNER CAFÉ\n2 Flat Whites   8.00\nSpinach Pastry   5.50\nSubtotal   13.50", ["coffee", "weekend"], .receipts, .systemTeal, false),
            ("Lemon & Thyme Pasta", "A quick dinner from the recipe box.",
             "LEMON & THYME PASTA\nAdd lemon zest, thyme, and olive oil.\nToss with warm pasta.", ["dinner", "recipe"], .food, .systemOrange, false),
            ("Studio Checklist", "Ideas for next week’s shoot.",
             "STUDIO CHECKLIST\nBackdrop · Batteries · Light meter", ["studio", "planning"], .notes, .systemPurple, false)
    ]

    @MainActor
    static func makeImage(_ text: String, color: UIColor) -> Data {
        let size = CGSize(width: 540, height: 420)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { renderer in
            color.withAlphaComponent(0.25).setFill()
            renderer.fill(CGRect(origin: .zero, size: size))
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(x: 48, y: 46, width: 444, height: 328),
                         cornerRadius: 18).fill()
            color.setFill()
            UIBezierPath(roundedRect: CGRect(x: 76, y: 80, width: 74, height: 9),
                         cornerRadius: 4).fill()
            (text as NSString).draw(in: CGRect(x: 76, y: 130, width: 390, height: 220), withAttributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 26, weight: .semibold),
                .foregroundColor: UIColor.black
            ])
        }
    }
}
