// Generates the Mac App Store screenshots (2880×1800) into docs/screenshots.
// Run with Tools/Screenshots/make-screenshots.sh. Everything is rendered
// off-screen from the real views, so it works with the display asleep.

import AppKit
import SwiftUI

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let outDir = root.appending(path: "docs/screenshots")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let canvas = CGSize(width: 2880, height: 1800)
let ink = Color(red: 0.11, green: 0.11, blue: 0.12)
let accent = Color(red: 0.84, green: 0.19, blue: 0.16)

// MARK: - Image helpers

/// Loads an image so that its size is its pixel size, so layouts can work in pixels.
func pixelImage(_ url: URL) -> NSImage {
    guard let rep = NSImageRep(contentsOf: url) else { fatalError("missing \(url.path)") }
    let image = NSImage(size: NSSize(width: rep.pixelsWide, height: rep.pixelsHigh))
    rep.size = image.size
    image.addRepresentation(rep)
    return image
}

let assets = root.appending(path: "Resources/Assets.xcassets")
let appIcon = pixelImage(assets.appending(path: "AppIcon.appiconset/icon_512x512@2x.png"))
let menuBarIcon = NSImage(contentsOf: assets.appending(path: "MenuBarIcon.imageset/MenuBarIcon@2x.png"))!
menuBarIcon.size = NSSize(width: 17, height: 18)
menuBarIcon.isTemplate = true
let menuBarIconColor = pixelImage(assets.appending(path: "MenuBarIconColor.imageset/MenuBarIconColor@2x.png"))

@MainActor
func save<V: View>(_ view: V, as name: String) {
    let renderer = ImageRenderer(content: view.frame(width: canvas.width, height: canvas.height))
    renderer.scale = 1
    guard let image = renderer.nsImage,
          let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:])
    else { fatalError("render failed for \(name)") }
    try! png.write(to: outDir.appending(path: "\(name).png"))
    print("wrote docs/screenshots/\(name).png (\(rep.pixelsWide)×\(rep.pixelsHigh))")
}

// MARK: - Layout

struct Background: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 1.0, green: 0.95, blue: 0.62), Color(red: 1.0, green: 0.80, blue: 0.33)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Headline and subtitle on top, artwork below.
struct Slide<Art: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let art: Art

    var body: some View {
        ZStack {
            Background()
            VStack(spacing: 0) {
                Text(title)
                    .font(.system(size: 132, weight: .bold))
                    .foregroundStyle(ink)
                    .padding(.top, 170)
                Text(subtitle)
                    .font(.system(size: 60, weight: .regular))
                    .foregroundStyle(ink.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .frame(width: 2200)
                    .padding(.top, 36)
                Spacer(minLength: 0)
                art
                Spacer(minLength: 0)
            }
        }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(56)
            .frame(width: 2200, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 44))
            .shadow(color: .black.opacity(0.12), radius: 40, y: 16)
    }
}

// MARK: - 1. Before and after

/// Characters of 52 pt monospaced text that fit on one line of a card.
let maxLineLength = 64

/// The original link with each removed parameter struck through in red,
/// wrapped only between parameters.
func markedOriginal(_ result: CleanResult) -> Text {
    let url = result.original
    guard let q = url.firstIndex(of: "?") else { return Text(url) }
    var text = Text(url[...q])
    let pairs = url[url.index(after: q)...].split(separator: "&", omittingEmptySubsequences: false)
    var lineLength = url.distance(from: url.startIndex, to: q) + 1
    for (i, pair) in pairs.enumerated() {
        if i > 0 {
            if lineLength + pair.count + 1 > maxLineLength {
                text = text + Text("\n")
                lineLength = 0
            }
            text = text + Text("&").foregroundColor(.secondary)
            lineLength += 1
        }
        lineLength += pair.count
        let name = String(pair.split(separator: "=", maxSplits: 1).first ?? "")
        if result.removedParameters.contains(name) {
            text = text + Text(pair).foregroundColor(accent).strikethrough(true, color: accent)
        } else {
            text = text + Text(pair)
        }
    }
    return text
}

