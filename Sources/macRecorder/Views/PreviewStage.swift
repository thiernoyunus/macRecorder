import SwiftUI

struct PreviewStage: View {
    @ObservedObject var camera: CameraService

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [Color(red: 0.08, green: 0.17, blue: 0.17), Color(white: 0.04)],
                center: .center,
                startRadius: 0,
                endRadius: 400
            )

            if camera.hasCameraPermission && camera.isSessionRunning {
                CameraPreview(camera: camera)
            }

            if !camera.hasCameraPermission {
                PreviewMessage(
                    symbol: "video.slash",
                    title: "Camera preview is off",
                    detail: camera.statusMessage,
                    actionTitle: "Open Camera Settings",
                    action: camera.openCameraPrivacySettings
                )
            } else if !camera.isSessionRunning {
                PreviewMessage(
                    symbol: "camera.metering.unknown",
                    title: camera.availableCameras.isEmpty ? "Connect a camera" : "Starting preview…",
                    detail: camera.availableCameras.isEmpty ? "Connect a camera or choose one from the camera menu." : "The camera will appear here when it is ready."
                )
            }

            VStack {
                HStack {
                    Spacer()
                    HStack(spacing: 7) {
                        Circle()
                            .fill(camera.isRecording ? AppTheme.recording : Color.white.opacity(0.85))
                            .frame(width: 7, height: 7)
                        Text(camera.isRecording ? "Recording" : "Preview")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.72), in: Capsule())
                }
                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: camera.orientation.symbolName)
                    Text("\(camera.selectedProfile.title)  •  \(camera.selectedCameraName)")
                        .lineLimit(1)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Color.black.opacity(0.68), in: Capsule())
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
        }
        .aspectRatio(camera.orientation.aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.13), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.24), radius: 22, y: 10)
    }
}

private struct PreviewMessage: View {
    let symbol: String
    let title: String
    let detail: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(AppTheme.accent)

            Text(title)
                .font(.system(size: 20, weight: .semibold, design: .rounded))

            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.accentMuted)
                    .controlSize(.small)
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .padding(30)
    }
}
