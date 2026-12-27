import AppKit
import Contacts
import ContactsUI
import SwiftUI

/// Someone to reach in one click. Picked from Contacts, or typed on the pad.
struct Favorite: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var handle: String          // phone number or email
    var photo: Data?

    enum Via: CaseIterable { case facetime, message, whatsapp }

    /// The link that reaches them, or nil when the handle cannot be used that way.
    func url(_ via: Via) -> URL? {
        let email = handle.contains("@")
        var number = handle.filter { "+0123456789".contains($0) }
        if number.hasPrefix("00") { number = "+" + number.dropFirst(2) }
        let address = email ? handle.trimmingCharacters(in: .whitespaces) : number
        guard !address.filter({ $0 != "+" }).isEmpty,
              let escaped = address.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "+@.-_"))) else { return nil }
        switch via {
        case .facetime: return URL(string: "facetime://\(escaped)")
        case .message: return URL(string: "imessage:\(escaped)")
        case .whatsapp:
            // WhatsApp needs the country code. It has no link that starts a call: this opens the chat, where the call button is.
            guard !email, number.hasPrefix("+") else { return nil }
            return URL(string: "whatsapp://send?phone=\(number.dropFirst())")
        }
    }

    var initials: String { name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased() }

    /// The initials, unless someone else's first name starts with the same letter: then as much of the first name as tells them apart.
    func monogram(among people: [Favorite]) -> String {
        let words = name.split(separator: " ")
        guard let first = words.first else { return initials }
        let mine = first.lowercased()
        let rivals = people.filter { $0.id != id }.compactMap { $0.name.split(separator: " ").first?.lowercased() }
            .filter { $0.first == mine.first }
        guard !rivals.isEmpty else { return initials }
        var n = min(2, first.count)
        while n < first.count, rivals.contains(where: { $0 != mine && $0.hasPrefix(mine.prefix(n)) }) { n += 1 }
        var label = first.prefix(n).prefix(1).uppercased() + first.prefix(n).dropFirst()
        // The same first name twice: the last name has to do the telling.
        if rivals.contains(mine), words.count > 1 { label += " " + words[words.count - 1].prefix(1).uppercased() }
        return label
    }

    static var hasWhatsApp: Bool { NSWorkspace.shared.urlForApplication(toOpen: URL(string: "whatsapp://send")!) != nil }
}

/// The favourites, kept in UserDefaults so the pad's config file is left alone.
@Observable final class Favorites {
    static let shared = Favorites()
    var people: [Favorite] { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(people), forKey: "favorites") } }
    var selected = 0

    private init() {
        people = UserDefaults.standard.data(forKey: "favorites").flatMap { try? JSONDecoder().decode([Favorite].self, from: $0) } ?? []
    }

    func remove(_ id: Favorite.ID) {
        people.removeAll { $0.id == id }
        step(0)
    }

    func step(_ d: Int) { selected = min(max(selected + d, 0), max(people.count - 1, 0)) }
    var current: Favorite? { people.indices.contains(selected) ? people[selected] : people.last }
}