@MainActor
func beforeAfter() -> some View {
    let original = "https://news.example.com/2026/climate-report?id=4821&utm_source=newsletter&utm_medium=email&utm_campaign=weekly&fbclid=IwAR2xK9pQ"
    let result = URLCleaner().clean(original)!
    let mono = Font.system(size: 52, weight: .medium, design: .monospaced)
    return Slide(title: "Copy a link. Paste a clean one.",
                 subtitle: "Link Stripper removes utm_, fbclid, gclid and other trackers from the links you copy.") {
        VStack(spacing: 40) {
            Card {
                VStack(alignment: .leading, spacing: 24) {
                    Label("You copy", systemImage: "doc.on.doc")
                        .font(.system(size: 44, weight: .semibold)).foregroundStyle(.secondary)
                    markedOriginal(result).font(mono).foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Image(nsImage: menuBarIconColor)
                .resizable().interpolation(.high).frame(width: 136, height: 144)
            Card {
                VStack(alignment: .leading, spacing: 24) {
                    Label("You paste", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 44, weight: .semibold)).foregroundStyle(.green)
                    Text(result.cleaned).font(mono).foregroundStyle(ink)
                }
            }
        }
        .padding(.bottom, 60)
    }
}

// MARK: - 2. The menu

/// The status menu as AppDelegate.buildMenu builds it, in a typical state.
/// Drawn rather than captured: a captured menu window loses the blurred
/// backdrop macOS composites behind it and comes out flat grey.
enum MenuRow: Hashable {
    case item(String, checked: Bool = false, disabled: Bool = false, shortcut: String? = nil)
    case separator
}

let menuRows: [MenuRow] = [
    .item("Links cleaned this session: 12", disabled: true),
    .item("Copy Last Original Link"),
    .separator,
    .item("Clean Copied Links", checked: true),
    .item("Show Notifications", checked: true),
    .item("Launch at Login", checked: true),
    .separator,
    .item("About Link Stripper"),
    .item("Privacy Policy"),
    .item("Get Support…"),
    .item("Report a Missed Tracker…"),
    .separator,
    .item("Quit Link Stripper", shortcut: "⌘Q"),
]

struct MenuDrawing: View {
    let scale: CGFloat = 2.8
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(menuRows.enumerated()), id: \.offset) { _, row in
                switch row {
                case .separator:
                    Rectangle().fill(Color.black.opacity(0.1)).frame(height: 1 * scale)
                        .padding(.horizontal, 10 * scale).padding(.vertical, 5 * scale)
                case let .item(title, checked, disabled, shortcut):
                    HStack(spacing: 0) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11 * scale, weight: .semibold))
                            .opacity(checked ? 1 : 0)
                            .frame(width: 20 * scale)
                        Text(title)
                        Spacer(minLength: 30 * scale)
                        if let shortcut { Text(shortcut).foregroundStyle(.secondary) }
                    }
                    .font(.system(size: 13 * scale))
                    .foregroundStyle(disabled ? Color.secondary : ink)
                    .padding(.leading, 4 * scale).padding(.trailing, 12 * scale)
                    .frame(height: 22 * scale)
                }
            }
        }
        .padding(.vertical, 5 * scale)
        .frame(width: 250 * scale)
        .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 10 * scale))
        .overlay(RoundedRectangle(cornerRadius: 10 * scale).stroke(Color.black.opacity(0.12), lineWidth: 2))
        .shadow(color: .black.opacity(0.2), radius: 30, y: 14)
    }
}

@MainActor
func menuSlide() -> some View {
    Slide(title: "Lives quietly in your menu bar.",
          subtitle: "The banana flashes when a link is cleaned. Need the original back? It's one click away.") {
        VStack(alignment: .leading, spacing: 14) {
            // A slice of menu bar with the banana highlighted, and its menu below.
            HStack(spacing: 56) {
                Image(nsImage: menuBarIcon).resizable().frame(width: 51, height: 54)
                    .padding(.horizontal, 22).padding(.vertical, 10)
                    .background(ink.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                Image(systemName: "wifi").font(.system(size: 40, weight: .medium))
                Image(systemName: "magnifyingglass").font(.system(size: 40, weight: .medium))
                Text("Sun 10:09 AM").font(.system(size: 40, weight: .medium))
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 26).frame(height: 88)
            .background(.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 22))
            MenuDrawing()
        }
        .padding(.leading, 400)
        .padding(.bottom, 60)
    }
}

