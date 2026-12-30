import SwiftUI

/// Settings → Widgets: add a ready-made one, or make one from a link or a curl command, without writing anything.
struct WidgetsTab: View {
    let controller: Controller
    @State private var files: [String] = []
    @State private var added: [String: String] = [:]   // catalogue id -> file
    @State private var query = ""
    @State private var category: CatalogueWidget.Category?
    @State private var editing: Editing?
    @State private var removing: String?
    @State private var problem: String?

    private struct Editing: Identifiable { let id = UUID(); var file: String? }

    private func name(_ file: String) -> String { (file as NSString).deletingPathExtension }
    private var mine: [String] { files.filter { query.isEmpty || name($0).localizedStandardContains(query) } }
    private var shown: [CatalogueWidget] { CatalogueWidget.all.filter { $0.matches(query, in: category) } }

    var body: some View {
        SettingsPage {
            HStack(spacing: 12) {
                TextField("Search widgets", text: $query, prompt: Text("Search widgets")).labelsHidden().field()
                Dropdown(name: "Category", selection: $category, options: [nil] + CatalogueWidget.Category.allCases.map { Optional($0) }) { $0?.rawValue ?? "All categories" }
            }
            SettingsSection(title: "Your widgets") {
                SettingsCard {
                    Text("Arrange or hide them in Layout.").font(Theme.font(12)).foregroundStyle(Theme.detail)
                    if mine.isEmpty {
                        SettingsDivider()
                        Text(files.isEmpty ? "No widgets yet. Add one below, or create your own." : "None of yours match.").font(Theme.font(14)).foregroundStyle(Theme.dim)
                    }
                    ForEach(mine, id: \.self) { file in
                        SettingsDivider()
                        HStack(spacing: 12) {
                            Image(systemName: "chart.xyaxis.line").frame(width: 20)
                            Text(name(file)).font(Theme.font(16, .medium))
                            Spacer()
                            if file.hasSuffix("." + WebWidget.fileExtension) {
                                Button("Edit…") { editing = Editing(file: file) }.buttonStyle(SettingsButton(size: 14))
                                Button("Remove", role: .destructive) { removing = file }.buttonStyle(SettingsButton(size: 14))
                            } else {
                                Text("Script").font(Theme.font(12)).foregroundStyle(Theme.dim)
                            }
                        }
                    }
                    SettingsDivider()
                    HStack(spacing: 12) {
                        Button("Create your own…") { editing = Editing() }.buttonStyle(SettingsButton(kind: .filled, size: 14))
                        Spacer()
                        Button("Open Scripts Folder…") {
                            try? FileManager.default.createDirectory(at: Widgets.folder, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(Widgets.folder)
                        }
                        .buttonStyle(SettingsButton(size: 14))
                    }
                }
            }
            SettingsSection(title: "Catalogue") {
                SettingsCard {
                    if let problem { Text(problem).font(Theme.font(14)).foregroundStyle(.red) }
                    if shown.isEmpty { Text("Nothing matches. Create your own from any link.").font(Theme.font(14)).foregroundStyle(Theme.dim) }
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                        if i > 0 { SettingsDivider() }
                        HStack(spacing: 12) {
                            Image(systemName: item.symbol).frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(Theme.font(16, .medium))
                                Text("\(item.category.rawValue) · \(item.summary)").font(Theme.font(12)).foregroundStyle(Theme.dim)
                            }
                            Spacer()
                            if added[item.id] != nil {
                                Text("Added").font(Theme.font(14)).foregroundStyle(Theme.dim).padding(.horizontal, 12)
                            } else {
                                Button("Add") { add(item) }.buttonStyle(SettingsButton(kind: .filled, size: 14)).accessibilityLabel("Add \(item.name)")
                            }
                        }
                    }
                }
            }
        }
        .onAppear(perform: reload)
        .sheet(item: $editing, onDismiss: reload) { WidgetEditor(file: $0.file) }
        .confirmationDialog("Remove “\(name(removing ?? ""))”?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Remove", role: .destructive) {
                if let removing, let widget = WebWidget.load(Widgets.folder.appending(path: removing)) {
                    widget.delete(removing)
                    Store.shared.config.replaceWidget(removing, with: nil)
                }
                reload()
            }
        }
    }

    private func add(_ item: CatalogueWidget) {
        let widget = WebWidget(number: item.number, list: item.list, template: item.id)
        problem = widget.save(WebRequest(url: item.link), as: item.name, replacing: nil) == nil ? "Couldn’t save it to the Keychain." : nil
        reload()
    }

    private func reload() {
        files = Widgets.list()
        added = Dictionary(files.compactMap { file in WebWidget.load(Widgets.folder.appending(path: file))?.template.map { ($0, file) } }) { a, _ in a }
        Layout.widgets = files.map { .widget($0) }
        controller.layoutChanged()
    }
}

