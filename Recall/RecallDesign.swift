import SwiftUI

enum RecallDesign {
    static let accent = Color.accentColor
    static let ink = Color(red: 0.10, green: 0.15, blue: 0.30)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let background = Color(uiColor: .systemGroupedBackground)
}

extension MemoryCategory {
    var tint: Color {
        switch self {
        case .receipts: .teal
        case .documents: .indigo
        case .travel: .blue
        case .food: .orange
        case .notes: .purple
        case .photos: .pink
        }
    }
}

struct RecallHero: View {
    let onboarding: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "viewfinder")
                .font(.title.weight(.semibold))
                .padding(12)
                .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            Group {
                if onboarding {
                    Text("Your visual memory")
                } else {
                    Text("Remember what you see")
                }
            }
            .font(.largeTitle.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
            if onboarding {
                Text("Save the details you want to find again.")
            } else {
                Text("Capture a photo or scan a document. Remino makes the words inside searchable.")
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background {
            RoundedRectangle(cornerRadius: 26)
                .fill(LinearGradient(colors: [RecallDesign.ink, Color(red: 0.24, green: 0.23, blue: 0.53)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }
}

struct OnboardingView: View {
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text("Remino")
                    .font(.headline)
                    .foregroundStyle(RecallDesign.accent)
                RecallHero(onboarding: true)
                feature("Capture anything", detail: "Take a photo, scan a page, or import from Photos.",
                        icon: "camera")
                feature("Find the words inside", detail: "Search a receipt, a handwritten note, or a travel plan.",
                        icon: "text.magnifyingglass")
                feature("Private by design", detail: "Remino reads your images on this device. Your library syncs only through your own iCloud.",
                        icon: "lock.shield")
                Button(action: onContinue) {
                    Text("Get Started")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("onboarding.continue")
            }
            .padding(24)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(RecallDesign.background.ignoresSafeArea())
    }

    private func feature(_ title: LocalizedStringKey, detail: LocalizedStringKey,
                         icon: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(RecallDesign.accent)
                .frame(width: 32)
                .accessibilityHidden(true)
        }
    }
}

struct MemoryThumbnail: View {
    let memory: Memory

    var body: some View {
        GeometryReader { proxy in
            if let image = UIImage(data: memory.thumbnailData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            } else {
                memory.category.tint.opacity(0.15)
                    .overlay {
                        Image(systemName: memory.category.symbol)
                            .foregroundStyle(memory.category.tint)
                    }
            }
        }
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityHidden(true)
    }
}

struct MemoryRow: View {
    let memory: Memory

    var body: some View {
        HStack(spacing: 14) {
            MemoryThumbnail(memory: memory)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(memory.title).font(.headline)
                Text(memory.category.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if memory.isFavorite {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.pink)
                    .accessibilityLabel("Favorite")
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
