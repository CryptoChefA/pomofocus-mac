import AVFoundation
import AVKit
import SwiftUI
import UniformTypeIdentifiers

/// A saved study timelapse in Movies/Pomofocus.
struct TimelapseMovie: Identifiable, Hashable, Sendable {
    let url: URL
    let date: Date
    var id: URL { url }
}

/// Progress → Timelapses: every saved session, newest first. Each tile shows the movie's
/// last frame, its end card; hovering plays it, clicking opens the player.
struct TimelapseGallery: View {
    @State private var confirming: Deletion?

    private enum Deletion: Identifiable {
        case older(days: Int), all
        var id: String { if case .older(let days) = self { "older\(days)" } else { "all" } }
    }

    var body: some View {
        @Bindable var timelapse = Timelapse.shared
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    SectionHeading(title: "Timelapses", subtitle: subtitle)
                    Spacer()
                    if !timelapse.movies.isEmpty {
                        Menu {
                            Button("Older than a month…") { confirming = .older(days: 30) }
                            Button("Older than a week…") { confirming = .older(days: 7) }
                            Divider()
                            Button("All videos…") { confirming = .all }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .menuStyle(.button)
                        .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                        .fixedSize()
                    }
                }
                if timelapse.movies.isEmpty {
                    empty
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 330), spacing: 18)],
                              alignment: .leading, spacing: 24) {
                        ForEach(timelapse.movies) { movie in
                            TimelapseTile(movie: movie) { timelapse.playing = movie }
                        }
                    }
                }
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 26)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .onAppear { timelapse.refreshMovies() }
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } })) {
            Button("Move to Trash", role: .destructive) {
                switch confirming {
                case .older(let days): timelapse.trash(olderThan: days)
                case .all: timelapse.trashAll()
                case nil: break
                }
                confirming = nil
            }
        } message: {
            Text("You can put them back from the Trash until it's emptied.")
        }
        .sheet(item: $timelapse.playing) { movie in
            TimelapsePlayerSheet(movie: movie) { timelapse.playing = nil }
                .closesOnClickOutside { timelapse.playing = nil }
        }
    }

    private var subtitle: String {
        let saved = "\(Timelapse.shared.storageText). Saved only on this Mac and never uploaded."
        return Timelapse.shared.enabled ? saved : "\(saved) Recording is off."
    }

    private var confirmTitle: String {
        let movies = Timelapse.shared.movies
        switch confirming {
        case .older(let days):
            let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
            let count = movies.filter { $0.date < cutoff }.count
            return count == 0 ? "No videos are that old." : "Move \(count) \(count == 1 ? "video" : "videos") to the Trash?"
        default:
            return "Move all \(movies.count) videos to the Trash?"
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Timelapse.shared.enabled
                 ? "Your first timelapse appears here when you end a session."
                 : "Turn on Study timelapse to film your focus blocks. Each session is saved as a short video on this Mac.")
                .font(.system(size: 13))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if !Timelapse.shared.enabled {
                Button("Open Settings") { Timelapse.shared.goTo = .settings }
                    .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
            }
        }
        .frame(maxWidth: 460, alignment: .leading)
    }
}

private struct TimelapseTile: View {
    let movie: TimelapseMovie
    let open: () -> Void
    @State private var poster: TimelapsePoster?
    @State private var hovering = false
    @State private var clock = VideoClock()

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(NonnaTheme.line)
                    if let image = poster?.image {
                        Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill)
                    }
                    // Only the tile under the pointer plays, and only while it's there.
                    if hovering { LoopingVideo(url: movie.url, clock: clock).transition(.opacity) }
                }
                .overlay(alignment: .bottom) {
                    if hovering { VideoProgressLine(clock: clock).transition(.opacity) }
                }
                .overlay(alignment: .topTrailing) {
                    if hovering {
                        Button { Timelapse.shared.trash(movie) } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(.black.opacity(0.55)))
                        }
                        .buttonStyle(.plain)
                        .padding(8)
                        .help("Move to Trash")
                        .transition(.opacity)
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(NonnaTheme.line, lineWidth: 0.8)
                }
                .scaleEffect(hovering ? 1.015 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(movie.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NonnaTheme.ink)
                    if let poster {
                        Group {
                            if hovering {
                                VideoTimeText(clock: clock, duration: poster.seconds)
                            } else {
                                Text("\(Int(poster.seconds.rounded())) s video")
                            }
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .monospacedDigit()
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(NonnaMotion.quick) { hovering = inside } }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([movie.url]) }
            Button("Move to Trash", role: .destructive) { Timelapse.shared.trash(movie) }
        }
        .task(id: movie.url) { poster = await TimelapsePoster.load(movie.url) }
        .accessibilityLabel("Timelapse from \(movie.date.formatted(date: .long, time: .shortened))")
    }
}

