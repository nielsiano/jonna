import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The few things that differ between macOS and iOS/iPadOS, so views stay platform-neutral.
enum Platform {
    static var isMac: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    static var willTerminate: Notification.Name {
        #if os(macOS)
        NSApplication.willTerminateNotification
        #else
        UIApplication.willTerminateNotification
        #endif
    }

    /// Keeps the display awake during a ride. Pass the token to `allowSleep` afterwards.
    static func preventSleep() -> Any? {
        #if os(macOS)
        ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated],
                                              reason: "Ride in progress")
        #else
        UIApplication.shared.isIdleTimerDisabled = true
        return nil
        #endif
    }

    static func allowSleep(_ token: Any?) {
        #if os(macOS)
        if let token = token as? NSObjectProtocol { ProcessInfo.processInfo.endActivity(token) }
        #else
        UIApplication.shared.isIdleTimerDisabled = false
        #endif
    }

    static var isFullScreen: Bool {
        #if os(macOS)
        NSApplication.shared.keyWindow?.styleMask.contains(.fullScreen) ?? false
        #else
        false
        #endif
    }

    static func toggleFullScreen() {
        #if os(macOS)
        NSApplication.shared.keyWindow?.toggleFullScreen(nil)
        #endif
    }

    static func hideCursorUntilMouseMoves() {
        #if os(macOS)
        NSCursor.setHiddenUntilMouseMoves(true)
        #endif
    }
}

extension View {
    /// Sheets: fixed width and natural height on the Mac; full screen and scrollable on iOS.
    @ViewBuilder
    func sheetContainer(width: CGFloat) -> some View {
        #if os(macOS)
        self.frame(width: width).fixedSize(horizontal: false, vertical: true)
        #else
        ScrollView { self }.frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }

    /// Fixed-size sheets on the Mac; fill the screen on iOS.
    @ViewBuilder
    func sheetFrame(width: CGFloat, height: CGFloat) -> some View {
        #if os(macOS)
        self.frame(width: width, height: height)
        #else
        self.frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }
}
