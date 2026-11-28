import SwiftUI

struct FramingPanel: View {
    @ObservedObject var camera: CameraService

    private var sliderUpperBound: Double {
        max(camera.maximumZoom, camera.minimumZoom + 0.1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label("Frame", systemImage: "viewfinder")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("Manual")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppTheme.accent)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Zoom")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text(String(format: "%.1fx", camera.zoomFactor))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(AppTheme.accent)
                }

                Slider(
                    value: Binding(
                        get: { camera.zoomFactor },
                        set: { camera.setZoom($0) }
                    ),
                    in: camera.minimumZoom...sliderUpperBound,
                    step: 0.05
                )
                .tint(AppTheme.accent)
                .disabled(!camera.isZoomSupported)

                HStack {
                    Text("1.0x • widest")
                    Spacer()
                    Text(camera.isZoomSupported ? String(format: "%.1fx max", camera.maximumZoom) : "Zoom unavailable")
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }

            Divider()
                .overlay(AppTheme.border)

            Toggle(isOn: Binding(
                get: { camera.isMirrored },
                set: { camera.setMirrored($0) }
            )) {
                Label("Mirror camera", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                    .font(.system(size: 12, weight: .medium))
            }
            .toggleStyle(.switch)
            .tint(AppTheme.accent)

            VStack(alignment: .leading, spacing: 7) {
                Label("Native capture", systemImage: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.accent)
                Text("1.0x keeps the full Logitech view. Higher values crop the live 4K frame and carry through to the recording.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .recorderPanel()
    }
}
