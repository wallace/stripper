import AppKit
import SwiftUI

/// Live settings shown in the welcome window. The app delegate keeps it in step
/// with the real state (login item, notification permission, clipboard access).
@MainActor @Observable
final class WelcomeModel {
    var launchAtLogin = false
    var notifications = false
    var clipboardNeedsAttention = false
}

/// Shown once on first launch so a menu-bar-only app doesn't appear to do
/// nothing: says where the app lives and offers the settings people want first.
struct WelcomeView: View {
    let model: WelcomeModel
    let menuBarIcon: NSImage?
    let setLaunchAtLogin: @MainActor @Sendable (Bool) -> Void
    let setNotifications: @MainActor @Sendable (Bool) -> Void
    let openClipboardSettings: @MainActor @Sendable () -> Void
    let done: @MainActor @Sendable () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Link Stripper is running")
                        .font(.title2.bold())
                    Text("Copy a link, paste a clean one.")
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                lookForIcon
                Text("""
                    When you copy a web link, Link Stripper removes tracking parameters such as \
                    utm_source and fbclid and leaves the clean link on your clipboard. Nothing \
                    you copy leaves your Mac.
                    """)
            }
            .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Launch at login", isOn: Binding(
                    get: { model.launchAtLogin }, set: setLaunchAtLogin))
                Toggle("Show a notification when a link is cleaned", isOn: Binding(
                    get: { model.notifications }, set: setNotifications))
            }

            if model.clipboardNeedsAttention {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("""
                            macOS asks before an app reads what you copy in other apps. To clean \
                            links without being asked each time, set Link Stripper to Allow in \
                            Privacy & Security › Paste from Other Apps.
                            """)
                        .fixedSize(horizontal: false, vertical: true)
                        Button("Open System Settings", action: openClipboardSettings)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                }
            }

            HStack {
                Spacer()
                Button("Done", action: done)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private var lookForIcon: Text {
        guard let menuBarIcon else {
            return Text("Look for the banana in your menu bar. Link Stripper has no Dock icon or window.")
        }
        return Text("Look for \(Image(nsImage: menuBarIcon)) in your menu bar. Link Stripper has no Dock icon or window.")
    }
}
