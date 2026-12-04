#if DEBUG
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// A made-up desktop for the README screenshot, selected with `-PeekShowcase YES` (together with
/// `-PeekFakeWindowList YES`). The switcher is the real one; only the windows, their pictures and the
/// wallpaper behind it are invented. `ShowcaseScreenshot` in PeekUITests takes the picture.
enum Showcase {
    static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: "PeekShowcase")
    }

    struct Entry {
        let id: CGWindowID
        let pid: pid_t
        let app: String
        let bundleID: String
        let title: String
        let content: AnyView
    }

    static let entries: [Entry] = [
        Entry(id: 1, pid: 9001, app: "Safari", bundleID: "com.apple.Safari", title: "peek on GitHub",
              content: AnyView(SafariPage(dark: false))),
        Entry(id: 2, pid: 9002, app: "Xcode", bundleID: "com.apple.dt.Xcode", title: "SwitcherView.swift",
              content: AnyView(XcodeWindow())),
        Entry(id: 3, pid: 9003, app: "Notes", bundleID: "com.apple.Notes", title: "Weekend trip",
              content: AnyView(NotesWindow())),
        Entry(id: 4, pid: 9004, app: "Finder", bundleID: "com.apple.finder", title: "Downloads",
              content: AnyView(FinderWindow())),
        Entry(id: 5, pid: 9001, app: "Safari", bundleID: "com.apple.Safari", title: "Swift Documentation",
              content: AnyView(SafariPage(dark: true))),
        Entry(id: 6, pid: 9006, app: "Music", bundleID: "com.apple.Music", title: "Music",
              content: AnyView(MusicWindow())),
    ]

    /// Real app icons for the made-up processes.
    static func registerIcons() {
        for entry in entries {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleID) else { continue }
            AppIcons.use(NSWorkspace.shared.icon(forFile: url.path), for: entry.pid)
        }
    }

    /// Draws each window's content the way a window picture would look.
    static func pictures() -> [CGWindowID: CGImage] {
        var images: [CGWindowID: CGImage] = [:]
        for entry in entries {
            let renderer = ImageRenderer(content: entry.content.frame(width: 960, height: 600))
            renderer.scale = 0.5
            images[entry.id] = renderer.cgImage
        }
        return images
    }

    /// A wallpaper window under the switcher, so its glass has something nice to show through.
    static func showWallpaper() {
        guard let screen = NSScreen.main else { return }
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = .floating
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.contentView = NSHostingView(rootView: Wallpaper())
        window.orderFrontRegardless()
        wallpaper = window
    }

    private static var wallpaper: NSWindow?
}

struct ShowcaseWindowSource: WindowSource {
    func snapshot() -> WindowListSnapshot {
        let raw = Showcase.entries.map { entry in
            RawWindow(
                id: entry.id, pid: entry.pid, appName: entry.app, windowServerTitle: entry.title, layer: 0,
                alpha: 1, size: CGSize(width: 960, height: 600), spaceIDs: [1], isRegularApp: true,
                isOwnApp: false, isAccessibilityAvailable: true,
                accessibility: AccessibilityFacts(title: entry.title, subrole: "AXStandardWindow", isMinimized: false)
            )
        }
        return WindowListBuilder.build(raw: raw, desktops: [Desktop(id: 1, label: "Desktop 1", isCurrent: true)])
    }

    func existingWindowIDs() -> Set<CGWindowID> {
        Set(Showcase.entries.map(\.id))
    }
}

nonisolated struct ShowcaseThumbnailCapturer: ThumbnailCapturer {
    nonisolated(unsafe) let images: [CGWindowID: CGImage]

    func capture(_ windowIDs: [CGWindowID]) -> AsyncStream<ThumbnailResult> {
        AsyncStream { continuation in
            for id in windowIDs {
                if let image = images[id] { continuation.yield(ThumbnailResult(windowID: id, image: image)) }
            }
            continuation.finish()
        }
    }
}

// MARK: Wallpaper

private struct Wallpaper: View {
    var body: some View {
        MeshGradient(
            width: 3, height: 3,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.6, 0.45], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1],
            ],
            colors: [
                Color(hex: 0x1B1036), Color(hex: 0x3A1D5C), Color(hex: 0x6B2B5E),
                Color(hex: 0x2C1A4F), Color(hex: 0xC2456A), Color(hex: 0xFF7A45),
                Color(hex: 0x3D1F55), Color(hex: 0xE2603F), Color(hex: 0xFFB36B),
            ]
        )
        .ignoresSafeArea()
    }
}

// MARK: Made-up window contents

private struct TitleBar: View {
    let title: String
    var dark = false
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 9) {
                Circle().fill(Color(hex: 0xFF5F57))
                Circle().fill(Color(hex: 0xFEBC2E))
                Circle().fill(Color(hex: 0x28C840))
            }
            .frame(width: 70, height: 16)
            Spacer()
            Text(title).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(dark ? .white.opacity(0.85) : .black.opacity(0.75))
            Spacer()
            Color.clear.frame(width: 70, height: 16)
        }
        .padding(.horizontal, 18)
        .frame(height: 52)
    }
}

