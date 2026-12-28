import SwiftUI
import AppKit

/// Deck Notes, on the back of the pad like My Tasks: the cue cards in order. The pad is left out of screen
/// captures, but a display may still be shared in ways that include it.
struct NotesView: View {
    var k: CGFloat = 1
    var adding = false
    var editing: Int?     // the card the form opens on, nil for a new one
    var edit: (Int) -> Void = { _ in }
    var done: () -> Void = {}
    @AppStorage("presenterNotes.text") private var text = ""
    @AppStorage("presenterNotes.size") private var size = 16.0
    @State private var entry = ""
    @State private var target: Int?       // the card in the field, nil for a new one
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    private static let emptyIcon = Icons.load("notes-empty")
    private static let editIcon = Icons.load("notes-edit")
    private static let trashIcon = Icons.load("contacts-trash")   // the same drawing as the notes' one
    private static let dim = Color(hex: 0x717171)

    var body: some View {
        let cards = CueCards.pages(text).filter { !$0.isEmpty }
        ListCard(title: "Deck Notes", k: k, adding: adding, close: done, save: save) {
            HStack(spacing: 8 * k) {
                sizeButton(12, "Smaller text", -2)
                sizeButton(16, "Larger text", 2)
            }
        } content: {
            if adding {
                // Return saves; ⌥Return starts a new line.
                TextField("Note", text: $entry, prompt: Text("Type and press Enter to add notes.").foregroundStyle(Self.dim), axis: .vertical)
                    .labelsHidden().textFieldStyle(.plain).font(Theme.font(20 * k, .medium)).lineLimit(1...3).focused($typing)
                    .onSubmit(save)
                if !cards.isEmpty { ListLine() }
            }
            if cards.isEmpty && !adding {
                VStack(spacing: 12 * k) {
                    symbol(Self.emptyIcon, "note.text", 40)
                    Text("No notes yet").font(Theme.font(14 * k)).foregroundStyle(Self.dim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 24 * k)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: 16 * k) {
                            ForEach(Array(cards.enumerated()), id: \.offset) { i, card in
                                row(i, card).id(i).transition(.move(edge: .top).combined(with: .opacity))
                            }
                        }
                        .padding(.bottom, 44 * k)   // the last row can be scrolled clear of the fade
                    }
                    .scrollIndicators(.never)
                    .onChange(of: cards.count) { old, new in
                        if new > old { withAnimation(still ? nil : .smooth(duration: 0.26)) { scroll.scrollTo(new - 1) } }
                    }
                }
            }
        }
        .onAppear {
            typing = adding
            let cards = CueCards.pages(text).filter { !$0.isEmpty }
            if let editing, cards.indices.contains(editing) {
                entry = cards[editing]; target = editing
                // Focusing selects everything, and the next key would replace the note: put the cursor at the end.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { (NSApp.windows.first(where: \.isKeyWindow)?.firstResponder as? NSTextView)?.moveToEndOfDocument(nil) }
            }
        }
    }

    private func row(_ i: Int, _ card: String) -> some View {
        HStack(spacing: 12 * k) {
            // Figma clips a note to two lines; these are read while presenting, so the whole of it shows.
            Text(verbatim: card).font(Theme.font(size * k, .medium))
                .lineSpacing(0.225 * size * k).padding(.vertical, 0.1125 * size * k)   // lines 1.5 times the size
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8 * k) {
                circle("Edit note \(i + 1)", action: {
                    if adding { entry = card; target = i; typing = true } else { edit(i) }
                }) { symbol(Self.editIcon, "pencil", 16) }
                circle("Delete note \(i + 1)", action: {
                    text = CueCards.removing(i, from: text); target = nil; entry = ""
                }) { symbol(Self.trashIcon, "trash", 16) }
            }
        }
    }

    /// A Figma icon, or the system symbol in a bare `swift run`.
    @ViewBuilder private func symbol(_ icon: NSImage?, _ fallback: String, _ side: CGFloat) -> some View {
        Group {
            if let icon { Image(nsImage: icon).resizable() }
            else { Image(systemName: fallback).resizable().scaledToFit().foregroundStyle(.gray) }
        }
        .frame(width: side * k, height: side * k)
    }

    private func circle(_ label: String, action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) { content().frame(width: 32 * k, height: 32 * k).background(Theme.line, in: Circle()).contentShape(Circle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func sizeButton(_ points: CGFloat, _ label: String, _ step: Double) -> some View {
        circle(label, action: { size = min(max(size + step, 14), 44) }) { Text("A").font(Theme.font(points * k, .bold)) }
    }

    /// Return and the Save button: keep what was typed and stay for the next one. With nothing typed, go back to the list.
    private func save() {
        if entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return done() }
        withAnimation(still ? nil : .smooth(duration: 0.26)) { text = CueCards.saving(entry, at: target, in: text) }
        entry = ""
        target = nil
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
