import SwiftUI
import AppKit

/// The back of the pad: the cue cards. Always covered to begin with. The pad is left out of screen captures,
/// but a display may still be shared in ways that include it.
struct NotesBack: View {
    var editing: (Bool) -> Void = { _ in }
    let close: () -> Void
    @State private var revealed = false

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button("Close", action: close)
                Spacer()
                if revealed {
                    Text("Visible in full-screen shares").font(.caption).foregroundStyle(.gray)
                    Button("Cover") { revealed = false; editing(false) }
                }
            }
            if revealed {
                PresenterNotes(editingChanged: editing)
            } else {
                Spacer()
                Image(systemName: "rectangle.on.rectangle").font(.largeTitle)
                Text("Check what you’re sharing").font(.headline)
                Text("Share only your slides or browser tab. Anyone viewing this display may see this panel.")
                    .multilineTextAlignment(.center)
                Button("Reveal") { revealed = true }
                Spacer()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.92), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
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
}

struct PresenterNotes: View {
    var editingChanged: (Bool) -> Void = { _ in }   // the pad takes the keyboard only while editing
    @AppStorage("presenterNotes.text") private var text = ""
    @AppStorage("presenterNotes.size") private var size = 22.0
    @State private var editing = false
    @State private var index = 0

    var body: some View {
        if editing {
            Text("Put --- on its own line between cards. Edits save locally.")
                .font(.caption)
            TextEditor(text: $text).font(.body)
            Button("Done") {
                index = min(index, CueCards.pages(text).count - 1)
                editing = false
                editingChanged(false)
            }
        } else {
            let cards = CueCards.pages(text)
            let page = min(index, cards.count - 1)
            HStack {
                Button("Edit") { editing = true; editingChanged(true) }
                Spacer()
                Stepper("Size \(Int(size))", value: $size, in: 14...44, step: 2)
            }
            ScrollView {
                Text(verbatim: cards[page].isEmpty ? "Choose Edit to write your first cue." : cards[page])
                    .font(.system(size: CGFloat(size)))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .id(page)
            .frame(maxHeight: .infinity)
            HStack {
                Button("Previous") { index = page - 1 }.disabled(page == 0)
                Spacer()
                Text("\(page + 1) / \(cards.count)").monospacedDigit()
                Spacer()
                Button("Next") { index = page + 1 }.disabled(page == cards.count - 1)
            }
        }
    }
}
