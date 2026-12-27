import SwiftUI

/// A quick question, asked from the pad. The messages live in the view, so closing the card forgets them.
struct ChatView: View {
    var k: CGFloat = 1     // the card is in Figma's 587 × 383, drawn unscaled where the text field lives
    var close: () -> Void = {}
    @State private var messages: [Message] = []
    @State private var draft = ""
    @FocusState private var typing: Bool

    struct Message: Identifiable {
        let id = UUID()
        let mine: Bool
        let text: String
    }

    private var question: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 8 * k) {
            HStack {
                Button(action: close) {
                    Text("Esc to exit").font(.system(size: 13 * k, weight: .bold)).padding(.horizontal, 10 * k).frame(height: 26 * k).background(.black, in: Capsule())
                }
                .buttonStyle(.plain).keyboardShortcut(.cancelAction).opacity(0.5)
                Spacer()
            }
            .frame(width: 520 * k, height: 26 * k)
            VStack(spacing: 0) {
                if messages.isEmpty { empty } else { list }
                ListLine()
                input
            }
            .padding(.horizontal, 33 * k).padding(.bottom, 12 * k)
            .frame(width: Layout.box.width * k, height: Layout.box.height * k)
            .background(.black, in: RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onExitCommand(perform: close)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { typing = true } }   // once the panel takes keys
    }

    private var empty: some View {
        VStack(spacing: 8 * k) {
            Canvas { context, size in
                let box = MascotArt.head.boundingBox.insetBy(dx: -8, dy: -8)
                context.scaleBy(x: size.width / box.width, y: size.width / box.width)
                context.translateBy(x: -box.minX, y: -box.minY)
                context.fill(Path(MascotArt.head), with: .color(.gray))
                context.stroke(Path(MascotArt.head), with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 6, dash: [16, 10]))
                for part in [MascotArt.eyes(closed: false), MascotArt.mouth] { context.fill(Path(part), with: .color(.black)) }
            }
            .frame(width: 58 * k, height: 48 * k)
            .accessibilityHidden(true)
            Text("ASAP Chat").font(.system(size: 17 * k, weight: .bold))
            Text("This chat is temporary.\nNothing is saved. Ask freely.")
                .font(.system(size: 16 * k)).foregroundStyle(.gray).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 10 * k) {
                    ForEach(messages) { m in
                        Text(m.text).font(.system(size: 16 * k)).textSelection(.enabled)
                            .foregroundStyle(m.mine ? .white : .gray)
                            .padding(.horizontal, m.mine ? 12 * k : 0).padding(.vertical, m.mine ? 8 * k : 0)
                            .background(.white.opacity(m.mine ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 14 * k, style: .continuous))
                            .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
                            .id(m.id)
                    }
                }
                .padding(.vertical, 14 * k)
            }
            .onChange(of: messages.last?.id) { _, id in if let id { scroll.scrollTo(id, anchor: .bottom) } }
        }
        .frame(maxHeight: .infinity)
    }

    private var input: some View {
        HStack(spacing: 12 * k) {
            TextField("Type your quick question here", text: $draft)
                .textFieldStyle(.plain).font(.system(size: 20 * k)).focused($typing).onSubmit(send)
            Text("On-device").font(.system(size: 13 * k, weight: .semibold)).foregroundStyle(.gray)
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 16 * k, weight: .semibold)).foregroundStyle(.blue)
                    .frame(width: 36 * k, height: 36 * k).background(.blue.opacity(0.2), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Send")
        }
        .frame(height: 62 * k)
    }

    private func send() {
        guard !question.isEmpty else { return }
        // shortcut: no model yet; the reply comes from Apple's on-device model once the tools can build against it.
        messages += [Message(mine: true, text: question), Message(mine: false, text: "The model isn't connected yet.")]
        draft = ""
        typing = true
    }
}
