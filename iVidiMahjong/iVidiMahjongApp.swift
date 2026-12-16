import SwiftUI

@main
struct iVidiMahjongApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif

    #if DEBUG
    /// Debug builds only: `-ividimahjong-debug-reset YES` starts with no saved data, so UI
    /// tests always begin from a first launch.
    init() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "ividimahjong-debug-reset"), let domain = Bundle.main.bundleIdentifier else { return }
        defaults.removePersistentDomain(forName: domain)
    }
    #endif

    #if os(macOS)
    /// 1280 x 800, or what fits on a smaller or scaled display.
    private static var windowSize: CGSize {
        let area = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1280, height: 828)
        return CGSize(width: min(1280, area.width), height: min(800, area.height - 28))
    }
    #endif

    var body: some Scene {
        #if os(macOS)
        // A single window: every screen shares one save slot, so a second window would
        // overwrite the first one's game.
        Window("iVidiMahjong", id: "main") {
            RootView()
                .preferredColorScheme(.dark)
                .frame(minWidth: 900, minHeight: 640)
        }
        .defaultSize(Self.windowSize)
        #else
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
        #endif
    }
}

#if os(macOS)
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The window exists once SwiftUI has finished its first pass.
        DispatchQueue.main.async { NSApp.windows.forEach(Self.keepOnScreen) }
    }

    /// The default or remembered frame can be larger than a small or scaled display, which
    /// would leave the back button and the window controls out of reach.
    private static func keepOnScreen(_ window: NSWindow) {
        guard window.styleMask.contains(.titled), !window.styleMask.contains(.fullScreen),
              let area = (window.screen ?? NSScreen.main)?.visibleFrame, !area.contains(window.frame) else { return }
        var frame = window.frame
        frame.size.width = min(frame.width, area.width)
        frame.size.height = min(frame.height, area.height)
        frame.origin.x = min(max(frame.minX, area.minX), area.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, area.minY), area.maxY - frame.height)
        window.setFrame(frame, display: true)
    }
}
#endif