/// Paste, get the data, pick what to show, save.
struct WidgetEditor: View {
    let file: String?
    @Environment(\.dismiss) private var dismiss
    @State private var widget = WebWidget()
    @State private var name = ""
    @State private var pasted = ""
    @State private var parsed = ""       // what of the paste is already in the fields below
    @State private var request = WebRequest()
    @Environment(\.accessibilityReduceMotion) private var reduceSettingsMotion
    @State private var details = false
    @State private var json: Any?
    @State private var fetched: WebRequest?
    @State private var found: (singles: [Numbers.Found], lists: [Numbers.Found]) = ([], [])
    @State private var problem: String?
    @State private var busy = false

    private static let examples = ["bitcoin", "temperature-Mumbai", "stars-swiftlang/swift"].compactMap { id in CatalogueWidget.all.first { $0.id == id } }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    SettingsSection(title: file == nil ? "New widget" : "Edit widget") {
                        SettingsCard {
                            SettingsRow(title: "Name") {
                                TextField("Name", text: $name, prompt: Text("Shown on the button")).labelsHidden().field().frame(width: 280)
                            }
                            SettingsDivider()
                            box("Paste a link or a curl command", $pasted, height: 72)
                            HStack(spacing: 12) {
                                Menu { ForEach(Self.examples) { e in Button(e.name) { use(e) } } } label: {
                                    DropdownLabel(title: "Try an example", width: nil)
                                }
                                .menuStyle(.button).buttonStyle(SettingsPressStyle()).menuIndicator(.hidden).fixedSize()
                                Spacer()
                                if busy { ProgressView().controlSize(.small) }
                                Button("Get Data", action: getData).buttonStyle(SettingsButton(kind: .filled)).disabled(busy)
                            }
                            if let problem { Text(problem).font(Theme.font(14)).foregroundStyle(.red) }
                            SettingsDivider()
                            Button { withAnimation(reduceSettingsMotion ? nil : .smooth(duration: 0.18)) { details.toggle() } } label: {
                                HStack(spacing: 8) {
                                    SVGIcon(name: "settings-chevron").rotationEffect(.degrees(details ? 0 : -90))
                                    Text("Fill in the details one by one").font(Theme.font(16, .medium))
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(SettingsPressStyle()).accessibilityValue(details ? "Expanded" : "Collapsed")
                            if details {
                                SettingsRow(title: "Method") {
                                    Dropdown(name: "Method", selection: $request.method, options: Array(Set(["GET", "POST", "PUT", request.method])).sorted()) { $0 }
                                }
                                SettingsRow(title: "Link") {
                                    TextField("Link", text: $request.url, prompt: Text(verbatim: "https://…")).labelsHidden().field().frame(width: 360)
                                }
                                box("Headers, one per line (Name: value)", $request.headers, height: 56)
                                box("Body", $request.body, height: 56)
                            }
                        }
                    }
                    if let json {
                        SettingsSection(title: "What to show") {
                            SettingsCard {
                                if found.singles.isEmpty && found.lists.isEmpty {
                                    Text("There are no numbers in the answer.").font(Theme.font(12)).foregroundStyle(Theme.dim)
                                } else {
                                    picker("Big number", $widget.number, found.singles, none: found.lists.isEmpty ? "None" : "Latest point of the graph")
                                    picker("Graph", $widget.list, found.lists, none: "No graph")
                                    if widget.list != nil {
                                        Toggle(isOn: $widget.newestFirst) { Text("Newest value is listed first").font(Theme.font(16, .medium)) }
                                            .toggleStyle(SettingsSwitch(name: "Newest value is listed first"))
                                    }
                                    if found.lists.isEmpty {
                                        Text("This link gives no list of values, so there is nothing to draw a graph from.").font(Theme.font(12)).foregroundStyle(Theme.dim)
                                    }
                                }
                                preview(widget.reading(from: json))
                            }
                        }
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.never)
            SettingsDivider()
            HStack(spacing: 12) {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.buttonStyle(SettingsButton(size: 14)).keyboardShortcut(.cancelAction)
                Button("Save", action: save).buttonStyle(SettingsButton(kind: .primary, size: 14)).keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || json.flatMap { widget.reading(from: $0) } == nil)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .frame(width: 560, height: 640)
        .foregroundStyle(.white)
        .background(.black)
        .environment(\.colorScheme, .dark)
        .onAppear(perform: load)
    }

    /// A multi-line field in the same outlined box as the others.
    private func box(_ title: String, _ text: Binding<String>, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.font(16, .medium))
            TextEditor(text: text).font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden).scrollIndicators(.never)
                .frame(height: height).padding(.horizontal, 11).padding(.vertical, 8)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.outline).allowsHitTesting(false))
                .accessibilityLabel(title)
        }
    }

    private func picker(_ title: String, _ choice: Binding<[String]?>, _ options: [Numbers.Found], none: String) -> some View {
        SettingsRow(title: title) {
            Dropdown(name: title, selection: choice, options: [nil] + options.map { Optional($0.path) }, width: 260) { path in
                options.first { $0.path == path }?.label ?? none
            }
        }
    }

    @ViewBuilder private func preview(_ r: Widgets.Reading?) -> some View {
        if let r {
            SettingsDivider()
            VStack(alignment: .leading, spacing: 4) {
                Text(r.value ?? "").font(Theme.font(28, .bold)).monospacedDigit()
                if r.points.count > 1 { ScaledSparkline(points: r.points).frame(height: 64) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func use(_ example: CatalogueWidget) {
        if name.isEmpty { name = example.name }
        pasted = example.link
        widget.number = example.number
        widget.list = example.list
        widget.newestFirst = false
        getData()
    }

    private func getData() {
        problem = nil
        // A new paste fills the fields; otherwise whatever was typed into them stands.
        if pasted != parsed && !pasted.isEmpty {
            do { request = try WebRequest.parse(pasted); parsed = pasted }
            catch { problem = (error as? WebRequest.Problem)?.message; return }
        }
        busy = true
        let asked = request
        _ = asked.fetch { result in
            busy = false
            switch result {
            case .failure(let why): problem = why.message; json = nil
            case .success(let answer):
                json = answer
                fetched = asked
                found = Numbers.scan(answer)
                // Keep what still exists; otherwise start with a graph if there is one, or the first number.
                if let n = widget.number, Numbers.values(at: n, in: answer).isEmpty { widget.number = nil }
                if let l = widget.list, Numbers.values(at: l, in: answer).count < 2 { widget.list = nil }
                if widget.number == nil && widget.list == nil {
                    // A price history leads with its closing prices; its timestamps only ever make a straight line.
                    widget.list = (found.lists.first { $0.path.last == "close" || $0.path.dropLast().last == "close" }
                                   ?? found.lists.last { !$0.path.contains("timestamp") })?.path
                    if widget.list == nil { widget.number = found.singles.first?.path }
                }
            }
        }
    }

    private func load() {
        guard let file, let saved = WebWidget.load(Widgets.folder.appending(path: file)) else { return }
        widget = saved
        name = (file as NSString).deletingPathExtension
        DispatchQueue.global(qos: .userInitiated).async {
            let request = saved.request()
            DispatchQueue.main.async {
                guard let request else { problem = "The saved details couldn’t be read. Paste the command again."; return }
                self.request = request
                getData()
            }
        }
    }

    private func save() {
        // What was tried is what gets saved: fields changed since need another Get Data.
        guard fetched == request else { problem = "You changed the details. Click Get Data again before saving."; return }
        guard let saved = widget.save(request, as: name, replacing: file) else { problem = "Couldn’t save it to the Keychain."; return }
        if let file, saved != file { Store.shared.config.replaceWidget(file, with: saved) }
        dismiss()
    }
}
