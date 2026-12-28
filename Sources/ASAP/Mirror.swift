import AVFoundation
import SwiftUI
import VideoToolbox

/// The front camera as a stream of images, running only while the pad shows the mirror.
/// Images, not a preview layer, so the pad can spin with the picture in it. Nothing is recorded.
@Observable final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private(set) var frame: CGImage?
    private(set) var problem: String?
    @ObservationIgnored private var wanted = false
    @ObservationIgnored private let session = AVCaptureSession()
    @ObservationIgnored private let queue = DispatchQueue(label: "com.asap.camera")   // start and stop stay in order

    func start() {
        wanted = true
        problem = nil
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async { [self] in
                guard wanted else { return }   // closed while macOS was still asking
                guard granted else { problem = "Allow ASAP under System Settings › Privacy & Security › Camera"; return }
                queue.async { [self] in
                    if configure() { session.startRunning() } else { DispatchQueue.main.async { self.problem = "No camera found" } }
                }
            }
        }
    }

    func stop() {
        wanted = false
        frame = nil
        queue.async { [self] in if session.isRunning { session.stopRunning() } }
    }

    private func configure() -> Bool {
        if !session.inputs.isEmpty { return true }
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return false }
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: DispatchQueue(label: "com.asap.camera.frames"))
        guard session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        return true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image)
        DispatchQueue.main.async { [self] in if wanted { frame = image } }
    }
}

/// The card under the notch with the camera in it. The camera runs only while the card is up.
@Observable final class Mirror {
    private(set) var open = false
    let camera = Camera()
    @ObservationIgnored var onClick: () -> Void = {}
    @ObservationIgnored private let card = NotchPanel(size: MirrorView.size, drop: 16, fitted: true)

    func toggle() {
        if open { close(); return }
        open = true
        camera.start()
        show()
    }

    func close() {
        guard open else { return }
        open = false
        camera.stop()
        card.hide()
    }

    func contains(_ p: NSPoint) -> Bool { card.contains(p) }

    /// Out of the way for a screenshot, and back.
    func setHidden(_ hidden: Bool) {
        guard open else { return }
        hidden ? card.hide() : show()
    }

    private func show() {
        card.show { MirrorView(camera: self.camera).onTapGesture { [weak self] in self?.onClick() } }
    }
}

struct MirrorView: View {
    static let size = CGSize(width: 471, height: 280)

    var camera: Camera
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            Color.black
            if let frame = camera.frame {
                Color.clear.overlay(Image(decorative: frame, scale: 1).resizable().scaledToFill().scaleEffect(x: -1))   // as in a mirror
                    .clipped()
                    .transition(.opacity)
            } else {
                Text(camera.problem ?? "Starting camera…").font(Theme.font(12)).multilineTextAlignment(.center).padding()
            }
        }
        .animation(still ? nil : .easeOut(duration: 0.25), value: camera.frame == nil)
        .foregroundStyle(.white)
        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        .contentShape(Rectangle())
    }
}
