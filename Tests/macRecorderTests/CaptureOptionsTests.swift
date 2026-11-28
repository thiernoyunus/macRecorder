import XCTest
@testable import macRecorder

final class CaptureOptionsTests: XCTestCase {
    func testKnownProfilesStayOrderedFromHighestToLowestResolution() {
        XCTAssertEqual(CaptureProfile.known.map(\.id), ["4k", "1080p", "720p"])
        XCTAssertEqual(CaptureProfile.fourK.width, 3840)
        XCTAssertEqual(CaptureProfile.fourK.height, 2160)
    }

    func testOrientationRatiosMatchLandscapeAndPortraitCapture() {
        XCTAssertEqual(CaptureOrientation.landscape.aspectRatio, 16.0 / 9.0, accuracy: 0.001)
        XCTAssertEqual(CaptureOrientation.portrait.aspectRatio, 9.0 / 16.0, accuracy: 0.001)
    }
}
