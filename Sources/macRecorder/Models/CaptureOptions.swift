import Foundation

struct CaptureProfile: Identifiable, Hashable {
    let id: String
    let title: String
    let width: Int32
    let height: Int32
    let frameRate: Double

    var resolutionLabel: String {
        switch id {
        case "4k": return "4K"
        case "1080p": return "1080p"
        case "720p": return "720p"
        default: return title
        }
    }

    static let fourK = CaptureProfile(id: "4k", title: "4K • 30 fps", width: 3840, height: 2160, frameRate: 30)
    static let fullHD = CaptureProfile(id: "1080p", title: "1080p • 30 fps", width: 1920, height: 1080, frameRate: 30)
    static let hd = CaptureProfile(id: "720p", title: "720p • 30 fps", width: 1280, height: 720, frameRate: 30)

    static let known = [fourK, fullHD, hd]
}

enum CaptureOrientation: String, CaseIterable, Identifiable {
    case landscape
    case portrait

    var id: String { rawValue }

    var title: String {
        rawValue.capitalized
    }

    var symbolName: String {
        self == .landscape ? "rectangle" : "rectangle.portrait"
    }

    var aspectRatio: CGFloat {
        self == .landscape ? 16.0 / 9.0 : 9.0 / 16.0
    }
}

struct DeviceOption: Identifiable, Hashable {
    let id: String
    let name: String
}