/// Takes the pad's place: the people in a row, the one in the middle reached by the buttons under them.
struct FavoritesView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var favorites = Favorites.shared
    var reached: () -> Void = {}
    @State private var whatsApp = false
    @State private var removing: Favorite.ID?   // the person whose Remove was clicked once

    var body: some View {
        let width = Layout.box.width
        ZStack {
            RoundedRectangle(cornerRadius: 40, style: .continuous).fill(.black.opacity(0.75))
            let mid = favorites.people.firstIndex { $0.id == favorites.current?.id } ?? 0
            Text(favorites.current?.name ?? "Add a favourite").font(.system(size: 24, weight: .bold)).lineLimit(1)
                .frame(width: width - 60).position(x: width / 2, y: 60)
            if let person = favorites.current {
                // Two clicks, so a stray one loses nobody.
                Button(removing == person.id ? "Remove \(person.name)?" : "Remove") {
                    if removing == person.id { favorites.remove(person.id); removing = nil } else { removing = person.id }
                }
                .buttonStyle(.plain).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                .foregroundStyle(removing == person.id ? .red : .white.opacity(0.6))
                .frame(maxWidth: width - 60).position(x: width / 2, y: 94)
                ForEach(Array(favorites.people.enumerated()), id: \.element.id) { i, p in
                    let away = i - mid
                    if abs(away) <= 2 {
                        Button { favorites.selected = i } label: { avatar(p, size: away == 0 ? 153 : 122) }
                            .buttonStyle(.plain).accessibilityLabel(p.name)
                            .opacity(abs(away) == 2 ? 0.5 : 1)
                            .position(x: width / 2 + CGFloat(away) * 154, y: 191)
                    }
                }
                .animation(reduceMotion ? nil : .smooth(duration: 0.26), value: mid)
                HStack(spacing: 24) {
                    reach(person, .facetime, "phone.fill", "FaceTime", Color(red: 0.21, green: 0.78, blue: 0.35))
                    reach(person, .message, "message.fill", "Message", Color(red: 0.06, green: 0.42, blue: 0.95))
                    if whatsApp { reach(person, .whatsapp, "phone.bubble.fill", "Open in WhatsApp", Color(red: 0.07, green: 0.55, blue: 0.49)) }
                }
                .position(x: width / 2, y: 321)
            }
        }
        .foregroundStyle(.white)
        .frame(width: width, height: Layout.box.height)
        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        .onAppear { whatsApp = Favorite.hasWhatsApp }
        .onChange(of: favorites.current?.id) { removing = nil }   // a swipe away disarms it
    }

    private func avatar(_ p: Favorite, size: CGFloat) -> some View {
        Group {
            if let image = p.photo.flatMap(NSImage.init(data:)) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Text(p.monogram(among: favorites.people)).font(.system(size: size * 0.32, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.4).padding(.horizontal, size * 0.1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.3))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .contentShape(Circle())
    }

    @ViewBuilder private func reach(_ p: Favorite, _ via: Favorite.Via, _ symbol: String, _ label: String, _ color: Color) -> some View {
        let url = p.url(via)
        Button { if let url { NSWorkspace.shared.open(url); reached() } } label: {
            Image(systemName: symbol).font(.system(size: 22)).frame(width: 50, height: 50).background(color, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(url == nil)
        .opacity(url == nil ? 0.35 : 1)
        .help(url == nil && via == .whatsapp ? "Add the country code (+…) to use WhatsApp" : label)
        .accessibilityLabel("\(label) \(p.name)")
    }
}

/// The back of the pad: who to add, typed or picked from Contacts.
struct ContactForm: View {
    let done: () -> Void
    var favorites = Favorites.shared
    @State private var name = ""
    @State private var handle = ""
    @State private var photo: Data?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add a favourite").font(.system(size: 16, weight: .bold))
            TextField("Name", text: $name).focused($typing)
            TextField("Phone with +country code, or email", text: $handle)
            ContactPickerButton { name = $0.name; handle = $0.handle; photo = $0.photo }.fixedSize()
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Cancel", action: done).keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction).disabled(!complete)
            }
        }
        .textFieldStyle(.roundedBorder)
        .onSubmit(save)
        .onExitCommand(perform: done)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.black.opacity(0.92), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { typing = true } }   // once the panel takes keys
    }

    private var entry: Favorite {
        Favorite(name: name.trimmingCharacters(in: .whitespaces), handle: handle.trimmingCharacters(in: .whitespaces), photo: photo)
    }
    /// A name, and a number or address that can be messaged.
    private var complete: Bool { !entry.name.isEmpty && entry.url(.message) != nil }

    private func save() {
        guard complete else { return }
        favorites.people.append(entry)
        favorites.selected = favorites.people.count - 1
        done()
    }
}

/// The system's own contact picker: clicking a number or an email adds that person.
struct ContactPickerButton: NSViewRepresentable {
    let pick: (Favorite) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(pick) }

    func makeNSView(context: Context) -> NSButton {
        NSButton(title: "Add from Contacts…", target: context.coordinator, action: #selector(Coordinator.show(_:)))
    }

    func updateNSView(_ view: NSButton, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        private let pick: (Favorite) -> Void
        init(_ pick: @escaping (Favorite) -> Void) { self.pick = pick }

        private let store = CNContactStore()
        private var picker: CNContactPicker?   // kept while its popover is open

        @objc func show(_ button: NSButton) {
            store.requestAccess(for: .contacts) { [weak self] granted, _ in
                DispatchQueue.main.async {
                    if granted { self?.present(from: button) }
                    else { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Contacts")!) }
                }
            }
        }

        private func present(from button: NSButton) {
            let picker = CNContactPicker()
            self.picker = picker
            picker.delegate = self
            picker.displayedKeys = [CNContactPhoneNumbersKey, CNContactEmailAddressesKey]
            picker.showRelative(to: button.bounds, of: button, preferredEdge: .maxY)
        }

        func contactPicker(_ picker: CNContactPicker, didSelect property: CNContactProperty) {
            let handle = (property.value as? CNPhoneNumber)?.stringValue ?? property.value as? String
            guard let handle else { return }
            // The picker's contact may lack the name keys, and reading a missing key raises an exception: fetch our own copy.
            let keys = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName), CNContactThumbnailImageDataKey as CNKeyDescriptor]
            let c = try? store.unifiedContact(withIdentifier: property.contact.identifier, keysToFetch: keys)
            let name = c.flatMap { CNContactFormatter.string(from: $0, style: .fullName) } ?? handle
            pick(Favorite(name: name, handle: handle, photo: c?.thumbnailImageData))
            picker.close()
        }
    }
}
