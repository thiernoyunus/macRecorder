import AVFoundation
import AppKit
import Combine
import CoreImage
import CoreMedia
import Foundation
import ImageIO

final class CameraService: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()

    @Published private(set) var availableCameras: [DeviceOption] = []
    @Published private(set) var availableMicrophones: [DeviceOption] = []
    @Published private(set) var selectedCameraID: String?
    @Published private(set) var selectedMicrophoneID: String?
    @Published private(set) var availableProfiles = CaptureProfile.known
    @Published private(set) var selectedProfile = CaptureProfile.fourK
    @Published private(set) var orientation: CaptureOrientation = .landscape
    @Published private(set) var isMirrored = true
    @Published private(set) var zoomFactor = 1.0
    @Published private(set) var minimumZoom = 1.0
    @Published private(set) var maximumZoom = 1.0
    @Published private(set) var isZoomSupported = false
    @Published private(set) var isSessionRunning = false
    @Published private(set) var isRecording = false
    @Published private(set) var recordingDuration: TimeInterval = 0
    @Published private(set) var lastRecordingURL: URL?
    @Published private(set) var statusMessage = "Looking for cameras…"
    @Published private(set) var errorMessage: String?
    @Published private(set) var hasCameraPermission = false
    @Published private(set) var hasMicrophonePermission = false

    private let sessionQueue = DispatchQueue(label: "com.macrecorder.capture-session")
    private let sampleBufferQueue = DispatchQueue(label: "com.macrecorder.sample-buffers")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private let ciContext = CIContext()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var isConfigured = false
    private var hasStarted = false
    private var recordingStartedAt: Date?

    private var recordingRequested = false
    private var isFinishingRecording = false
    private var pendingRecordingURL: URL?
    private var assetWriter: AVAssetWriter?
    private var videoWriterInput: AVAssetWriterInput?
    private var audioWriterInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?

    private let digitalZoomLimit = 3.0

    override init() {
        super.init()
        refreshDevices()
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        refreshDevices()

        let videoStatus = AVCaptureDevice.authorizationStatus(for: .video)
        let audioStatus = AVCaptureDevice.authorizationStatus(for: .audio)

        if videoStatus == .denied || videoStatus == .restricted {
            publish {
                self.hasCameraPermission = false
                self.statusMessage = "Camera access is off"
            }
            return
        }

        if videoStatus == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
                self?.requestAudioAccessAndConfigure()
            }
        } else if audioStatus == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                self?.finishPermissionFlow()
            }
        } else {
            finishPermissionFlow()
        }
    }

    func retryPermissions() {
        hasStarted = false
        start()
    }

    func refreshDevices() {
        let cameras = videoDevices()
        let microphones = audioDevices()

        availableCameras = cameras.map { DeviceOption(id: $0.uniqueID, name: $0.localizedName) }
        availableMicrophones = microphones.map { DeviceOption(id: $0.uniqueID, name: $0.localizedName) }

        if selectedCameraID == nil || !availableCameras.contains(where: { $0.id == selectedCameraID }) {
            selectedCameraID = cameras.first?.uniqueID
        }
        if selectedMicrophoneID == nil || !availableMicrophones.contains(where: { $0.id == selectedMicrophoneID }) {
            selectedMicrophoneID = microphones.first?.uniqueID
        }
    }

    func selectCamera(_ id: String) {
        selectedCameraID = id
        let profile = selectedProfile
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevices().first(where: { $0.uniqueID == id }) else { return }
            self.replaceVideoInputOnQueue(with: device)
            self.applyProfileOnQueue(profile)
            self.applyConnectionsOnQueue()
        }
    }

    func selectMicrophone(_ id: String) {
        selectedMicrophoneID = id
        sessionQueue.async { [weak self] in
            guard let self, let device = self.audioDevices().first(where: { $0.uniqueID == id }) else { return }
            self.replaceAudioInputOnQueue(with: device)
        }
    }

    func selectProfile(_ profile: CaptureProfile) {
        guard availableProfiles.contains(profile) else { return }
        selectedProfile = profile
        statusMessage = "Applying \(profile.title)…"
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.applyProfileOnQueue(profile)
            self.applyConnectionsOnQueue()
        }
    }

    func setOrientation(_ orientation: CaptureOrientation) {
        self.orientation = orientation
        sessionQueue.async { [weak self] in
            self?.applyConnectionsOnQueue()
        }
    }

    func setMirrored(_ mirrored: Bool) {
        isMirrored = mirrored
        sessionQueue.async { [weak self] in
            self?.applyConnectionsOnQueue()
        }
    }

    func setZoom(_ value: Double) {
        let clampedValue = min(max(value, minimumZoom), maximumZoom)
        publish { self.zoomFactor = clampedValue }
    }

    func startRecording() {
        guard hasCameraPermission, isSessionRunning else {
            errorMessage = "Start the camera preview before recording."
            return
        }

        let url = nextRecordingURL()
        sampleBufferQueue.async { [weak self] in
            guard let self, !self.recordingRequested else { return }
            self.recordingRequested = true
            self.isFinishingRecording = false
            self.pendingRecordingURL = url
        }

        publish {
            self.isRecording = true
            self.recordingStartedAt = Date()
            self.recordingDuration = 0
            self.lastRecordingURL = nil
            self.errorMessage = nil
            self.statusMessage = "Recording \(self.selectedProfile.resolutionLabel)…"
        }
    }

    func stopRecording() {
        sampleBufferQueue.async { [weak self] in
            guard let self, self.recordingRequested || self.assetWriter != nil else { return }
            self.recordingRequested = false
            self.finishWriterOnCaptureQueue()
        }
    }

    func updateRecordingDuration() {
        guard isRecording, let recordingStartedAt else { return }
        recordingDuration = Date().timeIntervalSince(recordingStartedAt)
    }

    func openRecordingsFolder() {
        NSWorkspace.shared.open(recordingsFolder())
    }

    func openCameraPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") else { return }
        NSWorkspace.shared.open(url)
    }

    func openMicrophonePrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") else { return }
        NSWorkspace.shared.open(url)
    }

    var selectedCameraName: String {
        availableCameras.first(where: { $0.id == selectedCameraID })?.name ?? "No camera"
    }

    var selectedMicrophoneName: String {
        availableMicrophones.first(where: { $0.id == selectedMicrophoneID })?.name ?? "No microphone"
    }

    var canRecord: Bool {
        hasCameraPermission && isSessionRunning && !isRecording
    }

    private func requestAudioAccessAndConfigure() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                self?.finishPermissionFlow()
            }
        } else {
            finishPermissionFlow()
        }
    }

    private func finishPermissionFlow() {
        let cameraAllowed = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        let microphoneAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized

        publish {
            self.hasCameraPermission = cameraAllowed
            self.hasMicrophonePermission = microphoneAllowed
            self.statusMessage = cameraAllowed ? "Starting camera…" : "Camera access is off"
        }

        guard cameraAllowed else { return }
        configureSession()
    }

    private func configureSession() {
        let cameraID = selectedCameraID
        let microphoneID = selectedMicrophoneID

        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.isConfigured {
                if !self.session.isRunning { self.session.startRunning() }
                self.publish { self.isSessionRunning = self.session.isRunning }
                return
            }

            let cameras = self.videoDevices()
            let microphones = self.audioDevices()
            let camera = cameras.first(where: { $0.uniqueID == cameraID }) ?? cameras.first
            let microphone = microphones.first(where: { $0.uniqueID == microphoneID }) ?? microphones.first

            self.session.beginConfiguration()

            if let camera, let input = try? AVCaptureDeviceInput(device: camera), self.session.canAddInput(input) {
                self.session.addInput(input)
                self.videoInput = input
            }

            if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
               let microphone,
               let input = try? AVCaptureDeviceInput(device: microphone),
               self.session.canAddInput(input) {
                self.session.addInput(input)
                self.audioInput = input
            }

            self.videoOutput.videoSettings = nil
            self.videoOutput.alwaysDiscardsLateVideoFrames = true
            self.videoOutput.setSampleBufferDelegate(self, queue: self.sampleBufferQueue)
            if self.session.canAddOutput(self.videoOutput) {
                self.session.addOutput(self.videoOutput)
            }

            self.audioOutput.setSampleBufferDelegate(self, queue: self.sampleBufferQueue)
            if self.session.canAddOutput(self.audioOutput) {
                self.session.addOutput(self.audioOutput)
            }

            self.session.commitConfiguration()
            self.isConfigured = true

            if let device = self.videoInput?.device {
                let profiles = self.profiles(for: device)
                let profile = profiles.contains(self.selectedProfile) ? self.selectedProfile : (profiles.first ?? CaptureProfile.fullHD)
                self.publish {
                    self.availableProfiles = profiles.isEmpty ? [profile] : profiles
                    self.selectedProfile = profile
                    self.selectedCameraID = device.uniqueID
                    self.selectedMicrophoneID = self.audioInput?.device.uniqueID
                    self.minimumZoom = 1.0
                    self.maximumZoom = self.digitalZoomLimit
                    self.zoomFactor = 1.0
                    self.isZoomSupported = true
                }
                self.applyProfileOnQueue(profile)
            }

            self.applyConnectionsOnQueue()
            self.session.startRunning()

            let isRunning = self.session.isRunning
            let cameraName = self.videoInput?.device.localizedName ?? "Camera"
            self.publish {
                self.isSessionRunning = isRunning
                self.statusMessage = isRunning ? "Ready • \(cameraName)" : "Camera could not start"
                if !self.hasMicrophonePermission {
                    self.statusMessage = isRunning ? "Ready • microphone access is off" : self.statusMessage
                }
            }
        }
    }

    private func replaceVideoInputOnQueue(with device: AVCaptureDevice) {
        session.beginConfiguration()
        let previousInput = videoInput
        if let previousInput { session.removeInput(previousInput) }

        do {
            let newInput = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(newInput) else { throw NSError(domain: "macRecorder", code: 1) }
            session.addInput(newInput)
            videoInput = newInput
            session.commitConfiguration()
            publish {
                self.errorMessage = nil
                self.statusMessage = "Ready • \(device.localizedName)"
            }
        } catch {
            if let previousInput, session.canAddInput(previousInput) {
                session.addInput(previousInput)
                videoInput = previousInput
            }
            session.commitConfiguration()
            publish { self.errorMessage = "Could not switch to \(device.localizedName)." }
        }
    }

    private func replaceAudioInputOnQueue(with device: AVCaptureDevice) {
        session.beginConfiguration()
        let previousInput = audioInput
        if let previousInput { session.removeInput(previousInput) }

        do {
            let newInput = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(newInput) else { throw NSError(domain: "macRecorder", code: 2) }
            session.addInput(newInput)
            audioInput = newInput
            session.commitConfiguration()
            publish { self.errorMessage = nil }
        } catch {
            if let previousInput, session.canAddInput(previousInput) {
                session.addInput(previousInput)
                audioInput = previousInput
            }
            session.commitConfiguration()
            publish { self.errorMessage = "Could not switch to \(device.localizedName)." }
        }
    }

    private func applyProfileOnQueue(_ requestedProfile: CaptureProfile) {
        guard let device = videoInput?.device else { return }

        let profiles = profiles(for: device)
        let profile = profiles.first(where: { $0.id == requestedProfile.id }) ?? profiles.first
        guard let profile,
              let format = bestFormat(for: profile, on: device),
              let frameRateRange = format.videoSupportedFrameRateRanges.first(where: {
                  $0.minFrameRate <= profile.frameRate + 0.1 && profile.frameRate <= $0.maxFrameRate + 0.1
              }) else {
            publish { self.errorMessage = "The selected camera did not expose a supported recording format." }
            return
        }

        session.beginConfiguration()
        let preset: AVCaptureSession.Preset = profile.id == "4k" ? .hd4K3840x2160 : (profile.id == "1080p" ? .hd1920x1080 : .hd1280x720)
        if session.canSetSessionPreset(preset) {
            session.sessionPreset = preset
        }

        do {
            try device.lockForConfiguration()
            device.activeFormat = format
            device.activeVideoMinFrameDuration = frameRateRange.minFrameDuration
            device.activeVideoMaxFrameDuration = frameRateRange.minFrameDuration
            device.unlockForConfiguration()
            session.commitConfiguration()
        } catch {
            session.commitConfiguration()
            publish { self.errorMessage = "The camera could not switch to \(profile.title)." }
            return
        }

        publish {
            self.availableProfiles = profiles
            self.selectedProfile = profile
            self.minimumZoom = 1.0
            self.maximumZoom = self.digitalZoomLimit
            self.zoomFactor = min(max(self.zoomFactor, 1.0), self.digitalZoomLimit)
            self.isZoomSupported = true
            self.statusMessage = "Ready • \(device.localizedName)"
        }
    }

    private func applyConnectionsOnQueue() {
        guard let connection = videoOutput.connection(with: .video) else { return }

        if connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
    }

    private func videoDevices() -> [AVCaptureDevice] {
        if #available(macOS 14.0, *) {
            return AVCaptureDevice.DiscoverySession(
                deviceTypes: [.external, .builtInWideAngleCamera, .continuityCamera, .deskViewCamera],
                mediaType: .video,
                position: .unspecified
            ).devices
        }

        return AVCaptureDevice.DiscoverySession(
            deviceTypes: [.externalUnknown, .builtInWideAngleCamera],
            mediaType: .video,
            position: .unspecified
        ).devices
    }

    private func audioDevices() -> [AVCaptureDevice] {
        if #available(macOS 14.0, *) {
            return AVCaptureDevice.DiscoverySession(
                deviceTypes: [.microphone],
                mediaType: .audio,
                position: .unspecified
            ).devices
        }

        return AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInMicrophone],
            mediaType: .audio,
            position: .unspecified
        ).devices
    }

    private func profiles(for device: AVCaptureDevice) -> [CaptureProfile] {
        CaptureProfile.known.filter { profile in
            device.formats.contains { format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                return dimensions.width == profile.width
                    && dimensions.height == profile.height
                    && format.videoSupportedFrameRateRanges.contains {
                        $0.minFrameRate <= profile.frameRate + 0.1 && profile.frameRate <= $0.maxFrameRate + 0.1
                    }
            }
        }
    }

    private func bestFormat(for profile: CaptureProfile, on device: AVCaptureDevice) -> AVCaptureDevice.Format? {
        device.formats
            .filter { format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                return dimensions.width == profile.width
                    && dimensions.height == profile.height
                    && format.videoSupportedFrameRateRanges.contains {
                        $0.minFrameRate <= profile.frameRate + 0.1 && profile.frameRate <= $0.maxFrameRate + 0.1
                    }
            }
            .max { left, right in
                let leftRange = left.videoSupportedFrameRateRanges.first?.maxFrameRate ?? 0
                let rightRange = right.videoSupportedFrameRateRanges.first?.maxFrameRate ?? 0
                return leftRange < rightRange
            }
    }

    private func nextRecordingURL() -> URL {
        let folder = recordingsFolder()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let filename = "macRecorder \(formatter.string(from: Date())).mp4"
        return folder.appendingPathComponent(filename)
    }

    private func recordingsFolder() -> URL {
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return movies.appendingPathComponent("macRecorder", isDirectory: true)
    }

    private func configureWriterOnCaptureQueue(from sampleBuffer: CMSampleBuffer) -> Bool {
        guard let url = pendingRecordingURL,
              let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) else {
            return false
        }

        let sourceDimensions = CMVideoFormatDescriptionGetDimensions(formatDescription)
        let sourceWidth = Int(sourceDimensions.width)
        let sourceHeight = Int(sourceDimensions.height)
        let outputWidth = orientation == .portrait ? sourceHeight : sourceWidth
        let outputHeight = orientation == .portrait ? sourceWidth : sourceHeight

        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
            let bitRate = selectedProfile.id == "4k" ? 50_000_000 : (selectedProfile.id == "1080p" ? 16_000_000 : 8_000_000)
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: outputWidth,
                AVVideoHeightKey: outputHeight,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: bitRate,
                    AVVideoExpectedSourceFrameRateKey: selectedProfile.frameRate,
                    AVVideoMaxKeyFrameIntervalKey: Int(selectedProfile.frameRate * 2)
                ]
            ]
            let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            videoInput.expectsMediaDataInRealTime = true
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: videoInput,
                sourcePixelBufferAttributes: [
                    String(kCVPixelBufferPixelFormatTypeKey): Int(kCVPixelFormatType_32BGRA),
                    String(kCVPixelBufferWidthKey): outputWidth,
                    String(kCVPixelBufferHeightKey): outputHeight
                ]
            )

            guard writer.canAdd(videoInput) else { return false }
            writer.add(videoInput)

            var audioInput: AVAssetWriterInput?
            if hasMicrophonePermission {
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVNumberOfChannelsKey: 2,
                    AVSampleRateKey: 44_100,
                    AVEncoderBitRateKey: 128_000
                ]
                let input = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
                input.expectsMediaDataInRealTime = true
                if writer.canAdd(input) {
                    writer.add(input)
                    audioInput = input
                }
            }

            guard writer.startWriting() else { return false }
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))

            assetWriter = writer
            videoWriterInput = videoInput
            audioWriterInput = audioInput
            pixelBufferAdaptor = adaptor
            return true
        } catch {
            publish { self.errorMessage = "Could not start the 4K recording file." }
            return false
        }
    }

    private func appendVideoSampleBufferOnCaptureQueue(_ sampleBuffer: CMSampleBuffer) {
        if assetWriter == nil && recordingRequested {
            guard configureWriterOnCaptureQueue(from: sampleBuffer) else {
                recordingRequested = false
                publish {
                    self.isRecording = false
                    self.statusMessage = "Recording failed"
                }
                return
            }
        }

        guard recordingRequested || assetWriter != nil,
              let writer = assetWriter,
              writer.status == .writing,
              let input = videoWriterInput,
              let adaptor = pixelBufferAdaptor,
              input.isReadyForMoreMediaData,
              let sourceBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let outputBuffer = makeOutputPixelBuffer(from: sourceBuffer, adaptor: adaptor) else {
            return
        }

        adaptor.append(outputBuffer, withPresentationTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
    }

    private func appendAudioSampleBufferOnCaptureQueue(_ sampleBuffer: CMSampleBuffer) {
        guard let writer = assetWriter,
              writer.status == .writing,
              recordingRequested,
              let input = audioWriterInput,
              input.isReadyForMoreMediaData else {
            return
        }
        input.append(sampleBuffer)
    }

    private func makeOutputPixelBuffer(from sourceBuffer: CVPixelBuffer, adaptor: AVAssetWriterInputPixelBufferAdaptor) -> CVPixelBuffer? {
        guard let pool = adaptor.pixelBufferPool else { return nil }

        var outputBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &outputBuffer) == kCVReturnSuccess,
              let outputBuffer else { return nil }

        var image = CIImage(cvPixelBuffer: sourceBuffer)
        if isMirrored {
            image = image.oriented(.upMirrored)
        }

        let extent = image.extent
        let targetAspect = orientation == .portrait ? 9.0 / 16.0 : 16.0 / 9.0
        let zoom = max(1.0, zoomFactor)
        let maxCropWidth = extent.height * targetAspect
        let maxCropHeight = extent.width / targetAspect
        let cropWidth = min(extent.width / zoom, maxCropWidth)
        let cropHeight = min(extent.height / zoom, maxCropHeight)
        let cropRect = CGRect(
            x: extent.midX - cropWidth / 2,
            y: extent.midY - cropHeight / 2,
            width: cropWidth,
            height: cropHeight
        ).integral

        let cropped = image.cropped(to: cropRect)
        let outputWidth = CVPixelBufferGetWidth(outputBuffer)
        let outputHeight = CVPixelBufferGetHeight(outputBuffer)
        let scaleX = CGFloat(outputWidth) / cropRect.width
        let scaleY = CGFloat(outputHeight) / cropRect.height
        let scaled = cropped.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        let normalized = scaled.transformed(by: CGAffineTransform(translationX: -scaled.extent.origin.x, y: -scaled.extent.origin.y))

        ciContext.render(
            normalized,
            to: outputBuffer,
            bounds: CGRect(x: 0, y: 0, width: outputWidth, height: outputHeight),
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return outputBuffer
    }

    private func finishWriterOnCaptureQueue() {
        guard !isFinishingRecording else { return }
        guard let writer = assetWriter else {
            publish {
                self.isRecording = false
                self.recordingStartedAt = nil
                self.recordingDuration = 0
            }
            return
        }

        isFinishingRecording = true
        videoWriterInput?.markAsFinished()
        audioWriterInput?.markAsFinished()
        let url = pendingRecordingURL
        writer.finishWriting { [weak self] in
            guard let self else { return }
            let writerError = writer.error
            self.assetWriter = nil
            self.videoWriterInput = nil
            self.audioWriterInput = nil
            self.pixelBufferAdaptor = nil
            self.pendingRecordingURL = nil
            self.isFinishingRecording = false

            self.publish {
                self.isRecording = false
                self.recordingStartedAt = nil
                self.recordingDuration = 0
                if let writerError {
                    self.errorMessage = "Recording stopped: \(writerError.localizedDescription)"
                    self.statusMessage = "Recording failed"
                } else if let url {
                    self.lastRecordingURL = url
                    self.statusMessage = "Saved to Movies/macRecorder"
                }
            }
        }
    }

    private func publish(_ updates: @escaping () -> Void) {
        if Thread.isMainThread {
            updates()
        } else {
            DispatchQueue.main.async(execute: updates)
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === videoOutput {
            appendVideoSampleBufferOnCaptureQueue(sampleBuffer)
        } else if output === audioOutput {
            appendAudioSampleBufferOnCaptureQueue(sampleBuffer)
        }
    }
}