private struct Bar: View {
    let width: CGFloat
    var height: CGFloat = 12
    var color: Color = .black.opacity(0.12)
    var body: some View {
        RoundedRectangle(cornerRadius: height / 2).fill(color).frame(width: width, height: height)
    }
}

private struct SafariPage: View {
    let dark: Bool
    var body: some View {
        let fg: Color = dark ? .white : .black
        VStack(spacing: 0) {
            HStack {
                TitleBar(title: "", dark: dark).frame(width: 140)
                Spacer()
                Capsule().fill(fg.opacity(0.08)).frame(width: 420, height: 34)
                    .overlay(Text(dark ? "swift.org" : "github.com/farukkandemir/peek")
                        .font(.system(size: 15)).foregroundStyle(fg.opacity(0.6)))
                Spacer()
                Color.clear.frame(width: 140)
            }
            .frame(height: 60)
            .background(dark ? Color(hex: 0x2A2A2E) : Color(hex: 0xF2F2F4))
            if dark {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Swift").font(.system(size: 88, weight: .bold)).foregroundStyle(Color(hex: 0xF05138))
                    Text("A powerful, approachable language.").font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.white)
                    ForEach([620, 560, 600, 420], id: \.self) { Bar(width: CGFloat($0), height: 14, color: .white.opacity(0.18)) }
                    HStack(spacing: 16) {
                        Capsule().fill(Color(hex: 0xF05138)).frame(width: 170, height: 48)
                        Capsule().stroke(.white.opacity(0.4), lineWidth: 2).frame(width: 170, height: 48)
                    }
                }
                .padding(60)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color(hex: 0x151517))
            } else {
                HStack(alignment: .top, spacing: 40) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 16) {
                            RoundedRectangle(cornerRadius: 18).fill(Color(hex: 0xFF7A45)).frame(width: 72, height: 72)
                            Text("peek").font(.system(size: 52, weight: .bold))
                        }
                        Text("A window switcher for macOS.").font(.system(size: 24)).foregroundStyle(.black.opacity(0.6))
                        ForEach([520, 480, 500, 300, 460, 380], id: \.self) { Bar(width: CGFloat($0), height: 13) }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach([200, 160, 180, 120, 170], id: \.self) { Bar(width: CGFloat($0), height: 13, color: Color(hex: 0x0969DA).opacity(0.35)) }
                    }
                    .padding(.top, 20)
                }
                .padding(50)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(.white)
            }
        }
    }
}

private struct XcodeWindow: View {
    private let lines: [[(Int, UInt32)]] = [
        [(70, 0xFC5FA3), (150, 0x5DD8FF)],
        [(70, 0xFC5FA3), (110, 0x5DD8FF), (40, 0xFFFFFF)],
        [],
        [(90, 0xFC5FA3), (180, 0x5DD8FF), (30, 0xFFFFFF)],
        [(40, 0x000000), (60, 0xFC5FA3), (140, 0x9EF1DD), (100, 0xD0BF69)],
        [(40, 0x000000), (60, 0xFC5FA3), (120, 0x9EF1DD), (160, 0xFFFFFF)],
        [(40, 0x000000), (60, 0xFC5FA3), (100, 0x9EF1DD), (200, 0xFC6A5D)],
        [],
        [(40, 0x000000), (60, 0xFC5FA3), (90, 0x9EF1DD), (110, 0xFFFFFF)],
        [(80, 0x000000), (130, 0x67B7A4), (90, 0xFFFFFF), (150, 0xFC6A5D)],
        [(80, 0x000000), (110, 0x67B7A4), (220, 0xFFFFFF)],
        [(120, 0x000000), (160, 0xA167E6), (90, 0xFFFFFF)],
        [(120, 0x000000), (90, 0x67B7A4), (140, 0xD0BF69)],
        [(80, 0x000000), (30, 0xFFFFFF)],
        [(40, 0x000000), (30, 0xFFFFFF)],
        [(30, 0xFFFFFF)],
    ]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                TitleBar(title: "", dark: true).frame(width: 140, alignment: .leading)
                ForEach(Array([150, 120, 170, 130, 110, 160, 140, 100].enumerated()), id: \.offset) { i, width in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 3).fill(i == 2 ? Color(hex: 0xF05138) : .white.opacity(0.25))
                            .frame(width: 16, height: 16)
                        Bar(width: CGFloat(width), height: 11, color: .white.opacity(i == 2 ? 0.7 : 0.25))
                    }
                    .padding(.leading, 22)
                }
                Spacer()
            }
            .frame(width: 250)
            .background(Color(hex: 0x252528))
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("SwitcherView.swift").font(.system(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                    Spacer()
                }
                .padding(.horizontal, 24)
                .frame(height: 52)
                .background(Color(hex: 0x2B2B2E))
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        HStack(spacing: 10) {
                            ForEach(Array(line.enumerated()), id: \.offset) { _, part in
                                Bar(width: CGFloat(part.0), height: 13,
                                    color: part.1 == 0 ? .clear : Color(hex: part.1).opacity(part.1 == 0xFFFFFF ? 0.55 : 0.9))
                            }
                        }
                        .frame(height: 13)
                    }
                }
                .padding(28)
                Spacer()
            }
            .background(Color(hex: 0x1F1F24))
        }
    }
}

