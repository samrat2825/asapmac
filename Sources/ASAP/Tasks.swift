import SwiftUI

struct Todo: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var done = false
}

/// My Tasks, kept in UserDefaults like the favourites.
@Observable final class Todos {
    static let shared = Todos()
    var items: [Todo] { didSet { store.set(try? JSONEncoder().encode(items), forKey: "tasks") } }
    @ObservationIgnored private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        items = store.data(forKey: "tasks").flatMap { try? JSONDecoder().decode([Todo].self, from: $0) } ?? []
    }

    var open: [Todo] { items.filter { !$0.done } }
    var done: [Todo] { items.filter(\.done) }

    /// New tasks go on top, next to where they were typed. A blank one is ignored.
    func add(_ title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { items.insert(Todo(title: title), at: 0) }
    }

    func toggle(_ id: Todo.ID) {
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].done.toggle() }
    }

    func remove(_ id: Todo.ID) { items.removeAll { $0.id == id } }
}

/// The card in Figma's 587 × 383; `k` scales it for the unscaled layer, where the text field lives.
struct TasksView: View {
    var k: CGFloat = 1
    var adding = false
    var done: () -> Void = {}
    var todos = Todos.shared
    @State private var title = ""
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ListCard(title: "My Tasks", k: k, adding: adding, close: done, save: save) {
            Text("\(todos.done.count)/\(todos.items.count)").font(.system(size: 20 * k)).foregroundStyle(.gray)
                .accessibilityLabel("\(todos.done.count) of \(todos.items.count) done")
        } content: {
            if adding {
                TextField("Type your task here", text: $title)
                    .textFieldStyle(.plain).font(.system(size: 20 * k)).focused($typing)
                    .onSubmit(save)
                    .frame(height: 62 * k)
                line
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(todos.open) { t in
                            // A new row starts up at the text field and slides down to its place.
                            row(t).transition(.asymmetric(insertion: .offset(y: -48 * k).combined(with: .opacity), removal: .opacity))
                        }
                        if !todos.done.isEmpty {
                            if !todos.open.isEmpty { line.padding(.vertical, 4 * k) }   // else it doubles the line above
                            ForEach(todos.done) { row($0) }
                        }
                        if todos.items.isEmpty {
                            Text("Nothing to do yet").font(.system(size: 16 * k)).foregroundStyle(.gray).padding(.top, 40 * k)
                        }
                    }
                    .padding(.vertical, 8 * k)
                }
                // Brings the new one into view if the list was scrolled down.
                .onChange(of: todos.items.first?.id) { _, id in
                    if adding, let id { withAnimation(still ? nil : .smooth(duration: 0.26)) { scroll.scrollTo(id) } }
                }
            }
        }
        .onAppear { typing = adding }
    }

    private var line: some View { ListLine() }

    /// Return and the Save button: keep what was typed and stay for the next one. With nothing typed, go back to the list.
    private func save() {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return done() }
        withAnimation(still ? nil : .smooth(duration: 0.26)) { todos.add(title) }
        title = ""
        typing = true
    }

    private func row(_ t: Todo) -> some View {
        HStack(spacing: 8 * k) {
            Text(t.title).font(.system(size: 20 * k, weight: .semibold)).lineLimit(1).strikethrough(t.done)
                .foregroundStyle(t.done ? .gray : .white)
            Spacer()
            // Only while adding: the list would otherwise grow for ever.
            if adding {
                Button { todos.remove(t.id) } label: { Image(systemName: "xmark").font(.system(size: 13 * k)).foregroundStyle(.gray) }
                    .buttonStyle(.plain).accessibilityLabel("Delete \(t.title)")
            }
            Button { todos.toggle(t.id) } label: {
                Image(systemName: t.done ? "checkmark.circle" : "circle").font(.system(size: 28 * k, weight: .light))
                    .foregroundStyle(t.done ? .gray : .white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(t.done ? "Mark \(t.title) not done" : "Mark \(t.title) done")
        }
        .frame(height: 48 * k)
    }
}

struct ListLine: View {
    var body: some View { Rectangle().fill(.white.opacity(0.25)).frame(height: 1) }
}

/// The black card of My Tasks and Presenter Notes: title, rule, then the feature's own rows.
struct ListCard<Trailing: View, Content: View>: View {
    let title: String
    var k: CGFloat = 1
    var adding = false
    var close: () -> Void = {}
    var save: () -> Void = {}
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 8 * k) {
            // While adding the card is outside the pad's window frame, so it brings the pills above it along.
            if adding {
                HStack {
                    pill("Esc to exit", action: close).keyboardShortcut(.cancelAction).opacity(0.5)
                    Spacer()
                    pill("Save", action: save)
                }
                .frame(width: 520 * k, height: 26 * k)
            }
            VStack(spacing: 0) {
                HStack {
                    Text(title).font(.system(size: 24 * k, weight: .bold))
                    Spacer()
                    trailing()
                }
                .frame(height: 58 * k)
                ListLine()
                content()
            }
            .padding(.horizontal, 33 * k).padding(.top, 18 * k).padding(.bottom, 12 * k)
            .frame(width: Layout.box.width * k, height: Layout.box.height * k)
            .background(.black, in: RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
        }
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 13 * k, weight: .bold)).foregroundStyle(.white)
                .padding(.horizontal, 10 * k).frame(height: 26 * k).background(.black, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