/// The player, with sharing, Finder and Trash.
private struct TimelapsePlayerSheet: View {
    let movie: TimelapseMovie
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(movie.date.formatted(.dateTime.weekday(.wide).month(.wide).day().hour().minute()))
                .font(.system(size: 17, weight: .semibold))
            LoopingVideo(url: movie.url, controls: true)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(width: 768)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack(spacing: 10) {
                ShareLink(item: movie.url) { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(NonnaButtonStyle(prominent: true, compact: true))
                Button("Save a Copy…") { saveCopy() }
                    .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([movie.url]) }
                    .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                Button("Move to Trash") {
                    Timelapse.shared.trash(movie)
                    close()
                }
                .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                Spacer()
                Button("Done", action: close)
                    .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
    }

    /// A copy wherever you choose, for editing or keeping somewhere else.
    private func saveCopy() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = movie.url.lastPathComponent
        panel.allowedContentTypes = [.quickTimeMovie]
        panel.directoryURL = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let target = panel.url else { return }
        try? FileManager.default.removeItem(at: target)
        try? FileManager.default.copyItem(at: movie.url, to: target)
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: target.path)
    }
}

/// After a session, once the celebration has gone: the session's timelapse, playing.
struct TimelapseReveal: View {
    let close: () -> Void
    @State private var poster: CGImage?
    @State private var clock = VideoClock()

