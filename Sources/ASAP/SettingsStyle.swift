import SwiftUI

/// Colours, type and parts from the Figma General page. The type is used across the app.
enum Theme {
    static let line = Color(white: 0x1C / 255)        // card borders, dividers, filled buttons
    static let outline = Color(white: 0x39 / 255)     // dropdowns, fields, outlined buttons
    static let text = Color(white: 0xE3 / 255)
    static let detail = Color(white: 0xC6 / 255)
    static let dim = Color(white: 0xAA / 255)
    static let blue = Color(red: 0x22 / 255, green: 0x7B / 255, blue: 1)

    /// Onest, which bundle.sh puts in the app. A bare `swift run` falls back to the system font.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .custom("Onest", fixedSize: size).weight(weight) }
}

/// An SVG from Assets/icons at its own size.
struct SVGIcon: View {
    let name: String
    private static var cache: [String: NSImage] = [:]

    var body: some View {
        if let image = Self.cache[name] ?? Icons.load(name) {
            Image(nsImage: image).accessibilityHidden(true).onAppear { Self.cache[name] = image }
        }
    }
}

/// A heading over whatever it holds.
struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.font(14, .semibold)).foregroundStyle(Theme.dim).padding(.horizontal, 12).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// The outlined box rows sit in.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line))
    }
}

/// A name on the left, its control on the right.
struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.font(16, .medium))
                if let detail {
                    Text(detail).font(Theme.font(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            control
        }
    }
}

struct SettingsDivider: View {
    var body: some View { Theme.line.frame(height: 1).padding(.bottom, 4) }
}

/// A scrolling page of sections.
struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) { content }.padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 32)
        }
    }
}

/// Keep the hit area fixed while the label responds to a click.
struct SettingsPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(SettingsPress(pressed: configuration.isPressed))
    }
}

private struct SettingsPress: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    let pressed: Bool

    func body(content: Content) -> some View {
        content
            .opacity(pressed ? 0.72 : 1)
            .scaleEffect(pressed && !still ? 0.98 : 1)
            .animation(still ? nil : .smooth(duration: pressed ? 0.09 : 0.16), value: pressed)
    }
}

struct SettingsButton: ButtonStyle {
    enum Kind { case outline, filled, primary }
    var kind = Kind.outline
    var size: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, kind: kind, size: size) }

    private struct Face: View {
        let configuration: Configuration
        let kind: Kind
        let size: CGFloat
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            configuration.label.font(Theme.font(size, .bold)).foregroundStyle(configuration.role == .destructive ? Color.red : .white)
                .padding(.horizontal, min(size + 2, 16)).padding(.vertical, min(size - 6, 8))
                .background(kind == .primary ? Theme.blue : kind == .filled ? Theme.line : .clear, in: shape)
                .overlay(shape.strokeBorder(kind == .outline ? Theme.outline : .clear))
                .contentShape(shape)
                .opacity(enabled ? 1 : 0.4)
                .modifier(SettingsPress(pressed: configuration.isPressed))
        }
    }
}

/// The label, then the blue switch. Only the switch is clickable, so the label may hold its own buttons.
struct SettingsSwitch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    let name: String    // read out by VoiceOver

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer()
            Button { configuration.isOn.toggle() } label: {
                Capsule().fill(configuration.isOn ? Theme.blue : Theme.outline).frame(width: 44, height: 24)
                    .overlay {
                        Circle().fill(.white).frame(width: 20, height: 20)
                            .offset(x: configuration.isOn ? 10 : -10)
                    }
                    .animation(still ? nil : .smooth(duration: 0.18), value: configuration.isOn)
            }
            .buttonStyle(SettingsPressStyle())
            .accessibilityLabel(name).accessibilityValue(configuration.isOn ? "On" : "Off").accessibilityAddTraits(.isToggle)
        }
    }
}

extension View {
    /// The outlined box a dropdown's or field's content sits in.
    func outlined() -> some View {
        padding(.horizontal, 16).frame(minHeight: 37)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.outline))
            .contentShape(Rectangle())
    }

    func field(size: CGFloat = 14, height: CGFloat = 37, weight: Font.Weight = .regular, radius: CGFloat = 8, outline: Color = Theme.outline) -> some View {
        modifier(Field(size: size, height: height, weight: weight, radius: radius, outline: outline))
    }
}

/// A text field in an outlined box: a click anywhere in the box types into it, and the outline lights up while it does.
private struct Field: ViewModifier {
    let size: CGFloat
    let height: CGFloat
    let weight: Font.Weight
    let radius: CGFloat
    let outline: Color
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content.textFieldStyle(.plain).font(Theme.font(size, weight)).focused($focused)
            .padding(.horizontal, size).frame(minHeight: height)
            .background { Color.black.onTapGesture { focused = true } }
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(focused ? Theme.blue : outline).allowsHitTesting(false))
    }
}

/// What a dropdown shows while closed.
struct DropdownLabel: View {
    let title: String
    var width: CGFloat? = 160

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(Theme.font(14, .bold)).lineLimit(1)
            if width != nil { Spacer(minLength: 0) }
            SVGIcon(name: "settings-chevron")
        }
        .frame(width: width.map { $0 - 32 })
        .outlined()
    }
}

struct Dropdown<Value: Hashable>: View {
    let name: String
    @Binding var selection: Value
    let options: [Value]
    var width: CGFloat? = 160
    let title: (Value) -> String

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Toggle(title(option), isOn: Binding(get: { option == selection }, set: { _ in selection = option }))
            }
        } label: {
            DropdownLabel(title: title(selection), width: width)
        }
        .menuStyle(.button).buttonStyle(SettingsPressStyle()).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(name).accessibilityValue(title(selection))
    }
}

/// A percentage that looks like the dropdowns and opens a slider, so every value in between stays reachable.
struct PercentDropdown: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    @State private var open = false

    private var percent: String { "\(Int((value * 100).rounded()))%" }

    var body: some View {
        Button { open.toggle() } label: { DropdownLabel(title: percent) }
            .buttonStyle(SettingsPressStyle()).accessibilityLabel(name).accessibilityValue(percent)
            .popover(isPresented: $open, arrowEdge: .bottom) {
                Slider(value: $value, in: range).frame(width: 220).padding(16).accessibilityLabel(name)
            }
    }
}