// MARK: - 3. The welcome window

/// Renders the real welcome view off-screen (no Screen Recording needed and
/// nothing flashes on screen), at the main screen's backing scale.
@MainActor
func renderWelcome() -> NSImage {
    let model = WelcomeModel()
    model.launchAtLogin = true
    model.notifications = true
    model.clipboardNeedsAttention = true
    let view = WelcomeView(model: model, menuBarIcon: menuBarIcon,
                           setLaunchAtLogin: { _ in }, setNotifications: { _ in },
                           openClipboardSettings: {}, done: {})
    let hosting = NSHostingView(rootView: view)
    hosting.frame.size = hosting.fittingSize
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = hosting
    window.appearance = NSAppearance(named: .aqua)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { fatalError("welcome render") }
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    let image = NSImage(size: NSSize(width: rep.pixelsWide, height: rep.pixelsHigh))
    rep.size = image.size
    image.addRepresentation(rep)
    return image
}

/// A light macOS window frame (active traffic lights and title) around content.
struct WindowFrame: View {
    let title: String
    let content: NSImage
    /// Enlarges the window a little so its text reads well in the store.
    let zoom: CGFloat = 1.2
    var body: some View {
        let width = content.size.width * zoom
        let s = width / 460  // points-to-pixels for the 460 pt wide welcome view
        VStack(spacing: 0) {
            ZStack {
                Text(title).font(.system(size: 13 * s, weight: .semibold)).foregroundStyle(ink.opacity(0.85))
                HStack(spacing: 8 * s) {
                    Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34))
                    Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18))
                    Circle().fill(Color(red: 0.16, green: 0.78, blue: 0.25))
                }
                .frame(height: 12 * s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 13 * s)
            }
            .frame(height: 28 * s)
            Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1 * s)
            Image(nsImage: content).resizable().interpolation(.high)
                .frame(width: width, height: content.size.height * zoom)
        }
        .frame(width: width)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 10 * s))
        .overlay(RoundedRectangle(cornerRadius: 10 * s).stroke(Color.black.opacity(0.15), lineWidth: 2))
        .shadow(color: .black.opacity(0.22), radius: 40, y: 18)
    }
}

@MainActor
func welcomeSlide(_ welcome: NSImage) -> some View {
    Slide(title: "Set up in seconds.",
          subtitle: "Turn on Launch at Login and notifications, and Link Stripper takes care of the rest.") {
        WindowFrame(title: "Welcome to Link Stripper", content: welcome).padding(.bottom, 40)
    }
}

// MARK: - 4. Privacy

@MainActor
func privacySlide() -> some View {
    let points: [(String, String, String)] = [
        ("wifi.slash", "Works entirely on your Mac", "It makes no network connections, so nothing you copy leaves your Mac."),
        ("link", "Only touches web links", "It checks whether the clipboard holds a link before reading anything you copy."),
        ("key.slash", "Leaves passwords alone", "Content that password managers mark as private is never read."),
        ("hand.raised", "No accounts, analytics or ads", "No sign-up, no tracking, no third-party code."),
    ]
    return Slide(title: "Private by design.",
                 subtitle: "A privacy tool that respects your privacy.") {
        HStack(spacing: 72) {
            Image(nsImage: appIcon).resizable().frame(width: 560, height: 560)
                .shadow(color: .black.opacity(0.18), radius: 40, y: 20)
            VStack(alignment: .leading, spacing: 56) {
                ForEach(points, id: \.1) { symbol, title, detail in
                    HStack(alignment: .top, spacing: 40) {
                        Image(systemName: symbol)
                            .font(.system(size: 64, weight: .semibold))
                            .foregroundStyle(ink).frame(width: 100)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(title).font(.system(size: 58, weight: .semibold)).foregroundStyle(ink)
                            Text(detail).font(.system(size: 44)).foregroundStyle(ink.opacity(0.7))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .frame(width: 1400, alignment: .leading)
        }
        .padding(.bottom, 40)
    }
}

// MARK: - Run

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    app.applicationIconImage = appIcon  // shown in the welcome window

    save(beforeAfter(), as: "1-before-after")
    save(menuSlide(), as: "2-menu")
    save(welcomeSlide(renderWelcome()), as: "3-welcome")
    save(privacySlide(), as: "4-privacy")
}