    var body: some View {
        let movie = Timelapse.shared.sessionMovie
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your timelapse")
                    .font(.system(size: 22, weight: .semibold))
                Text("Saved to Timelapses in Progress, on this Mac only.")
                    .font(.system(size: 12))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.35))
                if case .saved(let url) = movie {
                    if let poster { Image(decorative: poster, scale: 1).resizable().aspectRatio(contentMode: .fill) }
                    LoopingVideo(url: url, clock: clock)
                        .task(id: url) { poster = await TimelapsePoster.load(url)?.image }
                } else {
                    Text("Saving your timelapse")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
            }
            .frame(width: 640, height: 360)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .animation(.easeOut(duration: 0.4), value: movie)
            VideoScrubber(clock: clock)
                .frame(width: 640)
            HStack(spacing: 10) {
                if case .saved(let url) = movie {
                    ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                        .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                }
                Button("Show All Timelapses") {
                    close()
                    Timelapse.shared.goTo = .gallery
                }
                .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                Spacer()
                Button("Done", action: close)
                    .buttonStyle(NonnaButtonStyle(prominent: true, compact: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
    }
}

/// The small line on the Dashboard: whether timelapse is on, and a way to it. Left out for
/// anyone who has never used it.
struct TimelapseStatusLink: View {
    var body: some View {
        let on = Timelapse.shared.enabled
        Button {
            Timelapse.shared.goTo = on ? .gallery : .settings
        } label: {
            Label(on ? "Timelapse on" : "Timelapse off", systemImage: on ? "video" : "video.slash")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(NonnaTheme.secondaryInk)
        }
        .buttonStyle(.plain)
        .help(on ? "Show your timelapses" : "Turn it on in Settings")
    }
}

/// On the Focus screen, beside the friends button, while timelapse is on: a green
/// camera. Click to turn it off; if this session has been filmed, a crossed-out camera
/// stays until it ends, to turn it back on.
struct TimelapseButton: View {
    @State private var hovering = false
    /// A plain green in every theme, so on reads as on.
    private static let green = Color(hex: "4FC86A")

    var body: some View {
        let timelapse = Timelapse.shared
        if timelapse.showsButton {
            let on = timelapse.enabled
            Button {
                Task { await timelapse.setEnabled(!on) }
            } label: {
                Image(systemName: on ? "video.fill" : "video.slash")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(on ? Self.green : NonnaTheme.secondaryInk.opacity(hovering ? 1 : 0.75))
                    .frame(width: 40, height: 40)
                    .background(NonnaTheme.pane(NonnaTheme.raisedPaper, hovering ? 1 : 0.7), in: Circle())
                    .overlay { Circle().stroke(on ? Self.green.opacity(0.6) : NonnaTheme.line, lineWidth: 0.8) }
                    .scaleEffect(hovering ? 1.05 : 1)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(NonnaMotion.quick, value: hovering)
            .animation(NonnaMotion.quick, value: on)
            .help(on ? "Timelapse on. Click to turn the camera off." : "Timelapse off. Click to turn the camera on.")
            .accessibilityLabel(on ? "Timelapse on" : "Timelapse off")
        }
    }
}

// MARK: - Poster frames

/// A movie's last frame and its length, read once and kept for the rest of the launch.
struct TimelapsePoster: @unchecked Sendable {
    let image: CGImage
    let seconds: Double

    @MainActor private static var cache: [URL: TimelapsePoster] = [:]

    @MainActor static func load(_ url: URL) async -> TimelapsePoster? {
        if let cached = cache[url] { return cached }
        guard let poster = await make(url) else { return nil }
        cache[url] = poster
        return poster
    }

    @MainActor static func forget(_ url: URL) { cache[url] = nil }

    private nonisolated static func make(_ url: URL) async -> TimelapsePoster? {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration), duration.seconds > 0 else { return nil }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 640, height: 360)
        generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 10)
        generator.requestedTimeToleranceAfter = .zero
        let last = CMTimeSubtract(duration, CMTime(value: 1, timescale: 60))
        guard let (image, _) = try? await generator.image(at: last) else { return nil }
        return TimelapsePoster(image: image, seconds: duration.seconds)
    }
}

// MARK: - Playing a movie

/// A muted movie on a loop. With `controls`, the system player with its scrubber.
struct LoopingVideo: NSViewRepresentable {
    let url: URL
    var controls = false
    /// Follows the movie's position, for a progress bar.
    var clock: VideoClock?

    func makeNSView(context: Context) -> LoopingVideoView { LoopingVideoView(url: url, controls: controls, clock: clock) }
    func updateNSView(_ view: LoopingVideoView, context: Context) {}
    static func dismantleNSView(_ view: LoopingVideoView, coordinator: ()) { view.stop() }
}

final class LoopingVideoView: NSView {
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var playerView: AVPlayerView?
    private var clock: VideoClock?
    private var observer: Any?

    init(url: URL, controls: Bool, clock: VideoClock? = nil) {
        super.init(frame: .zero)
        player.isMuted = true
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        if controls {
            let view = AVPlayerView()
            view.controlsStyle = .floating
            view.showsFullScreenToggleButton = true
            view.player = player
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
            playerView = view
        } else {
            wantsLayer = true
            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspectFill
            self.layer = layer
        }
        if let clock { follow(clock) }
        player.play()
    }

    /// Only ticks while the movie plays, so a paused or closed one costs nothing.
    private func follow(_ clock: VideoClock) {
        self.clock = clock
        clock.time = 0
        clock.player = player
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, let clock = self.clock, !clock.isScrubbing else { return }
                if let length = self.player.currentItem?.duration.seconds, length.isFinite, length > 0, clock.duration != length { clock.duration = length }
                clock.time = max(0, time.seconds)
            }
        }
    }

    required init?(coder: NSCoder) { nil }

    func stop() {
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
        if clock?.player === player { clock?.player = nil }
        player.pause()
        looper?.disableLooping()
        looper = nil
        playerView?.player = nil
        player.removeAllItems()
    }
}
