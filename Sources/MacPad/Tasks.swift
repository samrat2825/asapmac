import SwiftUI

struct Todo: Codable, Identifiable, Equatable {
    enum Priority: String, Codable, CaseIterable {
        case high = "High", medium = "Medium", low = "Low"
        var color: Color { Color(hex: self == .high ? 0xFB5252 : self == .medium ? 0xE09A45 : 0x3CB88C) }
    }

    var id = UUID()
    var title: String
    var priority: Priority?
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
    func add(_ title: String, priority: Todo.Priority?) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { items.insert(Todo(title: title, priority: priority), at: 0) }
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
    @State private var priority: Todo.Priority?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 8 * k) {
            // While adding the card is outside the pad's window frame, so it brings the pills above it along.
            if adding {
                HStack {
                    pill("Esc to exit", action: done).keyboardShortcut(.cancelAction).opacity(0.5)
                    Spacer()
                    pill("Save", action: save)
                }
                .frame(width: 520 * k, height: 26 * k)
            }
            card
        }
        .onAppear { typing = adding }
    }

    private var card: some View {
        VStack(spacing: 0) {
            HStack {
                Text("My Tasks").font(.system(size: 24 * k, weight: .bold))
                Spacer()
                Text("\(todos.done.count)/\(todos.items.count)").font(.system(size: 20 * k)).foregroundStyle(.gray)
                    .accessibilityLabel("\(todos.done.count) of \(todos.items.count) done")
            }
            .frame(height: 58 * k)
            line
            if adding {
                HStack(spacing: 10 * k) {
                    TextField("Type your task here", text: $title)
                        .textFieldStyle(.plain).font(.system(size: 20 * k)).focused($typing)
                        .onSubmit(save)
                    HStack(spacing: 4 * k) {
                        ForEach(Todo.Priority.allCases, id: \.self) { p in
                            Button { priority = priority == p ? nil : p; typing = true } label: { tag(p).opacity(priority == p ? 1 : 0.5) }
                                .buttonStyle(.plain).accessibilityAddTraits(priority == p ? .isSelected : [])
                        }
                    }
                    .padding(4 * k).background(.white.opacity(0.12), in: Capsule())
                }
                .frame(height: 62 * k)
                line
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(todos.open) { row($0) }
                    if !todos.done.isEmpty {
                        line.padding(.vertical, 4 * k)
                        ForEach(todos.done) { row($0) }
                    }
                    if todos.items.isEmpty {
                        Text("Nothing to do yet").font(.system(size: 16 * k)).foregroundStyle(.gray).padding(.top, 40 * k)
                    }
                }
                .padding(.vertical, 8 * k)
            }
        }
        .padding(.horizontal, 33 * k).padding(.top, 18 * k).padding(.bottom, 12 * k)
        .frame(width: Layout.box.width * k, height: Layout.box.height * k)
        .background(.black, in: RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private var line: some View { Rectangle().fill(.white.opacity(0.25)).frame(height: 1) }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 13 * k, weight: .bold)).foregroundStyle(.white)
                .padding(.horizontal, 10 * k).frame(height: 26 * k).background(.black, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Return and the Save button: keep what was typed, and go back to the list.
    private func save() {
        todos.add(title, priority: priority)
        done()
    }

    private func tag(_ p: Todo.Priority) -> some View {
        Text(p.rawValue).font(.system(size: 13 * k, weight: .bold)).padding(.horizontal, 7 * k).padding(.vertical, 2 * k)
            .background(p.color, in: Capsule())
    }

    private func row(_ t: Todo) -> some View {
        HStack(spacing: 8 * k) {
            Text(t.title).font(.system(size: 20 * k, weight: .semibold)).lineLimit(1)
                .foregroundStyle(t.done ? .gray : .white)
            if let p = t.priority, !t.done { tag(p) }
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
