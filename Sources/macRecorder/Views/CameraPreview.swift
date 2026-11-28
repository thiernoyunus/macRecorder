import AVFoundation
import AppKit
import SwiftUI

struct CameraPreview: NSViewRepresentable {
    @ObservedObject var camera: CameraService

    func makeNSView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.update(camera: camera)
        return view
    }

    func updateNSView(_ nsView: PreviewView, context: Context) {
        nsView.update(camera: camera)
    }
}

final class PreviewView: NSView {
    private let previewLayer = AVCaptureVideoPreviewLayer()
    private var previewZoom = 1.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer = CALayer()
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.masksToBounds = true
        previewLayer.videoGravity = .resizeAspect
        previewLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer?.addSublayer(previewLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        previewLayer.bounds = bounds
        previewLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        previewLayer.setAffineTransform(CGAffineTransform(scaleX: previewZoom, y: previewZoom))
    }

    func update(camera: CameraService) {
        previewZoom = camera.zoomFactor
        previewLayer.session = camera.session
        previewLayer.videoGravity = camera.orientation == .portrait ? .resizeAspectFill : .resizeAspect
        needsLayout = true
        guard let connection = previewLayer.connection else { return }

        if connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = camera.isMirrored
        }
    }
}
