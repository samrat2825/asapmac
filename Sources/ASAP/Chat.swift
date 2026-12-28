import SwiftUI

/// A quick question, asked from the pad. The messages live in the view, so closing the card forgets them.
struct ChatView: View {
    var k: CGFloat = 1     // the card is in Figma's 587 × 383, drawn unscaled where the text field lives
    var close: () -> Void = {}
    @State private var messages: [Message] = []
    @State private var draft = ""
    @State private var ask: ((String) -> AsyncThrowingStream<String, Error>)?
    @State private var answering: Task<Void, Never>?
    @FocusState private var typing: Bool

    struct Message: Identifiable {
        let id = UUID()
        let mine: Bool
        var text: String
    }

    private var question: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 8 * k) {
            HStack {
                PillButton(k: k, action: close).keyboardShortcut(.cancelAction)
                Spacer()
            }
            .frame(width: 520 * k, height: 32 * k)
            VStack(spacing: 12 * k) {
                VStack(spacing: 12 * k) {
                    if messages.isEmpty { empty } else { list }
                    Theme.outline.frame(height: 1)
                }
                input
            }
            .padding(24 * k)
            .frame(width: Layout.box.width * k, height: Layout.box.height * k)
            .background(.black, in: RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onExitCommand(perform: close)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { typing = true } }   // once the panel takes keys
        .onDisappear { answering?.cancel() }
    }

    private var empty: some View {
        VStack(spacing: 12 * k) {
            if let mascot = Icons.chatMascot { Image(nsImage: mascot).resizable().frame(width: 73.651 * k, height: 59 * k).accessibilityHidden(true) }
            VStack(spacing: 0) {
                Text("ASAP Chat").font(Theme.font(16 * k, .medium)).frame(height: 24 * k)
                Text("This Chat is temporary and\nwe don’t use this data, Ask freely")
                    .font(Theme.font(14 * k)).foregroundStyle(Color(white: 0x71 / 255)).multilineTextAlignment(.center)
                    .lineSpacing(3 * k).padding(.vertical, 1.5 * k)   // Figma's 21 pt lines
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 12 * k) {
                    ForEach(messages) { m in
                        ChatRow(text: markdown(m.text), mine: m.mine, done: answering == nil || m.id != messages.last?.id, k: k).id(m.id)
                    }
                }
            }
            .scrollIndicators(.never)
            .defaultScrollAnchor(.bottom)   // a short chat sits on the line, not at the top
            .onChange(of: messages.last?.text) { if let id = messages.last?.id { scroll.scrollTo(id, anchor: .bottom) } }
        }
        .frame(maxHeight: .infinity)
    }

    private var input: some View {
        HStack(alignment: .bottom, spacing: 12 * k) {
            TextField("Type your Quick question here", text: $draft, prompt: Text("Type your Quick question here").foregroundStyle(Color(white: 0x71 / 255)), axis: .vertical)
                .lineLimit(1...4)   // then it scrolls
                .textFieldStyle(.plain).font(Theme.font(16 * k, .medium)).focused($typing).onSubmit(send)
                .onKeyPress(keys: [.return]) { press in
                    // Through the field editor, so the line breaks at the cursor, not at the end.
                    guard press.modifiers.contains(.shift), let editor = NSApp.currentEvent?.window?.firstResponder as? NSTextView else { return .ignored }
                    editor.insertNewlineIgnoringFieldEditor(nil)
                    return .handled
                }
                .frame(minHeight: 36 * k)
            Text("On device").font(Theme.font(14 * k)).foregroundStyle(Color(white: 0x8E / 255)).frame(height: 36 * k)
            Button(action: send) {
                Group { if let icon = Icons.send { Image(nsImage: icon).resizable().frame(width: 20 * k, height: 20 * k) } }
                    .frame(width: 36 * k, height: 36 * k).background(Color(red: 0x22 / 255, green: 0x7B / 255, blue: 1).opacity(messages.isEmpty ? 0.2 : 0.1), in: Circle())
            }
            .buttonStyle(.plain).disabled(answering != nil)
            .accessibilityLabel("Send")
        }
    }

    private func send() {
        guard !question.isEmpty, answering == nil else { return }   // one question at a time
        let asked = question, ask = ask ?? Assistant.conversation()
        self.ask = ask
        messages += [Message(mine: true, text: asked), Message(mine: false, text: "…")]
        let reply = messages.count - 1
        draft = ""
        typing = true
        answering = Task { @MainActor in
            do {
                for try await text in ask(asked) { messages[reply].text = text }
            } catch {
                messages[reply].text = error.localizedDescription
            }
            answering = nil
        }
    }

    /// The model writes bold and code in Markdown; anything that does not parse is shown as it came.
    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}

/// One turn of the conversation, as drawn in Figma: the question on the right; the reply beside the mascot, with a button to copy it.
struct ChatRow: View {
    let text: AttributedString
    let mine: Bool
    var done = true     // a reply still streaming has nothing to copy yet
    var k: CGFloat = 1

    var body: some View {
        HStack(alignment: .bottom, spacing: 8 * k) {
            if mine {
                Spacer(minLength: 60 * k)
                bubble(Theme.line, square: .bottomTrailing)
            } else {
                if let mascot = Icons.chatMascot { Image(nsImage: mascot).resizable().frame(width: 40 * k, height: 32 * k).accessibilityHidden(true) }
                bubble(Color(red: 0x22 / 255, green: 0x7B / 255, blue: 1).opacity(0.2), square: .bottomLeading)
                    .layoutPriority(1)   // or it wraps at half the row, sharing it with the spacer
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(String(text.characters), forType: .string)
                } label: {
                    Group { if let icon = Icons.copy { Image(nsImage: icon).resizable().frame(width: 16 * k, height: 16 * k) } }
                        .frame(width: 24 * k, height: 24 * k).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Copy").opacity(done ? 1 : 0).disabled(!done)
                Spacer(minLength: 0)
            }
        }
    }

    private func bubble(_ fill: Color, square: Alignment) -> some View {
        let r = 16 * k
        return Text(text).font(Theme.font(16 * k, .medium)).foregroundStyle(.white).textSelection(.enabled)
            .lineSpacing(3.6 * k).padding(.vertical, 1.8 * k)   // Figma's 24 pt lines
            .padding(r)
            .background(fill, in: UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: square == .bottomLeading ? 0 : r,
                                                         bottomTrailingRadius: square == .bottomTrailing ? 0 : r, topTrailingRadius: r))
    }
}
