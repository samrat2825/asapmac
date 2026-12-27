import AppKit
import AudioToolbox

enum Actions {
    /// Runs a button or gesture action. `.screenDraw`, `.mirror`, `.miniGames`, `.musicCards`, `.timer`, `.breathe`, `.speed`, `.contacts`, `.cards`, `.aiLimits`, `.tasks`, `.serverMonitor`, `.widget` and `.presenterNotes` are the Controller's and are ignored here.
    static func perform(_ a: ActionSpec) {
        switch a {
        case .playPause: mediaKey(16); case .next: mediaKey(17); case .previous: mediaKey(18)   // NX_KEYTYPE_PLAY, NEXT, PREVIOUS
        case .screenDraw, .mirror, .miniGames, .musicCards, .timer, .breathe, .speed, .contacts, .cards, .aiLimits, .tasks, .serverMonitor, .pickColor, .chat, .presenterNotes, .widget: break
        case .undo: key(6, .maskCommand); case .redo: key(6, [.maskCommand, .maskShift])
        case .copy: key(8, .maskCommand); case .paste: key(9, .maskCommand); case .selectAll: key(0, .maskCommand)
        case .screenshot: key(20, [.maskCommand, .maskShift])       // ⇧⌘3, the whole screen
        case .spotlight: key(49, .maskCommand)                        // ⌘space
        case .newTab: key(17, .maskCommand); case .closeTab: key(13, .maskCommand)
        case .lockScreen: key(12, [.maskCommand, .maskControl])      // ⌃⌘Q
        case .missionControl: NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
        case .snippet(let id): if let s = Store.shared.config.snippets.first(where: { $0.id == id }) { type(s.text) }
        // The system dialog, not an immediate shutdown: a stray stroke must not lose work.
        case .shutDown: NSAppleScript(source: "tell application \"loginwindow\" to «event aevtrsdn»")?.executeAndReturnError(nil)
        case .openFolder(let p): NSWorkspace.shared.open(URL(fileURLWithPath: p))
        case .openApp(let b): if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b) { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
        }
    }

    private static func mediaKey(_ key: Int32) {
        for down in [true, false] {
            let flag = down ? 0xa : 0xb
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(flag << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: Int(key << 16 | Int32(flag << 8)), data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private static func key(_ code: CGKeyCode, _ flags: CGEventFlags) {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    /// Types text into the front app. Flags are cleared so the hold key being down does not turn letters into shortcuts.
    static func type(_ text: String) {
        for chunk in text.map { String($0) } {
            var utf16 = Array(chunk.utf16)
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                e?.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
                e?.flags = []
                e?.post(tap: .cghidEventTap)
            }
        }
    }

    static func level(_ s: Dial) -> Double {
        switch s {
        case .volume:
            var v: Float32 = 0, size = UInt32(MemoryLayout<Float32>.size)
            var at = volumeAddress
            AudioObjectGetPropertyData(outputDevice, &at, 0, nil, &size, &v)
            return Double(v)
        case .brightness:
            var b: Float = 0
            if let f = displayServices("DisplayServicesGetBrightness") {
                _ = unsafeBitCast(f, to: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)(CGMainDisplayID(), &b)
            }
            return Double(b)
        }
    }

    static func setLevel(_ s: Dial, _ v: Double) {
        switch s {
        case .volume:
            var volume = Float32(v)
            var at = volumeAddress
            AudioObjectSetPropertyData(outputDevice, &at, 0, nil, UInt32(MemoryLayout<Float32>.size), &volume)
        case .brightness:
            if let f = displayServices("DisplayServicesSetBrightness") {
                _ = unsafeBitCast(f, to: (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)(CGMainDisplayID(), Float(v))
            }
        }
    }

    // CoreAudio, not AppleScript: a call costs well under a millisecond, so the slider can follow the finger.
    private static let volumeAddress = AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                                                  mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private static var outputDevice: AudioObjectID {
        var id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        var at = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &at, 0, nil, &size, &id)
        return id
    }

    // Private framework; it is how Control Center sets brightness. External displays without DDC are ignored.
    private static let ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static func displayServices(_ name: String) -> UnsafeMutableRawPointer? { ds.flatMap { dlsym($0, name) } }
}
