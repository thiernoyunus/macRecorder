import SwiftUI

struct ContentView: View {
    @StateObject private var camera = CameraService()
    private let durationTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            VStack(spacing: 18) {
                HeaderView(camera: camera)

                PreviewStage(camera: camera)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(alignment: .top, spacing: 14) {
                    CaptureControls(camera: camera)
                        .frame(maxWidth: .infinity)

                    FramingPanel(camera: camera)
                        .frame(width: 284)
                }
            }
            .padding(24)
        }
        .frame(minWidth: 980, minHeight: 700)
        .preferredColorScheme(.dark)
        .task {
            camera.start()
        }
        .onReceive(durationTimer) { _ in
            camera.updateRecordingDuration()
        }
    }
}

private struct HeaderView: View {
    @ObservedObject var camera: CameraService

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("macRecorder")
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                Text("Wide camera capture for the work before editing")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 8) {
                Circle()
                    .fill(camera.isRecording ? AppTheme.recording : AppTheme.accent)
                    .frame(width: 8, height: 8)
                Text(camera.isRecording ? "Recording \(formattedDuration(camera.recordingDuration))" : camera.statusMessage)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.white.opacity(0.07), in: Capsule())
        }
    }
}

private func formattedDuration(_ duration: TimeInterval) -> String {
    let totalSeconds = Int(duration.rounded(.down))
    return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
}
