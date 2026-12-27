import SwiftUI

/// Settings → Widgets: make one from a link or a curl command, without writing anything.
struct WidgetsTab: View {
    let controller: Controller
    @State private var files: [String] = []
    @State private var selected: String?
    @State private var editing: Editing?
    @State private var removing: String?

    private struct Editing: Identifiable { let id = UUID(); var file: String? }

    private var chosen: String? { selected.flatMap { files.contains($0) ? $0 : nil } }
    private var chosenWidget: WebWidget? { chosen.flatMap { WebWidget.load(Widgets.folder.appending(path: $0)) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ColorWidgetRow(controller: controller)
            Divider().padding(.vertical, 6)
            Text("Your own numbers and graphs, on the shelf after the built-in buttons.").foregroundStyle(.secondary)
            List(files, id: \.self, selection: $selected) { file in
                HStack {
                    Image(systemName: "chart.xyaxis.line")
                    Text((file as NSString).deletingPathExtension)
                    Spacer()
                    if !file.hasSuffix("." + WebWidget.fileExtension) { Text("Script").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .overlay { if files.isEmpty { Text("No widgets yet. Click + to make one.").foregroundStyle(.secondary) } }
            ListBar(canRemove: chosenWidget != nil, add: { editing = Editing() }, remove: { removing = chosen }) {
                Button("Edit…") { editing = Editing(file: chosen) }.disabled(chosenWidget == nil)
                Spacer()
                Button("Open Scripts Folder…") {
                    try? FileManager.default.createDirectory(at: Widgets.folder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(Widgets.folder)
                }
            }
        }
        .padding()
        .onAppear(perform: reload)
        .sheet(item: $editing, onDismiss: reload) { WidgetEditor(file: $0.file) }
        .confirmationDialog("Remove “\(((removing ?? "") as NSString).deletingPathExtension)”?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Remove", role: .destructive) {
                if let removing { WebWidget.load(Widgets.folder.appending(path: removing))?.delete(removing) }
                reload()
            }
        }
    }

    private func reload() { files = Widgets.list() }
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
    @State private var details = false
    @State private var json: Any?
    @State private var fetched: WebRequest?
    @State private var found: (singles: [Numbers.Found], lists: [Numbers.Found]) = ([], [])
    @State private var problem: String?
    @State private var busy = false

    private static let examples: [(name: String, link: String, number: [String]?, list: [String]?)] = [
        ("Bitcoin, 24 hours", "https://api.coingecko.com/api/v3/coins/bitcoin/market_chart?vs_currency=usd&days=1", nil, ["prices", "*", "1"]),
        ("Mumbai temperature", "https://api.open-meteo.com/v1/forecast?latitude=19.07&longitude=72.88&hourly=temperature_2m&current=temperature_2m&forecast_days=1", ["current", "temperature_2m"], ["hourly", "temperature_2m", "*"]),
        ("GitHub stars", "https://api.github.com/repos/apple/swift", ["stargazers_count"], nil),
    ]

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Shown on the button"))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Paste a link or a curl command")
                        TextEditor(text: $pasted).font(.system(.caption, design: .monospaced)).frame(height: 64).accessibilityLabel("Link or curl command")
                    }
                    HStack {
                        Menu("Try an example") { ForEach(Self.examples, id: \.name) { e in Button(e.name) { use(e) } } }.fixedSize()
                        Spacer()
                        if busy { ProgressView().controlSize(.small) }
                        Button("Get Data", action: getData).disabled(busy)
                    }
                    DisclosureGroup("Fill in the details one by one", isExpanded: $details) {
                        Picker("Method", selection: $request.method) { ForEach(Array(Set(["GET", "POST", "PUT", request.method])).sorted(), id: \.self) { Text($0) } }
                        TextField("Link", text: $request.url, prompt: Text("https://…"))
                        box("Headers, one per line (Name: value)", $request.headers)
                        box("Body", $request.body)
                    }
                    if let problem { Text(problem).foregroundStyle(.red) }
                }
                if let json {
                    Section("What to show") {
                        if found.singles.isEmpty && found.lists.isEmpty {
                            Text("There are no numbers in the answer.").foregroundStyle(.secondary)
                        } else {
                            picker("Big number", $widget.number, found.singles, none: found.lists.isEmpty ? "None" : "Latest point of the graph")
                            picker("Graph", $widget.list, found.lists, none: "No graph")
                            if widget.list != nil { Toggle("The data lists the newest value first", isOn: $widget.newestFirst) }
                            if found.lists.isEmpty { Text("This link gives no list of values, so there is nothing to draw a graph from.").font(.caption).foregroundStyle(.secondary) }
                        }
                        preview(widget.reading(from: json))
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || json.flatMap { widget.reading(from: $0) } == nil)
            }
            .padding()
        }
        .frame(width: 500, height: 620)
        .onAppear(perform: load)
    }

    private func box(_ title: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            TextEditor(text: text).font(.system(.caption, design: .monospaced)).frame(height: 48).accessibilityLabel(title)
        }
    }

    private func picker(_ title: String, _ choice: Binding<[String]?>, _ options: [Numbers.Found], none: String) -> some View {
        Picker(title, selection: choice) {
            Text(none).tag([String]?.none)
            ForEach(options, id: \.self) { Text($0.label).tag(Optional($0.path)) }
        }
    }

    @ViewBuilder private func preview(_ r: Widgets.Reading?) -> some View {
        if let r {
            VStack(alignment: .leading, spacing: 4) {
                Text(r.value ?? "").font(.system(size: 28, weight: .bold)).monospacedDigit()
                if r.points.count > 1 { ScaledSparkline(points: r.points).frame(height: 64) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func use(_ example: (name: String, link: String, number: [String]?, list: [String]?)) {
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
        if widget.save(request, as: name, replacing: file) { dismiss() } else { problem = "Couldn’t save it to the Keychain." }
    }
}
