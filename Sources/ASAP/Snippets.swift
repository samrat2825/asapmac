import SwiftUI
import AppKit

/// Snippets on the pad, with the pills and rows of Deck Notes. Type to narrow the list, Return or a click pastes
/// into the app behind. It is drawn unscaled and holds the keyboard throughout, for the search and the form.
struct SnippetsView: View {
    var k: CGFloat = 1
    let close: () -> Void
    let insert: (Snippet) -> Void
    @State private var query = ""
    @State private var draft: Snippet?          // the form is up while there is one
    @State private var confirming: Snippet.ID?  // in use, so deleting it takes a second click
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var still

    private enum Field { case search, name, text }
    private static let editIcon = Icons.load("notes-edit")
    private static let trashIcon = Icons.load("contacts-trash")
    private static let dim = Color(white: 0x71 / 255)

    private var all: [Snippet] { Store.shared.config.snippets }
    private var adding: Bool { draft != nil }
    private var matches: [Snippet] { adding ? all : Snippet.matching(query, in: all) }

    var body: some View {
        VStack(spacing: 12 * k) {
            // The form's card brings its own pills; the list has these, where My Tasks has them.
            if !adding {
                HStack {
                    PillButton(k: k, action: close).keyboardShortcut(.cancelAction)
                    Spacer()
                    PillButton(title: "Add Snippets", k: k, fill: .black) { open(Snippet(title: "", text: "")) }
                }
                .frame(width: 520 * k, height: 32 * k)
            }
            ListCard(title: "Snippets", k: k, adding: adding, close: back, save: save, trailing: { EmptyView() }) {
                if adding {
                    form
                    if !all.isEmpty { ListLine() }
                } else {
                    input("Search, then press Enter.", $query, .search)
                        .onSubmit { if let first = matches.first { insert(first) } }
                }
                list
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focus = .search } }   // once the panel takes keys
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 8 * k) {
            input("Name", field(\.title), .name).onSubmit { focus = .text }
            // Return starts a new line, so ⌘Return saves.
            TextEditor(text: field(\.text))
                .font(Theme.font(16 * k)).scrollContentBackground(.hidden).focused($focus, equals: .text)
                .padding(8 * k).frame(height: 130 * k)
                .background(Theme.line, in: RoundedRectangle(cornerRadius: 12 * k, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if (draft?.text ?? "").isEmpty {
                        Text("Text to paste. ⌘ Return saves.").font(Theme.font(16 * k)).foregroundStyle(Self.dim)
                            .padding(.horizontal, 13 * k).padding(.vertical, 8 * k).allowsHitTesting(false)
                    }
                }
                .accessibilityLabel("Text to paste")
                .onKeyPress(.escape) { back(); return .handled }   // the editor may take Esc before the pill does
            Button("Save", action: save).keyboardShortcut(.return, modifiers: .command).frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 16 * k) {
                ForEach(matches) { s in row(s) }
                if matches.isEmpty && !adding {
                    Text(all.isEmpty ? "No snippets yet" : "Nothing matches").font(Theme.font(14 * k)).foregroundStyle(Self.dim).padding(.top, 40 * k)
                }
            }
            .padding(.bottom, 44 * k)   // the last row can be scrolled clear of the fade
        }
        .scrollIndicators(.never)
    }

    private func row(_ s: Snippet) -> some View {
        HStack(spacing: 8 * k) {
            Button { adding ? open(s) : insert(s) } label: {
                VStack(alignment: .leading, spacing: 2 * k) {
                    Text(s.title).font(Theme.font(20 * k, .medium)).lineLimit(1)
                    Text(s.text).font(Theme.font(13 * k)).lineLimit(1).foregroundStyle(Theme.dim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            circle("Edit \(s.title)", { open(s) }) { symbol(Self.editIcon, "pencil") }
            if confirming == s.id {
                // Its shapes go too, so it asks, as deleting a card does.
                Button { remove(s) } label: {
                    Text("Confirm delete").font(Theme.font(13 * k, .semibold)).padding(.horizontal, 10 * k)
                        .frame(height: 32 * k).background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Also removes " + Store.shared.config.uses(ofSnippet: s.id).joined(separator: ", "))
            } else {
                circle("Delete \(s.title)", {
                    if Store.shared.config.uses(ofSnippet: s.id).isEmpty { remove(s) } else { confirming = s.id }
                }) { symbol(Self.trashIcon, "trash") }
            }
        }
    }

    private func input(_ prompt: String, _ text: Binding<String>, _ field: Field) -> some View {
        TextField(prompt, text: text, prompt: Text(prompt).foregroundStyle(Self.dim))
            .labelsHidden().textFieldStyle(.plain).font(Theme.font(20 * k, .medium)).focused($focus, equals: field)
    }

    private func field(_ path: WritableKeyPath<Snippet, String>) -> Binding<String> {
        Binding(get: { draft?[keyPath: path] ?? "" }, set: { draft?[keyPath: path] = $0 })
    }

    private func circle(_ label: String, _ action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) { content().frame(width: 32 * k, height: 32 * k).background(Theme.line, in: Circle()).contentShape(Circle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }

    /// A Figma icon, or the system symbol in a bare `swift run`.
    @ViewBuilder private func symbol(_ icon: NSImage?, _ fallback: String) -> some View {
        Group {
            if let icon { Image(nsImage: icon).resizable() }
            else { Image(systemName: fallback).resizable().scaledToFit().foregroundStyle(.gray) }
        }
        .frame(width: 16 * k, height: 16 * k)
    }

    private func open(_ s: Snippet) {
        draft = s
        confirming = nil
        // A turn later, once the field is there.
        DispatchQueue.main.async {
            focus = .name
            // Focusing selects everything, and the next key would replace the name: put the cursor at the end.
            DispatchQueue.main.async { (NSApp.windows.first(where: \.isKeyWindow)?.firstResponder as? NSTextView)?.moveToEndOfDocument(nil) }
        }
    }

    private func back() {
        draft = nil
        DispatchQueue.main.async { focus = .search }
    }

    /// ⌘Return and the Save pill: keep it and stay for the next one. With nothing typed, go back to the list.
    private func save() {
        guard let s = draft else { return }
        let blank = { (t: String) in t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if blank(s.title) && blank(s.text) { return back() }
        // Half filled: go to what is missing.
        if blank(s.title) { focus = .name; return }
        if blank(s.text) { focus = .text; return }
        withAnimation(still ? nil : .smooth(duration: 0.26)) {
            if let i = all.firstIndex(where: { $0.id == s.id }) { Store.shared.config.snippets[i] = s }
            else { Store.shared.config.snippets.append(s) }
        }
        draft = Snippet(title: "", text: "")
        focus = .name
    }

    private func remove(_ s: Snippet) {
        confirming = nil
        if draft?.id == s.id { draft = Snippet(title: "", text: "") }
        withAnimation(still ? nil : .smooth(duration: 0.26)) { Store.shared.config.removeSnippet(s.id) }
    }
}