private struct NotesWindow: View {
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                TitleBar(title: "").frame(width: 140, alignment: .leading)
                ForEach(Array(["Weekend trip", "Groceries", "Book list", "Ideas", "Recipes"].enumerated()), id: \.offset) { i, name in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(name).font(.system(size: 17, weight: .semibold))
                        Bar(width: 160, height: 10)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(i == 0 ? Color(hex: 0xFFD52E).opacity(0.55) : .clear))
                    .padding(.horizontal, 10)
                }
                Spacer()
            }
            .frame(width: 280)
            .background(Color(hex: 0xF4F1EA))
            VStack(alignment: .leading, spacing: 16) {
                Text("Weekend trip").font(.system(size: 40, weight: .bold))
                ForEach(["Train tickets", "Pack the camera", "Book the cabin", "Check the weather"], id: \.self) { item in
                    HStack(spacing: 12) {
                        Circle().stroke(Color(hex: 0xE0A800), lineWidth: 2.5).frame(width: 22, height: 22)
                        Text(item).font(.system(size: 22))
                    }
                }
                Bar(width: 460, height: 12).padding(.top, 10)
                Bar(width: 380, height: 12)
                Spacer()
            }
            .padding(.horizontal, 48).padding(.top, 64)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white)
        }
        .foregroundStyle(.black.opacity(0.85))
    }
}

private struct FinderWindow: View {
    private let files: [(String, NSImage)] = [
        ("Photos", NSWorkspace.shared.icon(for: .folder)),
        ("Invoice.pdf", NSWorkspace.shared.icon(for: .pdf)),
        ("Design.png", NSWorkspace.shared.icon(for: .png)),
        ("Notes.txt", NSWorkspace.shared.icon(for: .plainText)),
        ("Archive.zip", NSWorkspace.shared.icon(for: .zip)),
        ("Music", NSWorkspace.shared.icon(for: .folder)),
        ("Slides.pdf", NSWorkspace.shared.icon(for: .pdf)),
        ("Clip.mov", NSWorkspace.shared.icon(for: .quickTimeMovie)),
    ]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                TitleBar(title: "").frame(width: 140, alignment: .leading)
                ForEach(Array([110, 90, 130, 100, 80].enumerated()), id: \.offset) { i, width in
                    HStack(spacing: 10) {
                        Circle().fill(Color(hex: 0x0A84FF).opacity(0.7)).frame(width: 16, height: 16)
                        Bar(width: CGFloat(width), height: 11, color: .black.opacity(i == 1 ? 0.45 : 0.2))
                    }
                    .padding(.leading, 24)
                }
                Spacer()
            }
            .frame(width: 230)
            .background(Color(hex: 0xEDEDF0))
            VStack(alignment: .leading, spacing: 0) {
                Text("Downloads").font(.system(size: 20, weight: .bold)).padding(.horizontal, 30).frame(height: 52)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(150), spacing: 16), count: 4), spacing: 26) {
                    ForEach(Array(files.enumerated()), id: \.offset) { _, file in
                        VStack(spacing: 8) {
                            Image(nsImage: file.1).resizable().frame(width: 96, height: 96)
                            Text(file.0).font(.system(size: 15))
                        }
                    }
                }
                .padding(.top, 30)
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .background(.white)
        }
        .foregroundStyle(.black.opacity(0.85))
    }
}

private struct MusicWindow: View {
    private let covers: [(UInt32, UInt32)] = [
        (0xFF5E62, 0xFF9966), (0x7F7FD5, 0x91EAE4), (0x11998E, 0x38EF7D), (0xFC466B, 0x3F5EFB),
        (0xF7971E, 0xFFD200), (0x8E2DE2, 0x4A00E0), (0x00C6FF, 0x0072FF), (0xEE0979, 0xFF6A00),
    ]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                TitleBar(title: "", dark: true).frame(width: 140, alignment: .leading)
                ForEach(Array([100, 120, 90, 110, 130].enumerated()), id: \.offset) { i, width in
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0xFA2D48).opacity(i == 0 ? 1 : 0.6))
                            .frame(width: 16, height: 16)
                        Bar(width: CGFloat(width), height: 11, color: .white.opacity(i == 0 ? 0.7 : 0.25))
                    }
                    .padding(.leading, 24)
                }
                Spacer()
            }
            .frame(width: 230)
            .background(Color(hex: 0x232326))
            VStack(alignment: .leading, spacing: 18) {
                Text("Listen Now").font(.system(size: 40, weight: .bold)).foregroundStyle(.white)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(150), spacing: 20), count: 4), spacing: 20) {
                    ForEach(Array(covers.enumerated()), id: \.offset) { _, cover in
                        RoundedRectangle(cornerRadius: 12)
                            .fill(LinearGradient(colors: [Color(hex: cover.0), Color(hex: cover.1)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 150, height: 150)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 36).padding(.top, 52)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: 0x1C1C1E))
        }
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
#endif
