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
    @State private var copied: Favorite.ID?     // whose number is on the pasteboard

    var body: some View {
        ZStack {
            Color.black
            if let person = favorites.current {
                let mid = favorites.people.firstIndex { $0.id == person.id } ?? 0
                VStack(spacing: 32) {
                    header(person)
                    ZStack {
                        ForEach(Array(favorites.people.enumerated()), id: \.element.id) { i, p in
                            let away = i - mid
                            if abs(away) <= 2 {
                                // Figma's centres: the neighbours at 160.5 from the middle, the outer two at 304.8.
                                let x: CGFloat = [0, 160.5, 304.8][abs(away)]
                                Button { favorites.selected = i } label: { avatar(p, size: away == 0 ? 160 : 127.6) }
                                    .buttonStyle(.plain).accessibilityLabel(p.name)
                                    .mask(fade(away))
                                    .position(x: width / 2 + (away < 0 ? -x : x), y: 80)
                            }
                        }
                        .animation(reduceMotion ? nil : .smooth(duration: 0.26), value: mid)
                    }
                    .frame(width: width, height: 160)
                    HStack(spacing: 13) {
                        reach(person, .facetime, "FaceTime", Color(red: 0x32 / 255, green: 0x8F / 255, blue: 0x6F / 255)) { SVGIcon(name: "contacts-call") }
                        reach(person, .message, "Message", Color(red: 0, green: 0x5A / 255, blue: 0xDF / 255)) { SVGIcon(name: "contacts-message") }
                        if whatsApp {
                            reach(person, .whatsapp, "Open in WhatsApp", Color(red: 0.07, green: 0.55, blue: 0.49)) {
                                Image(systemName: "phone.bubble.fill").font(.system(size: 17))
                            }
                        }
                    }
                }
                // Not in the design, but the only way to lose someone. Two clicks, so a stray one loses nobody.
                Button(removing == person.id ? "Remove \(person.name)?" : "Remove") {
                    if removing == person.id { favorites.remove(person.id); removing = nil } else { removing = person.id }
                }
                .buttonStyle(.plain).font(Theme.font(12, .medium)).lineLimit(1)
                .foregroundStyle(removing == person.id ? .red : .white.opacity(0.4))
                .frame(maxWidth: 190, alignment: .trailing)
                .padding(.trailing, 28).padding(.bottom, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            } else {
                Text("Add a favourite").font(Theme.font(24, .bold))
            }
        }
        .foregroundStyle(.white)
        .frame(width: width, height: Layout.box.height)
        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        .onAppear { whatsApp = Favorite.hasWhatsApp }
        .onChange(of: favorites.current?.id) { removing = nil; copied = nil }   // a swipe away disarms it
    }

    private func header(_ p: Favorite) -> some View {
        VStack(spacing: 0) {
            Text(p.name).font(Theme.font(24, .bold)).frame(height: 36)
            HStack(spacing: 4) {
                Text(p.handle).font(Theme.font(16, .medium)).foregroundStyle(Theme.detail).truncationMode(.middle)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(p.handle, forType: .string)
                    copied = p.id
                } label: {
                    Group {
                        if copied == p.id { Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)) }
                        else { SVGIcon(name: "contacts-copy") }
                    }
                    .frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(copied == p.id ? "Copied" : "Copy \(p.handle)")
            }
            .frame(height: 24)
        }
        .lineLimit(1)
        .frame(maxWidth: width - 60)
    }

    private var width: CGFloat { Layout.box.width }

    /// The outer two sink into the card's edges; the rest are left whole.
    private func fade(_ away: Int) -> LinearGradient {
        let gone = Color.black.opacity(abs(away) == 2 ? 0 : 1)
        // About 0.6 of an outer avatar is past the edge.
        return LinearGradient(stops: [.init(color: gone, location: 0.55), .init(color: .black, location: 1)],
                              startPoint: away < 0 ? .leading : .trailing, endPoint: away < 0 ? .trailing : .leading)
    }

    private func avatar(_ p: Favorite, size: CGFloat) -> some View {
        Group {
            if let image = p.photo.flatMap(NSImage.init(data:)) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Text(p.monogram(among: favorites.people)).font(Theme.font(size * 0.32, .semibold))
                    .lineLimit(1).minimumScaleFactor(0.4).padding(.horizontal, size * 0.1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.3))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .contentShape(Circle())
    }

    private func reach(_ p: Favorite, _ via: Favorite.Via, _ label: String, _ color: Color, @ViewBuilder icon: () -> some View) -> some View {
        let url = p.url(via)
        return Button { if let url { NSWorkspace.shared.open(url); reached() } } label: {
            Circle().fill(color).frame(width: 40, height: 40).overlay(content: icon)   // the circle stays if an SVG is missing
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
    var k: CGFloat = 1
    let done: () -> Void
    var favorites = Favorites.shared
    @State private var name = ""
    @State private var handle = ""
    @State private var photo: Data?
    @FocusState private var typing: Bool

    var body: some View {
        FormCard(k: k, canSave: complete, done: done, save: save) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Add a favourite").font(Theme.font(20, .semibold))
                TextField("Name", text: $name).focused($typing).field()
                TextField("Phone with +country code, or email", text: $handle).field()
                ContactPickerButton { name = $0.name; handle = $0.handle; photo = $0.photo }.frame(width: 190, height: 36)
            }
            .onSubmit(save)
            .padding(24)
        }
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
        // AppKit, because the picker's popover needs a view to hang from; dressed as Settings' outlined button.
        let button = NSButton(title: "Add from Contacts…", target: context.coordinator, action: #selector(Coordinator.show(_:)))
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 8
        button.layer?.borderWidth = 1
        button.layer?.borderColor = NSColor(Theme.outline).cgColor
        button.attributedTitle = NSAttributedString(string: button.title, attributes: [
            .foregroundColor: NSColor.white, .font: NSFont(name: "Onest", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)])
        return button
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
