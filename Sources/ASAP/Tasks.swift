import SwiftUI

enum Priority: String, Codable, CaseIterable {
    case high, medium, low

    var title: String { rawValue.capitalized }
    var color: Color { Color(hex: self == .high ? 0xFF1C5C : self == .medium ? 0xF88514 : 0x40B98F) }
}

struct Todo: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var done = false
    var priority: Priority?   // optional, so tasks saved before there were priorities still load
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
    func add(_ title: String, priority: Priority? = nil) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { items.insert(Todo(title: title, priority: priority), at: 0) }
    }

    func toggle(_ id: Todo.ID) {
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].done.toggle() }
    }

    func remove(_ id: Todo.ID) { items.removeAll { $0.id == id } }
}

/// The card from Figma's "To do List" screens, at the pad's size; `k` scales it for the unscaled layer, where the text field lives.
struct TasksView: View {
    var k: CGFloat = 1
    var adding = false
    var done: () -> Void = {}
    var todos = Todos.shared
    @State private var title = ""
    @State private var priority: Priority?
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    private static let openIcon = Icons.load("task-open")
    private static let doneIcon = Icons.load("task-done")
    private static let deleteIcon = Icons.load("task-delete")
    private static let dim = Color(hex: 0x555555)

    private var blank: Bool { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 12 * k) {
            // While adding the card is outside the pad's window frame, so it brings the pills above it along.
            if adding {
                HStack {
                    PillButton(k: k, action: done).keyboardShortcut(.cancelAction)
                    Spacer()
                    // What is still in the field is kept.
                    PillButton(title: "Done", k: k, color: blank && todos.items.isEmpty ? Color(hex: 0x8E8E8E) : .white, fill: .black) { todos.add(title, priority: priority); done() }
                }
                .frame(width: 520 * k, height: 32 * k)
            }
            card
        }
        .onAppear { typing = adding }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 40 * k, style: .continuous)
        return VStack(spacing: 12 * k) {
            VStack(spacing: 16 * k) {
                HStack {
                    Text("My Tasks").font(Theme.font(20 * k, .semibold))
                    Spacer()
                    Text(todos.items.isEmpty ? "0 tasks" : "\(todos.done.count)/\(todos.items.count)")
                        .font(Theme.font(20 * k, .medium)).foregroundStyle(Self.dim)
                        .accessibilityLabel("\(todos.done.count) of \(todos.items.count) done")
                }
                .frame(height: 30 * k)
                line
            }
            if adding {
                VStack(spacing: 16 * k) {
                    input
                    if !todos.items.isEmpty { line }
                }
            }
            list
        }
        .padding([.horizontal, .top], 24 * k)
        .frame(width: Layout.box.width * k, height: Layout.box.height * k, alignment: .top)
        // The rows fade out under the bottom edge.
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 57 * k).allowsHitTesting(false)
        }
        .background(.black)
        .clipShape(shape)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private var input: some View {
        HStack(spacing: 8 * k) {
            TextField("Task", text: $title, prompt: Text("Type and press Enter to add tasks.").foregroundStyle(Color(hex: 0x717171)))
                .labelsHidden().textFieldStyle(.plain).font(Theme.font(20 * k, .medium)).focused($typing)
                .onSubmit(save)
            HStack(spacing: 4 * k) {
                ForEach(Priority.allCases, id: \.self) { p in
                    // A second click takes it off again.
                    Button { priority = priority == p ? nil : p; typing = true } label: { badge(p).opacity(priority == p ? 1 : 0.5) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(p.title) priority")
                        .accessibilityAddTraits(priority == p ? .isSelected : [])
                }
            }
            .padding(.horizontal, 6 * k).padding(.vertical, 4 * k)
            .background(Theme.line, in: Capsule())
        }
    }

    private var list: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 12 * k) {
                    ForEach(todos.open) { t in
                        // A new row starts up at the text field and slides down to its place.
                        row(t).transition(.asymmetric(insertion: .offset(y: -44 * k).combined(with: .opacity), removal: .opacity))
                    }
                    if !todos.done.isEmpty {
                        if !todos.open.isEmpty { line.padding(.top, 4 * k) }
                        ForEach(todos.done) { row($0) }
                    }
                    // While adding, the field already says what to do.
                    if todos.items.isEmpty && !adding {
                        Text("Nothing to do yet").font(Theme.font(16 * k)).foregroundStyle(.gray).padding(.top, 40 * k)
                    }
                }
                .padding(.bottom, 44 * k)   // the last row can be scrolled clear of the fade
            }
            .scrollIndicators(.never)
            // Brings the new one into view if the list was scrolled down.
            .onChange(of: todos.items.first?.id) { _, id in
                if adding, let id { withAnimation(still ? nil : .smooth(duration: 0.26)) { scroll.scrollTo(id) } }
            }
        }
    }

    private var line: some View { Theme.outline.frame(height: 1) }

    /// Return: keep what was typed and stay for the next one. With nothing typed, go back to the list.
    private func save() {
        if blank { return done() }
        withAnimation(still ? nil : .smooth(duration: 0.26)) { todos.add(title, priority: priority) }
        title = ""
        priority = nil
        typing = true
    }

    private func badge(_ p: Priority) -> some View {
        Text(p.title).font(Theme.font(14 * k, .semibold)).foregroundStyle(.white).fixedSize()
            .padding(.horizontal, 8 * k).frame(height: 25 * k).background(p.color, in: Capsule())
    }

    private func row(_ t: Todo) -> some View {
        HStack(spacing: 6 * k) {
            Text(t.title).font(Theme.font(20 * k, .medium)).lineLimit(1).strikethrough(t.done)
                .foregroundStyle(t.done ? Self.dim : .white)
            if let p = t.priority, !t.done { badge(p).accessibilityLabel("\(p.title) priority") }
            Spacer()
            // While adding, delete takes the circle's place, and the tick's on a finished task (Figma keeps the tick there).
            if adding {
                Button { todos.remove(t.id) } label: {
                    Group {
                        if let icon = Self.deleteIcon { Image(nsImage: icon).resizable() }
                        else { Image(systemName: "xmark").resizable().padding(6 * k).foregroundStyle(.gray) }   // a bare `swift run`
                    }
                    .frame(width: 24 * k, height: 24 * k).frame(width: 32 * k, height: 32 * k).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Delete \(t.title)")
            } else {
                Button { todos.toggle(t.id) } label: {
                    Group {
                        if let icon = t.done ? Self.doneIcon : Self.openIcon { Image(nsImage: icon).resizable() }
                        else { Image(systemName: t.done ? "checkmark.circle" : "circle").resizable().padding(6 * k).foregroundStyle(t.done ? Self.dim : .white) }   // a bare `swift run`
                    }
                    .frame(width: 32 * k, height: 32 * k).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.done ? "Mark \(t.title) not done" : "Mark \(t.title) done")
            }
        }
        .frame(height: 32 * k)
    }
}

