import SwiftData
import SwiftUI

struct DashboardView: View {
    let memories: [Memory]
    let onAdd: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                RecallHero(onboarding: false)
                if memories.isEmpty {
                    ContentUnavailableView {
                        Label("Start Your Library", systemImage: "photo.on.rectangle.angled")
                    } description: {
                        Text("Add a receipt, a note, or a moment worth keeping.")
                    } actions: {
                        Button("Add First Memory", action: onAdd)
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    collections
                    recent
                }
            }
            .padding(20)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .background(RecallDesign.background)
    }

    private var collections: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Smart Collections").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType.isAccessibilitySize ? 270 : 146),
                                         spacing: 12)], spacing: 12) {
                ForEach(MemoryCategory.allCases) { category in
                    let count = memories.filter { $0.category == category }.count
                    NavigationLink(value: category) {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: category.symbol)
                                .font(.title3)
                                .foregroundStyle(category.tint)
                                .padding(10)
                                .background(category.tint.opacity(0.13), in: .rect(cornerRadius: 12))
                                .accessibilityHidden(true)
                            Text(category.title).font(.headline)
                            Text(count.formatted())
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Memories: \(count)")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(RecallDesign.surface, in: .rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("collection.\(category.rawValue)")
                }
            }
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent Memories").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                NavigationLink("See All", value: LibraryRoute.all)
                    .font(.subheadline.weight(.semibold))
            }
            VStack(spacing: 0) {
                ForEach(memories.prefix(5)) { memory in
                    NavigationLink(value: memory) {
                        MemoryRow(memory: memory).padding(.horizontal, 12).padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("memory.\(memory.title)")
                    if memory.id != memories.prefix(5).last?.id {
                        Divider().padding(.leading, 82)
                    }
                }
            }
            .background(RecallDesign.surface, in: .rect(cornerRadius: 18))
        }
    }
}

enum LibraryRoute: Hashable { case all }

struct MemoryList: View {
    let memories: [Memory]
    let emptyTitle: LocalizedStringKey
    let emptyIcon: String
    let emptyMessage: LocalizedStringKey

    var body: some View {
        if memories.isEmpty {
            ContentUnavailableView(emptyTitle, systemImage: emptyIcon, description: Text(emptyMessage))
        } else {
            List(memories) { memory in
                NavigationLink(value: memory) { MemoryRow(memory: memory) }
                    .accessibilityIdentifier("memory.\(memory.title)")
            }
        }
    }
}

struct SearchView: View {
    let memories: [Memory]
    let expander: any QueryExpanding
    @State private var query = ""
    @State private var expansion: Expansion?
    @State private var isExpanding = false

    private struct Expansion {
        let query: String
        let terms: [String]
    }

    private var cleanQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func matches(_ query: String, alternatives: [String] = []) -> [Memory] {
        memories.compactMap { memory -> (Memory, Int)? in
            let score = MemorySearch.score(.init(memory), query: query, alternatives: alternatives)
            return score > 0 ? (memory, score) : nil
        }
        .sorted {
            if $0.1 != $1.1 { return $0.1 > $1.1 }
            return $0.0.createdAt > $1.0.createdAt
        }
        .map(\.0)
    }

    var body: some View {
        let current = cleanQuery
        return Group {
            if current.isEmpty {
                ContentUnavailableView("Search Your Memories", systemImage: "magnifyingglass",
                                       description: Text("Try a title, a tag, or a phrase from an image."))
            } else if isExpanding && matches(current).isEmpty {
                ProgressView("Looking for related memories…")
            } else {
                MemoryList(memories: matches(current, alternatives: expansion?.query == current ? expansion?.terms ?? [] : []),
                           emptyTitle: "No Matching Memories", emptyIcon: "magnifyingglass",
                           emptyMessage: "Try a different word or a shorter phrase.")
            }
        }
        .navigationTitle("Search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Search memories")
        .task(id: current) {
            isExpanding = false
            expansion = nil
            guard !current.isEmpty, !memories.isEmpty, matches(current).isEmpty else { return }
            isExpanding = true
            do {
                try await Task.sleep(for: .milliseconds(300))
                let terms = await expander.alternatives(for: current)
                try Task.checkCancellation()
                expansion = Expansion(query: current, terms: terms)
                isExpanding = false
            } catch {
                // The replacement task manages the visible state for the new query.
            }
        }
    }
}

extension View {
    func memoryDestinations(model: LibraryViewModel) -> some View {
        modifier(MemoryDestinations(model: model))
    }
}

private struct MemoryDestinations: ViewModifier {
    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]
    let model: LibraryViewModel

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: Memory.self) { memory in
                MemoryDetailView(memory: memory, model: model)
            }
            .navigationDestination(for: MemoryCategory.self) { category in
                MemoryList(memories: memories.filter { $0.category == category },
                           emptyTitle: "No Memories Yet", emptyIcon: category.symbol,
                           emptyMessage: "Memories in this collection will appear here.")
                    .navigationTitle(Text(category.title))
            }
            .navigationDestination(for: LibraryRoute.self) { _ in
                MemoryList(memories: memories, emptyTitle: "No Memories Yet",
                           emptyIcon: "photo", emptyMessage: "Add a photo or scan to start your library.")
                    .navigationTitle("All Memories")
            }
    }
}
