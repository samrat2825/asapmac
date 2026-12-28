import SwiftUI
import AppKit

/// Presenter Notes, on the back of the pad like My Tasks: the cue cards in order. The pad is left out of screen
/// captures, but a display may still be shared in ways that include it.
struct NotesView: View {
    var k: CGFloat = 1
    var adding = false
    var done: () -> Void = {}
    @AppStorage("presenterNotes.text") private var text = ""
    @AppStorage("presenterNotes.size") private var size = 22.0
    @State private var entry = ""
    @State private var editing: Int?      // the card in the field, nil for a new one
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let cards = CueCards.pages(text).filter { !$0.isEmpty }
        ListCard(title: "Presenter Notes", k: k, adding: adding, close: done, save: save) {
            HStack(spacing: 14 * k) {
                sizeButton("textformat.size.smaller", "Smaller text", -2)
                sizeButton("textformat.size.larger", "Larger text", 2)
            }
        } content: {
            if adding {
                // Return saves; ⌥Return starts a new line.
                TextField("Type your note here", text: $entry, axis: .vertical)
                    .textFieldStyle(.plain).font(Theme.font(20 * k)).lineLimit(1...3).focused($typing)
                    .onSubmit(save)
                    .padding(.vertical, 14 * k)
                ListLine()
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(cards.enumerated()), id: \.offset) { i, card in
                            if i > 0 { ListLine().opacity(0.5) }
                            row(i, card).id(i).transition(.move(edge: .top).combined(with: .opacity))
                        }
                        if cards.isEmpty {
                            Text("No notes yet").font(Theme.font(16 * k)).foregroundStyle(.gray).padding(.top, 40 * k)
                        }
                    }
                    .padding(.vertical, 8 * k)
                }
                .scrollIndicators(.never)
                .onChange(of: cards.count) { old, new in
                    if new > old { withAnimation(still ? nil : .smooth(duration: 0.26)) { scroll.scrollTo(new - 1) } }
                }
            }
        }
        .onAppear { typing = adding }
    }

    private func row(_ i: Int, _ card: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12 * k) {
            Text("\(i + 1)").font(Theme.font(14 * k)).monospacedDigit().foregroundStyle(.gray)
            Text(verbatim: card).font(Theme.font(size * k, .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
            if adding {
                icon("pencil", "Edit note \(i + 1)") { entry = card; editing = i; typing = true }
                icon("xmark", "Delete note \(i + 1)") { text = CueCards.removing(i, from: text); editing = nil; entry = "" }
            }
        }
        .padding(.vertical, 10 * k)
    }

    private func icon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 14 * k)).foregroundStyle(.gray) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func sizeButton(_ symbol: String, _ label: String, _ step: Double) -> some View {
        Button { size = min(max(size + step, 14), 44) } label: { Image(systemName: symbol).font(.system(size: 20 * k)).foregroundStyle(.gray) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    /// Return and the Save button: keep what was typed and stay for the next one. With nothing typed, go back to the list.
    private func save() {
        if entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return done() }
        withAnimation(still ? nil : .smooth(duration: 0.26)) { text = CueCards.saving(entry, at: editing, in: text) }
        entry = ""
        editing = nil
        typing = true
    }
}

enum CueCards {
    static func pages(_ text: String) -> [String] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
        let groups = lines.split { $0.trimmingCharacters(in: .whitespaces) == "---" }
        let cards: [String] = groups.map { $0.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return cards.isEmpty ? [""] : cards
    }

    /// The notes with `entry` added at the end, or in place of card `i`. A blank entry changes nothing.
    static func saving(_ entry: String, at i: Int?, in text: String) -> String {
        guard !entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return text }
        var cards = pages(text).filter { !$0.isEmpty }
        if let i, cards.indices.contains(i) { cards[i] = entry } else { cards.append(entry) }
        return cards.joined(separator: "\n---\n")
    }

    static func removing(_ i: Int, from text: String) -> String {
        var cards = pages(text).filter { !$0.isEmpty }
        if cards.indices.contains(i) { cards.remove(at: i) }
        return cards.joined(separator: "\n---\n")
    }
}