struct ListLine: View {
    var body: some View { Theme.outline.frame(height: 1) }
}

/// The black card of Deck Notes: title, rule, then the feature's own rows.
struct ListCard<Trailing: View, Content: View>: View {
    let title: String
    var k: CGFloat = 1
    var adding = false
    var close: () -> Void = {}
    var save: () -> Void = {}
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 12 * k) {
            // While adding the card is outside the pad's window frame, so it brings the pills above it along.
            if adding {
                HStack {
                    PillButton(k: k, action: close).keyboardShortcut(.cancelAction)
                    Spacer()
                    PillButton(title: "Save", k: k, fill: .black, action: save)
                }
                .frame(width: 520 * k, height: 32 * k)
            }
            VStack(spacing: 12 * k) {
                VStack(spacing: 16 * k) {
                    HStack {
                        Text(title).font(Theme.font(20 * k, .semibold))
                        Spacer()
                        trailing()
                    }
                    .frame(height: 32 * k)
                    ListLine()
                }
                content()
            }
            .padding([.horizontal, .top], 24 * k)
            .frame(width: Layout.box.width * k, height: Layout.box.height * k, alignment: .top)
            // The rows fade out under the bottom edge.
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 57 * k).allowsHitTesting(false)
            }
            .background(.black)
            .clipShape(RoundedRectangle(cornerRadius: 40 * k, style: .continuous))
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
        }
    }
}
