import AppKit
import AVFoundation
import SwiftUI

/// A small mirror of what the timelapse camera sees, in the corner of the Focus screen
/// while a block is recording.
struct TimelapsePreview: View {
    @AppStorage(Timelapse.previewKey) private var showsPreview = true
    private var timelapse: Timelapse { Timelapse.shared }

    var body: some View {
        if showsPreview, timelapse.isRecording, let camera = timelapse.camera {
            CameraPreviewLayer(camera: camera)
            .frame(width: 192, height: 108)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(NonnaTheme.line, lineWidth: 0.8)
            }
            .overlay(alignment: .topLeading) {
                Label("Timelapse", systemImage: "record.circle")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(7)
            }
            .overlay(alignment: .topTrailing) {
                Button {
                    showsPreview = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(7)
                .help("Hide the preview. The timelapse keeps recording. Turn it back on in Settings.")
            }
            .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
            .transition(.opacity)
        }
    }
}

/// Shows the recorder's preview layer, which the system draws. The layer stays connected
/// when this view goes away, so the camera's speed never changes mid-recording.
private struct CameraPreviewLayer: NSViewRepresentable {
    let camera: CameraSession

    func makeNSView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.show(camera)
        return view
    }

    func updateNSView(_ view: PreviewView, context: Context) { view.show(camera) }

    final class PreviewView: NSView {
        private var preview: CALayer?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        func show(_ camera: CameraSession) {
            camera.attachPreview()
            guard preview !== camera.preview else { return }
            preview?.removeFromSuperlayer()
            camera.preview.videoGravity = .resizeAspectFill
            preview = camera.preview
            layer?.addSublayer(camera.preview)
            needsLayout = true
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview?.frame = bounds
            CATransaction.commit()
        }
    }
}
