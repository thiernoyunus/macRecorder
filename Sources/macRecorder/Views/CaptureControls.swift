import SwiftUI

struct CaptureControls: View {
    @ObservedObject var camera: CameraService

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Capture", systemImage: "record.circle")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                ProfileMenu(camera: camera)
            }

            HStack(spacing: 8) {
                OrientationPicker(camera: camera)
                    .frame(width: 218)

                DeviceMenu(
                    title: camera.selectedCameraName,
                    symbol: "video",
                    options: camera.availableCameras,
                    selectedID: camera.selectedCameraID,
                    action: camera.selectCamera
                )

                DeviceMenu(
                    title: camera.selectedMicrophoneName,
                    symbol: "mic",
                    options: camera.availableMicrophones,
                    selectedID: camera.selectedMicrophoneID,
                    action: camera.selectMicrophone
                )
            }

            Divider()
                .overlay(AppTheme.border)

            HStack(spacing: 12) {
                if camera.lastRecordingURL != nil {
                    Button {
                        camera.openRecordingsFolder()
                    } label: {
                        Label("Open recordings", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }

                Spacer()

                Button {
                    if camera.isRecording {
                        camera.stopRecording()
                    } else {
                        camera.startRecording()
                    }
                } label: {
                    Label(camera.isRecording ? "Stop recording" : "Start recording", systemImage: camera.isRecording ? "stop.fill" : "record.circle.fill")
                        .frame(minWidth: 156)
                }
                .buttonStyle(.borderedProminent)
                .tint(camera.isRecording ? AppTheme.recording : AppTheme.accentMuted)
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(!camera.isRecording && !camera.canRecord)
            }

            if let errorMessage = camera.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.warning)
                    .lineLimit(2)
            }
        }
        .padding(18)
        .recorderPanel()
    }
}

private struct OrientationPicker: View {
    @ObservedObject var camera: CameraService

    var body: some View {
        Picker("Orientation", selection: Binding(
            get: { camera.orientation },
            set: { camera.setOrientation($0) }
        )) {
            ForEach(CaptureOrientation.allCases) { orientation in
                Label(orientation.title, systemImage: orientation.symbolName)
                    .tag(orientation)
            }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
    }
}

private struct ProfileMenu: View {
    @ObservedObject var camera: CameraService

    var body: some View {
        Menu {
            ForEach(camera.availableProfiles) { profile in
                Button {
                    camera.selectProfile(profile)
                } label: {
                    HStack {
                        Text(profile.title)
                        if profile == camera.selectedProfile {
                            Spacer()
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            ControlChip(title: camera.selectedProfile.title, symbol: "4k.tv")
        }
        .menuStyle(.borderlessButton)
        .help("Choose the camera capture format. 4K keeps the camera's highest available resolution.")
    }
}

private struct DeviceMenu: View {
    let title: String
    let symbol: String
    let options: [DeviceOption]
    let selectedID: String?
    let action: (String) -> Void

    var body: some View {
        Menu {
            if options.isEmpty {
                Text("No device found")
            } else {
                ForEach(options) { option in
                    Button {
                        action(option.id)
                    } label: {
                        HStack {
                            Text(option.name)
                            if option.id == selectedID {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        } label: {
            ControlChip(title: title, symbol: symbol)
        }
        .menuStyle(.borderlessButton)
        .help(title)
    }
}

private struct ControlChip: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(AppTheme.accent)
            Text(title)
                .lineLimit(1)
                .truncationMode(.middle)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.panelStrong, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 1)
        }
    }
}
