import AppKit
import SwiftUI

@main
struct macRecorderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("macRecorder") {
            ContentView()
        }
        .defaultSize(width: 1160, height: 820)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About macRecorder") {
                    NSApp.orderFrontStandardAboutPanel(options: [
                        .applicationName: "macRecorder",
                        .applicationIcon: NSApp.applicationIconImage as Any,
                        .credits: NSAttributedString(
                            string: "A camera recorder for Mac.",
                            attributes: [
                                .font: NSFont.systemFont(ofSize: 13),
                                .foregroundColor: NSColor.labelColor
                            ]
                        )
                    ])
                }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
