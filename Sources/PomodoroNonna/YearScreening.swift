import AppKit
import AVFoundation
import CoreText
import SwiftUI

// "Your year in focus", laid out like a streaming service: pick a profile (each one is a
// different soundtrack and colour), a short intro, then a title page with key art drawn
// from your year and the year as a row of episodes. Episodes play back to back with a
// scrubber and a Next Episode button. Type is Big Shoulders and Instrument Sans (both SIL
// Open Font License, in Resources/Fonts). Music from Pixabay: AtlasAudio and Monume.

// MARK: - Look

enum YearLook {
    static let black = Color(hex: "0B0B0B")
    static let panel = Color(hex: "181818")
    static let card = Color(hex: "262626")
    static let white = Color(hex: "F4F2EE")
    static let grey = Color(hex: "A8A8A8")
    static let dim = Color(hex: "6E6E6E")
    static let red = Color(hex: "E3342B")
    /// The chosen profile's colour. Set before anything past the profile picker draws.
    nonisolated(unsafe) static var accent = Color(hex: "E3342B")
    static let green = Color(hex: "4BC46E")

    @MainActor private static var registered = false

    /// Registers the bundled fonts for this process. Without them the system font is used.
    @MainActor static func registerFonts() {
        guard !registered else { return }
        registered = true
        guard let folder = Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for url in files where url.pathExtension == "ttf" {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static func display(_ size: CGFloat) -> Font { .custom("BigShoulders-Bold", size: size) }
    static func displayLight(_ size: CGFloat) -> Font { .custom("BigShoulders-Regular", size: size) }
    static func text(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "InstrumentSans-Bold" : "InstrumentSans-Regular", size: size)
    }
}

private extension View {
    func eyebrow(_ color: Color = YearLook.grey) -> some View {
        font(YearLook.text(11, bold: true)).tracking(1.8).foregroundStyle(color)
    }
}

extension Int {
    var hourString12: String {
        let h = self % 12 == 0 ? 12 : self % 12
        return "\(h) \(self < 12 ? "AM" : "PM")"
    }
}

// MARK: - Profiles

/// Who's watching decides the soundtrack and the colour. Named for the mood, not the genre.
enum YearProfile: String, CaseIterable, Identifiable {
    case lateSet, afterDark, quiet

    var id: String { rawValue }

    var name: String {
        switch self {
        case .lateSet: "Late Set"
        case .afterDark: "Night Shift"
        case .quiet: "Quiet"
        }
    }

    var music: String? {
        switch self {
        case .lateSet: "year-music-jazz"
        case .afterDark: "year-music-house"
        case .quiet: nil
        }
    }

    var accent: Color {
        switch self {
        case .lateSet: Color(hex: "E3342B")
        case .afterDark: Color(hex: "7C5CFF")
        case .quiet: Color(hex: "D9D4C7")
        }
    }

    var tile: [Color] {
        switch self {
        case .lateSet: [Color(hex: "8E1C17"), Color(hex: "E3342B")]
        case .afterDark: [Color(hex: "2B1A73"), Color(hex: "7C5CFF")]
        case .quiet: [Color(hex: "3A3833"), Color(hex: "8C877B")]
        }
    }

    /// Measured from each track; Quiet keeps time on a steady 100 BPM grid of its own.
    var tempo: YearTempo {
        switch self {
        case .lateSet: YearTempo(bpm: 84, downbeat: 2.5)
        case .afterDark: YearTempo(bpm: 125, downbeat: 1.656)
        case .quiet: YearTempo(bpm: 100, downbeat: 0)
        }
    }

    /// Firework colours: the profile's own, white, and a warm gold.
    var sparks: [NSColor] {
        [NSColor(accent), NSColor(white: 1, alpha: 1), NSColor(red: 1, green: 0.8, blue: 0.4, alpha: 1)]
    }

    /// Pixabay asks for this line wherever its music plays.
    var credit: String? {
        switch self {
        case .lateSet:
            "Music by [AtlasAudio](https://pixabay.com/users/atlasaudio-54514918/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=519632) from [Pixabay](https://pixabay.com/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=519632)"
        case .afterDark:
            "Music by [Monume](https://pixabay.com/users/monume-44679891/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=629782) from [Pixabay](https://pixabay.com/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=629782)"
        case .quiet: nil
        }
    }

    var creditPlain: String? {
        switch self {
        case .lateSet: "AtlasAudio, from Pixabay"
        case .afterDark: "Monume, from Pixabay"
        case .quiet: nil
        }
    }

    /// Only profiles whose music shipped with this build, plus Quiet.
    static var available: [YearProfile] {
        allCases.filter { profile in profile.music.map { Bundle.main.url(forResource: $0, withExtension: "m4a") != nil } ?? true }
    }
}

/// A profile picture: two colours and a pattern of its own.
private struct ProfileTile: View {
    let profile: YearProfile

    var body: some View {
        ZStack {
            LinearGradient(colors: profile.tile, startPoint: .bottomLeading, endPoint: .topTrailing)
            Canvas { context, size in
                let w = size.width
                switch profile {
                case .lateSet:
                    // Rings, like a record seen from above.
                    for i in 1...5 {
                        let r = w * 0.09 * CGFloat(i)
                        context.stroke(Path(ellipseIn: CGRect(x: w * 0.62 - r, y: w * 0.68 - r, width: r * 2, height: r * 2)),
                                       with: .color(.white.opacity(0.22)), lineWidth: w * 0.018)
                    }
                    context.fill(Path(ellipseIn: CGRect(x: w * 0.57, y: w * 0.63, width: w * 0.1, height: w * 0.1)), with: .color(.white.opacity(0.8)))
                case .afterDark:
                    // Bars, like a level meter.
                    let heights: [CGFloat] = [0.35, 0.6, 0.45, 0.8, 0.55, 0.7, 0.3]
                    for (i, h) in heights.enumerated() {
                        let x = w * (0.16 + CGFloat(i) * 0.1)
                        context.fill(Path(CGRect(x: x, y: w * (0.88 - h * 0.7), width: w * 0.055, height: w * h * 0.7)),
                                     with: .color(.white.opacity(i == 3 ? 0.9 : 0.35)))
                    }
                case .quiet:
                    context.stroke(Path(CGRect(x: w * 0.3, y: w * 0.62, width: w * 0.4, height: 0).insetBy(dx: 0, dy: 0)),
                                   with: .color(.white.opacity(0.7)), lineWidth: w * 0.025)
                }
            }
        }
    }
}

private struct ProfilePicker: View {
    let profiles: [YearProfile]
    let last: YearProfile?
    let onPick: (YearProfile) -> Void
    let onClose: () -> Void
    @State private var hovered: YearProfile?
    @State private var shown = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            YearLook.black
            HStack {
                Text("POMOFOCUS").font(YearLook.display(22)).tracking(2.5).foregroundStyle(YearLook.red)
                Spacer()
                RoundIcon(symbol: "xmark", help: "Close", action: onClose)
            }
            .padding(.horizontal, 40)
            .padding(.top, 24)
            VStack(spacing: 34) {
                Text("Choose a profile").font(YearLook.text(40, bold: false))
                HStack(spacing: 30) {
                    ForEach(Array(profiles.enumerated()), id: \.element) { i, profile in
                        Button { onPick(profile) } label: {
                            VStack(spacing: 12) {
                                ProfileTile(profile: profile)
                                    .frame(width: 132, height: 132)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay { RoundedRectangle(cornerRadius: 6).stroke(YearLook.white, lineWidth: hovered == profile ? 3 : 0) }
                                Text(profile.name)
                                    .font(YearLook.text(15))
                                    .foregroundStyle(hovered == profile ? YearLook.white : YearLook.grey)
                                Text(profile == last ? "Last time" : " ")
                                    .font(YearLook.text(11))
                                    .foregroundStyle(YearLook.dim)
                            }
                        }
                        .buttonStyle(PressStyle())
                        .onHover { hovered = $0 ? profile : (hovered == profile ? nil : hovered) }
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 14)
                        .animation(.easeOut(duration: 0.5).delay(0.15 + Double(i) * 0.08), value: shown)
                        .help(profile.music == nil ? "No music" : "Plays its own soundtrack")
                    }
                }
                Text("Each profile has its own soundtrack.")
                    .font(YearLook.text(13))
                    .foregroundStyle(YearLook.dim)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { shown = true }
    }
}

/// The intro after picking a profile: the tile flies in, the name stamps on, then the year.
private struct YearIntro: View {
    let profile: YearProfile
    let year: Int
    let onDone: () -> Void
    @State private var stage = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(YearShow.self) private var show

    var body: some View {
        ZStack {
            YearLook.black
            // A wash of the profile's colour that blooms and fades.
            RadialGradient(colors: [profile.accent.opacity(stage >= 1 ? 0.55 : 0), .clear], center: .center, startRadius: 0, endRadius: 520)
                .scaleEffect(stage >= 2 ? 1.6 : 0.6)
                .opacity(stage >= 3 ? 0 : 1)
            ProfileTile(profile: profile)
                .frame(width: 132, height: 132)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .scaleEffect(stage >= 1 ? 7 : 1)
                .opacity(stage >= 1 ? 0 : 1)
            VStack(spacing: 2) {
                Text("POMOFOCUS")
                    .font(YearLook.display(96))
                    .tracking(stage >= 2 ? 6 : 40)
                    .foregroundStyle(profile.accent)
                    .shadow(color: profile.accent.opacity(0.6), radius: 30)
                Text(String(year))
                    .font(YearLook.displayLight(34))
                    .tracking(16)
                    .opacity(stage >= 2 ? 1 : 0)
            }
            .opacity(stage >= 2 && stage < 3 ? 1 : 0)
            .scaleEffect(stage >= 3 ? 1.08 : 1)
        }
        .task {
            if reduceMotion { stage = 3; onDone(); return }
            // The tile flies at the camera, the title slams in on the song's first downbeat,
            // holds for a bar, and the title page cuts in on the next one.
            let music = show.music
            withAnimation(.easeIn(duration: 0.5)) { stage = 1 }
            try? await Task.sleep(for: .seconds(music?.cutDelay(minimum: 0.5) ?? 0.5))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.55, bounce: 0.32)) { stage = 2 }
            show.flash += 1
            show.burst()
            let hold = music?.cutDelay(minimum: max(1.8, (music?.tempo.bar ?? 2) - 0.2)) ?? 2.2
            try? await Task.sleep(for: .seconds(max(0, hold - 0.4)))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.4)) { stage = 3 }
            try? await Task.sleep(for: .seconds(0.4))
            guard !Task.isCancelled else { return }
            onDone()
        }
    }
}

// MARK: - Episodes

private enum Episode: Hashable {
    case hours, days, months, hour, lists, longest, together, moods, type

    static func all(for replay: YearReplay) -> [Episode] {
        guard replay.hasFocus else { return [] }
        var list: [Episode] = [.hours, .days, .months, .hour]
        if !replay.topLists.isEmpty { list.append(.lists) }
        if replay.longestBlock != nil { list.append(.longest) }
        if !replay.buddies.isEmpty { list.append(.together) }
        if replay.hasMoods { list.append(.moods) }
        list.append(.type)
        return list
    }

    var title: String {
        switch self {
        case .hours: "The Hours"
        case .days: "Showing Up"
        case .months: "Month by Month"
        case .hour: "Your Hour"
        case .lists: "Top Lists"
        case .longest: "The Long One"
        case .together: "Together"
        case .moods: "How It Felt"
        case .type: "Your Focus Type"
        }
    }

    var blurb: String {
        switch self {
        case .hours: "How long you focused, and what that adds up to."
        case .days: "Every day you showed up, on one page."
        case .months: "The year a month at a time."
        case .hour: "The time of day you did your best work."
        case .lists: "Where the hours went."
        case .longest: "Your longest block and your biggest day."
        case .together: "The people you focused with."
        case .moods: "How the work felt."
        case .type: "What kind of focuser you were this year."
        }
    }

    /// Thumbnail colour. Muted, so the red stays the only loud colour on the page.
    var tint: Color {
        switch self {
        case .hours, .lists, .type: Color(hex: "3B1613")
        case .days, .together: Color(hex: "12302D")
        case .months, .longest: Color(hex: "3A2711")
        case .hour, .moods: Color(hex: "271A3B")
        }
    }

    /// Seconds on screen when playing.
    var length: Double {
        switch self {
        case .lists: 10
        case .type: 12
        default: 9
        }
    }
}

// MARK: - The sheet

private enum YearScreen: Equatable {
    case profiles, intro, home, episode(Int), quiz, credits
}

/// The year's title page and player. Space pauses, arrows change episode, Escape goes back.
struct YearSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let year: Int
    let onClose: () -> Void

    @AppStorage("year.music") private var musicOn = true
    @AppStorage("year.profile") private var lastProfile = ""
    @Environment(YearShow.self) private var show
    @State private var profile: YearProfile = .lateSet
    /// How long the current episode runs: its length, stretched to end on a downbeat.
    @State private var cutLength: Double = 9
    @State private var screen: YearScreen = .profiles
    @State private var watched: Set<Int> = []
    @State private var resumeAt: Int?
    @State private var paused = false
    @State private var runStart = Date()
    @State private var banked: Double = 0
    @State private var advance: Task<Void, Never>?
    @State private var saved = false
    @FocusState private var focused: Bool

    private var replay: YearReplay { model.yearReplay(year) }
    private var finished: Bool {
        YearReplay.wrapUpYear(for: Date()) == year || year < Calendar.current.component(.year, from: Date())
    }

    var body: some View {
        let replay = replay
        let episodes = Episode.all(for: replay)
        ZStack {
            YearLook.black
            switch screen {
            case .profiles:
                ProfilePicker(profiles: YearProfile.available, last: YearProfile(rawValue: lastProfile),
                              onPick: pick, onClose: onClose)
                    .transition(.opacity)
            case .intro:
                YearIntro(profile: profile, year: year) {
                    show.flash += 1
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) { screen = .home }
                }
            case .home:
                YearHome(replay: replay, finished: finished, episodes: episodes, watched: watched, resumeAt: resumeAt,
                         profile: profile, musicOn: $musicOn, hasMusic: show.music?.available ?? false, saved: saved,
                         onPlay: { play($0, episodes: episodes) }, onQuiz: { go(.quiz) }, onCredits: { go(.credits) },
                         onPoster: savePoster, onProfiles: { go(.profiles) }, onClose: onClose)
                    .transition(.yearCut)
            case .episode(let index):
                if index < episodes.count {
                    YearPlayer(episode: episodes[index], index: index, count: episodes.count, replay: replay,
                               length: cutLength, paused: paused, started: runStart, banked: banked, musicOn: $musicOn,
                               hasMusic: show.music?.available ?? false,
                               onPause: togglePause, onStep: { step($0, episodes: episodes) },
                               onBack: { go(.home) })
                        .id(index)
                        .transition(.yearCut)
                }
            case .quiz:
                YearQuiz(replay: replay) { go(.home) }.transition(.yearCut)
            case .credits:
                YearCredits(replay: replay, finished: finished, profile: profile) { go(.home) }.transition(.yearCut)
            }
            CutFlash(trigger: show.flash, color: show.accent)
        }
        .frame(width: 960, height: 600)
        .clipped()
        .environment(\.colorScheme, .dark)
        .foregroundStyle(YearLook.white)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in key(press.key, episodes: episodes) ? .handled : .ignored }
        .onAppear {
            YearLook.registerFonts()
            focused = true
        }
        .onDisappear {
            advance?.cancel()
            show.music?.stop(over: 0.2)
        }
        .onChange(of: musicOn) { _, on in
            on ? show.music?.play() : show.music?.stop()
            show.pulsing = on && !paused
        }
    }

    private func key(_ key: KeyEquivalent, episodes: [Episode]) -> Bool {
        switch (screen, key) {
        case (.home, .return), (.home, .space):
            guard !episodes.isEmpty else { return false }
            play(resumeAt ?? 0, episodes: episodes)
        case (.home, .escape), (.profiles, .escape): onClose()
        case (.episode, .space): togglePause()
        case (.episode, .rightArrow): step(1, episodes: episodes)
        case (.episode, .leftArrow): step(-1, episodes: episodes)
        case (.episode, .escape), (.quiz, .escape), (.credits, .escape): go(.home)
        default: return false
        }
        return true
    }

    private func pick(_ picked: YearProfile) {
        profile = picked
        lastProfile = picked.rawValue
        YearLook.accent = picked.accent
        show.music?.stop(over: 0.3)
        let music = YearMusic(file: picked.music, tempo: picked.tempo)
        show.music = music
        show.accent = picked.accent
        show.fireworkColors = picked.sparks
        show.pulsing = musicOn
        if musicOn { music.play() }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { screen = .intro }
    }

    private func go(_ next: YearScreen) {
        advance?.cancel()
        if case .episode(let index) = screen, next == .home { resumeAt = index }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { screen = next }
    }

    private func play(_ index: Int, episodes: [Episode]) {
        guard index >= 0, index < episodes.count else { return }
        advance?.cancel()
        if paused { show.music?.hold(false) }
        paused = false
        show.pulsing = musicOn
        banked = 0
        runStart = Date()
        // Each episode runs its length, then a little more so the next cut lands on a downbeat.
        cutLength = show.music?.cutDelay(minimum: episodes[index].length - 0.3) ?? episodes[index].length
        show.timing = show.music?.timing() ?? YearTiming()
        show.flash += 1
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) { screen = .episode(index) }
        schedule(index, after: cutLength, episodes: episodes)
    }

    private func schedule(_ index: Int, after seconds: Double, episodes: [Episode]) {
        advance?.cancel()
        advance = Task {
            try? await Task.sleep(for: .seconds(max(0, seconds)))
            guard !Task.isCancelled else { return }
            watched.insert(index)
            if index + 1 < episodes.count {
                play(index + 1, episodes: episodes)
            } else {
                resumeAt = nil
                go(.credits)
            }
        }
    }

    private func step(_ delta: Int, episodes: [Episode]) {
        guard case .episode(let index) = screen else { return }
        if delta > 0 { watched.insert(index) }
        let next = index + delta
        if next >= episodes.count {
            resumeAt = nil
            go(.credits)
        } else {
            play(max(0, next), episodes: episodes)
        }
    }

    private func togglePause() {
        guard case .episode(let index) = screen else { return }
        let episodes = Episode.all(for: replay)
        // The song pauses with the show, so the cut after resuming still lands on the beat.
        if paused {
            paused = false
            show.music?.hold(false)
            show.pulsing = musicOn
            runStart = Date()
            schedule(index, after: cutLength - banked, episodes: episodes)
        } else {
            advance?.cancel()
            banked += Date().timeIntervalSince(runStart)
            paused = true
            show.music?.hold(true)
            show.pulsing = false
        }
        _ = episodes
    }

    @MainActor private func savePoster() {
        let renderer = ImageRenderer(content: YearPoster(replay: replay, finished: finished).frame(width: 360, height: 540))
        renderer.scale = 3   // 1080 by 1620
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "My \(String(year)) in focus.png"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? png.write(to: url)
            Task { @MainActor in saved = true }
        }
    }
}

// MARK: - Title page

private struct YearHome: View {
    let replay: YearReplay
    let finished: Bool
    let episodes: [Episode]
    let watched: Set<Int>
    let resumeAt: Int?
    let profile: YearProfile
    @Binding var musicOn: Bool
    let hasMusic: Bool
    let saved: Bool
    let onPlay: (Int) -> Void
    let onQuiz: () -> Void
    let onCredits: () -> Void
    let onPoster: () -> Void
    let onProfiles: () -> Void
    let onClose: () -> Void
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            YearLook.black
                .overlay(alignment: .topLeading) {
                    YearRings(replay: replay, progress: shown ? 1 : 0)
                        .frame(width: 640, height: 640)
                        .offset(x: 470, y: -60)
                        .animation(reduceMotion ? nil : .easeOut(duration: 2.2), value: shown)
                }
                .clipped()
            LinearGradient(stops: [.init(color: YearLook.black, location: 0.3), .init(color: YearLook.black.opacity(0.75), location: 0.5),
                                   .init(color: .clear, location: 0.78)], startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: YearLook.black, location: 0.72)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                topBar
                hero.padding(.top, 12)
                Spacer(minLength: 0)
                row
            }
        }
        .onAppear { shown = true }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Text("POMOFOCUS").font(YearLook.display(22)).tracking(2.5).foregroundStyle(YearLook.accent)
            Spacer()
            if hasMusic {
                RoundIcon(symbol: musicOn ? "speaker.wave.2.fill" : "speaker.slash.fill", help: musicOn ? "Music off" : "Music on") {
                    musicOn.toggle()
                }
            }
            Button(action: onProfiles) {
                ProfileTile(profile: profile)
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .buttonStyle(PressStyle())
            .help("\(profile.name). Change profile")
            RoundIcon(symbol: "xmark", help: "Close", action: onClose)
        }
        .padding(.horizontal, 40)
        .padding(.top, 20)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Rectangle().fill(YearLook.accent).frame(width: 3, height: 13)
                Text(finished ? "YEAR IN REVIEW" : "THE YEAR SO FAR").eyebrow()
            }
            Text(String(replay.year))
                .font(YearLook.display(104))
                .padding(.top, 4)
                .padding(.top, -7)
            Text(finished ? "IN FOCUS" : "SO FAR")
                .font(YearLook.displayLight(32))
                .tracking(8)
                .foregroundStyle(YearLook.white.opacity(0.9))
            if replay.hasFocus {
                meta.padding(.top, 14)
                Text(logline)
                    .font(YearLook.text(14))
                    .foregroundStyle(YearLook.white.opacity(0.86))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 430, alignment: .leading)
                    .padding(.top, 10)
                buttons.padding(.top, 14)
            } else {
                Text("This fills in as you focus. Come back after a few blocks.")
                    .font(YearLook.text(14))
                    .foregroundStyle(YearLook.grey)
                    .padding(.top, 14)
            }
        }
        .padding(.leading, 48)
    }

    private var meta: some View {
        HStack(spacing: 10) {
            Text(replay.totalSeconds.yearHoursString).font(YearLook.text(13, bold: true)).foregroundStyle(YearLook.green)
            Text(String(replay.year)).font(YearLook.text(13)).foregroundStyle(YearLook.grey)
            Text(replay.focusType.title.replacingOccurrences(of: "The ", with: "").uppercased())
                .font(YearLook.text(10, bold: true))
                .tracking(0.8)
                .padding(.horizontal, 6)
                .frame(height: 18)
                .overlay { RoundedRectangle(cornerRadius: 2).stroke(YearLook.grey.opacity(0.7), lineWidth: 1) }
                .foregroundStyle(YearLook.grey)
            Text("\(episodes.count) episodes").font(YearLook.text(13)).foregroundStyle(YearLook.grey)
        }
    }

    /// One plain paragraph made from the year's own numbers.
    private var logline: String {
        var parts = ["\(replay.totalSeconds.yearHoursString) of focus over \(replay.daysFocused == 1 ? "one day" : "\(replay.daysFocused) days")."]
        var middle: [String] = []
        if let month = replay.bestMonth { middle.append("\(month.month.formatted(.dateTime.month(.wide))) was the big month") }
        if let list = replay.topLists.first { middle.append("\(list.name) took the most time") }
        if let hour = replay.peakHour { middle.append("\(hour.hourString12) was your hour") }
        if !middle.isEmpty {
            parts.append(ListFormatter.localizedString(byJoining: middle).prefix(1).uppercased()
                         + ListFormatter.localizedString(byJoining: middle).dropFirst() + ".")
        }
        return parts.joined(separator: " ")
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Button { onPlay(resumeAt ?? 0) } label: {
                Label(resumeAt.map { "Resume E\($0 + 1)" } ?? "Play", systemImage: "play.fill")
                    .font(YearLook.text(15, bold: true))
                    .padding(.horizontal, 22)
                    .frame(height: 40)
                    .foregroundStyle(.black)
                    .background(YearLook.white, in: RoundedRectangle(cornerRadius: 4))
            }
            .buttonStyle(PressStyle())
            if replay.hourGuesses != nil {
                Button(action: onQuiz) {
                    Label("Guess the hours", systemImage: "questionmark.circle")
                        .font(YearLook.text(15, bold: true))
                        .padding(.horizontal, 18)
                        .frame(height: 40)
                        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(PressStyle())
            }
            RoundIcon(symbol: saved ? "checkmark" : "square.and.arrow.down", size: 40,
                      help: "Save a poster of your year. Only numbers and your focus type go on it.", action: onPoster)
        }
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Episodes").font(YearLook.text(17, bold: true))
                Spacer()
                if hasMusic, let credit = profile.credit {
                    Text(.init(credit))
                        .font(YearLook.text(10.5))
                        .foregroundStyle(YearLook.dim)
                        .tint(YearLook.grey)
                        .padding(.trailing, 40)
                }
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(episodes.enumerated()), id: \.offset) { index, episode in
                        EpisodeCard(episode: episode, number: index + 1, replay: replay,
                                    watched: watched.contains(index), current: resumeAt == index) { onPlay(index) }
                    }
                    if !episodes.isEmpty {
                        ExtraCard(title: "The Credits", blurb: "Everyone who made this year.", symbol: "text.alignleft", action: onCredits)
                    }
                }
                .padding(.trailing, 40)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.never)
        }
        .padding(.leading, 48)
        .padding(.bottom, 16)
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

private struct RoundIcon: View {
    let symbol: String
    var size: CGFloat = 32
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.38, weight: .semibold))
                .frame(width: size, height: size)
                .background(Color.white.opacity(hovering ? 0.26 : 0.14), in: Circle())
                .overlay { Circle().stroke(YearLook.white.opacity(0.45), lineWidth: 1) }
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

private struct EpisodeCard: View {
    let episode: Episode
    let number: Int
    let replay: YearReplay
    let watched: Bool
    let current: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .bottomLeading) {
                    EpisodeThumb(episode: episode, replay: replay)
                    LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                    Text("\(number)")
                        .font(YearLook.display(34))
                        .padding(.leading, 9)
                        .padding(.bottom, 2)
                    if hovering {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13))
                            .frame(width: 32, height: 32)
                            .background(.black.opacity(0.55), in: Circle())
                            .overlay { Circle().stroke(YearLook.white, lineWidth: 1.2) }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if watched || current {
                        Rectangle().fill(YearLook.accent)
                            .frame(width: watched ? 176 : 60, height: 3)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    }
                }
                .frame(width: 176, height: 99)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay { RoundedRectangle(cornerRadius: 4).stroke(YearLook.white.opacity(hovering ? 0.9 : 0), lineWidth: 1.5) }
                Text(episode.title).font(YearLook.text(12.5, bold: true)).lineLimit(1)
                Text(episode.blurb)
                    .font(YearLook.text(11))
                    .foregroundStyle(YearLook.grey)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 176, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .scaleEffect(hovering ? 1.03 : 1)
        .animation(.easeOut(duration: 0.18), value: hovering)
        .onHover { hovering = $0 }
        .help("Play episode \(number)")
    }
}

private struct ExtraCard: View {
    let title: String
    let blurb: String
    let symbol: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                ZStack {
                    YearLook.panel
                    Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(YearLook.grey)
                }
                .frame(width: 176, height: 99)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay { RoundedRectangle(cornerRadius: 4).stroke(YearLook.white.opacity(hovering ? 0.9 : 0.12), lineWidth: hovering ? 1.5 : 1) }
                Text(title).font(YearLook.text(12.5, bold: true))
                Text(blurb).font(YearLook.text(11)).foregroundStyle(YearLook.grey).lineLimit(2)
            }
            .frame(width: 176, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .scaleEffect(hovering ? 1.03 : 1)
        .animation(.easeOut(duration: 0.18), value: hovering)
        .onHover { hovering = $0 }
    }
}

/// A small picture for each episode, drawn from the same numbers the episode shows.
private struct EpisodeThumb: View {
    let episode: Episode
    let replay: YearReplay

    var body: some View {
        ZStack {
            LinearGradient(colors: [episode.tint, YearLook.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
            switch episode {
            case .hours:
                Text("\(replay.totalSeconds / 3600)")
                    .font(YearLook.display(64))
                    .foregroundStyle(YearLook.white.opacity(0.9))
                    .offset(x: 34, y: -6)
            case .days:
                DotYear(replay: replay, progress: 1, cell: 3.2)
                    .frame(width: 170, height: 23)
                    .offset(y: -12)
            case .months:
                MonthBars(replay: replay, progress: 1, width: 7, height: 50, spacing: 4, labels: false)
                    .offset(x: 18, y: -8)
            case .hour:
                ClockRose(hours: replay.hours, peak: replay.peakHour, progress: 1, labels: false)
                    .frame(width: 84, height: 84)
                    .offset(x: 36, y: -4)
            case .lists:
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(1...3, id: \.self) { n in
                        OutlinedText(text: "\(n)", font: YearLook.display(CGFloat(58 - n * 10)), stroke: YearLook.white.opacity(0.7))
                    }
                }
                .offset(x: 34, y: -6)
            case .longest:
                Text(replay.longestBlock?.seconds.focusDurationString ?? "")
                    .font(YearLook.display(40))
                    .foregroundStyle(YearLook.white.opacity(0.9))
                    .offset(x: 26, y: -8)
            case .together:
                Image(systemName: "person.2.fill").font(.system(size: 34)).foregroundStyle(YearLook.white.opacity(0.75)).offset(x: 34, y: -6)
            case .moods:
                MoodBloom(valence: ((replay.moodAverage ?? 4) - 1) / 6, turning: false)
                    .frame(width: 66, height: 66)
                    .offset(x: 40, y: -6)
            case .type:
                Image(systemName: replay.focusType.symbol).font(.system(size: 34)).foregroundStyle(YearLook.accent).offset(x: 40, y: -6)
            }
        }
    }
}

// MARK: - Player

private struct YearPlayer: View {
    let episode: Episode
    let index: Int
    let count: Int
    let replay: YearReplay
    let length: Double
    let paused: Bool
    let started: Date
    let banked: Double
    @Binding var musicOn: Bool
    let hasMusic: Bool
    let onPause: () -> Void
    let onStep: (Int) -> Void
    let onBack: () -> Void
    @State private var controls = true
    @State private var hide: Task<Void, Never>?

    var body: some View {
        ZStack {
            YearLook.black
            EpisodeContent(episode: episode, replay: replay)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            TitleCard(number: index + 1, title: episode.title)
            chrome.opacity(controls || paused ? 1 : 0).animation(.easeOut(duration: 0.25), value: controls || paused)
            NextEpisodeButton(length: length, paused: paused, started: started, banked: banked,
                              last: index + 1 == count) { onStep(1) }
        }
        .contentShape(Rectangle())
        .onContinuousHover { phase in if case .active = phase { wake() } }
        .onAppear { wake() }
        .onDisappear { hide?.cancel() }
    }

    private func wake() {
        controls = true
        hide?.cancel()
        hide = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            controls = false
        }
    }

    private var chrome: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "arrow.left").font(.system(size: 20, weight: .medium)).frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("Back to the title page")
                Spacer()
            }
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .background(LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom).frame(height: 110), alignment: .top)
            Spacer()
            VStack(spacing: 12) {
                Scrubber(length: length, paused: paused, started: started, banked: banked)
                HStack(spacing: 22) {
                    control(paused ? "play.fill" : "pause.fill", help: paused ? "Play" : "Pause", action: onPause)
                    control("backward.end.fill", help: "Previous episode") { onStep(-1) }
                        .disabled(index == 0).opacity(index == 0 ? 0.35 : 1)
                    control("forward.end.fill", help: "Next episode") { onStep(1) }
                    if hasMusic {
                        control(musicOn ? "speaker.wave.2.fill" : "speaker.slash.fill", help: musicOn ? "Music off" : "Music on") { musicOn.toggle() }
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Text("E\(index + 1)").font(YearLook.text(14, bold: true))
                        Text(episode.title).font(YearLook.text(14)).foregroundStyle(YearLook.white.opacity(0.85))
                    }
                    Spacer()
                    control("rectangle.stack", help: "Episodes", action: onBack)
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
            .padding(.top, 40)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom))
        }
    }

    private func control(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18)).frame(width: 30, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(help)
        .accessibilityLabel(help)
    }
}

/// "E3 · Month by Month" in the corner for the first moments of an episode.
private struct TitleCard: View {
    let number: Int
    let title: String
    @State private var visible = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("EPISODE \(number)").eyebrow(YearLook.accent)
            Text(title).font(YearLook.display(26))
        }
        .padding(.leading, 64)
        .padding(.top, 70)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(false)
        .task {
            try? await Task.sleep(for: .seconds(2.6))
            withAnimation(.easeOut(duration: 0.6)) { visible = false }
        }
    }
}

private struct Scrubber: View {
    let length: Double
    let paused: Bool
    let started: Date
    let banked: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { context in
            let elapsed = min(length, banked + (paused ? 0 : context.date.timeIntervalSince(started)))
            HStack(spacing: 14) {
                GeometryReader { proxy in
                    let x = proxy.size.width * max(0, elapsed / length)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.28)).frame(height: 4)
                        Capsule().fill(YearLook.accent).frame(width: x, height: 4)
                        Circle().fill(YearLook.accent).frame(width: 13, height: 13).offset(x: x - 6.5)
                    }
                    .frame(height: 13)
                }
                .frame(height: 13)
                Text("0:\(String(format: "%02d", Int((length - elapsed).rounded(.up))))")
                    .font(YearLook.text(12).monospacedDigit())
                    .foregroundStyle(YearLook.white.opacity(0.85))
            }
        }
    }
}

/// Shows for the last few seconds of an episode, filling as the next one gets close.
private struct NextEpisodeButton: View {
    let length: Double
    let paused: Bool
    let started: Date
    let banked: Double
    let last: Bool
    let action: () -> Void

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { context in
            let elapsed = banked + (paused ? 0 : context.date.timeIntervalSince(started))
            let left = length - elapsed
            let window = 3.5
            Button(action: action) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.3))
                    RoundedRectangle(cornerRadius: 4).fill(YearLook.white)
                        .frame(width: 168 * min(1, max(0, (window - left) / window)))
                    Label(last ? "Credits" : "Next Episode", systemImage: "play.fill")
                        .font(YearLook.text(14, bold: true))
                        .foregroundStyle(.black)
                        .padding(.leading, 18)
                }
                .frame(width: 168, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .buttonStyle(PressStyle())
            .opacity(left <= window ? 1 : 0)
            .animation(.easeOut(duration: 0.3), value: left <= window)
            .padding(.trailing, 28)
            .padding(.bottom, 96)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }
}

// MARK: - Episode content

/// A number that counts up from zero.
private struct CountUp: View, @preconcurrency Animatable {
    var value: Double
    let format: (Int) -> String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Text(format(Int(value.rounded()))) }
}

/// Lines land on the beat: in from a little large and out of focus, settling with a spring.
private struct Reveal: ViewModifier {
    let shown: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown || reduceMotion ? 1 : 1.12, anchor: .leading)
            .blur(radius: shown || reduceMotion ? 0 : 10)
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.28).delay(delay), value: shown)
    }
}

/// How screens cut: the new one pushes in out of a blur, the old one falls back into it.
private struct CutModifier: ViewModifier {
    let scale: CGFloat
    let blur: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content.scaleEffect(scale).blur(radius: blur).opacity(opacity)
    }
}

extension AnyTransition {
    fileprivate static var yearCut: AnyTransition {
        .asymmetric(insertion: .modifier(active: CutModifier(scale: 1.08, blur: 18, opacity: 0), identity: CutModifier(scale: 1, blur: 0, opacity: 1)),
                    removal: .modifier(active: CutModifier(scale: 0.94, blur: 12, opacity: 0), identity: CutModifier(scale: 1, blur: 0, opacity: 1)))
    }
}

/// A quick flash of light on every cut.
private struct CutFlash: View {
    let trigger: Int
    let color: Color
    @State private var level = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RadialGradient(colors: [Color.white.opacity(0.9), color.opacity(0.6), color.opacity(0)], center: .center, startRadius: 0, endRadius: 700)
            .opacity(level)
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
            .onChange(of: trigger) {
                guard !reduceMotion else { return }
                level = 0.32
                withAnimation(.easeOut(duration: 0.5)) { level = 0 }
            }
    }
}

/// Text with an outline and a dark fill, for the big rank numbers.
private struct OutlinedText: View {
    let text: String
    let font: Font
    let stroke: Color

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                let angle = Double(i) / 8 * 2 * .pi
                Text(text).font(font).foregroundStyle(stroke).offset(x: cos(angle) * 1.6, y: sin(angle) * 1.6)
            }
            Text(text).font(font).foregroundStyle(YearLook.black)
        }
    }
}

private struct EpisodeContent: View {
    let episode: Episode
    let replay: YearReplay
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(YearShow.self) private var show

    var body: some View {
        Group {
            switch episode {
            case .hours: hours
            case .days: days
            case .months: months
            case .hour: hour
            case .lists: lists
            case .longest: longest
            case .together: together
            case .moods: moods
            case .type: type
            }
        }
        .padding(.horizontal, 64)
        .padding(.top, 150)
        .onAppear {
            // Counters start on the next beat and land on a downbeat.
            let t = show.timing
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: max(0.8, t.land - t.offset)).delay(t.offset)) { shown = true }
        }
        .task {
            guard !reduceMotion, episode == .hours || episode == .type else { return }
            try? await Task.sleep(for: .seconds(show.timing.land))
            guard !Task.isCancelled else { return }
            show.flash += 1
            show.burst()
        }
    }

    /// Steps were tenths of half a second; now each lands on the nearest beat (or half beat).
    private func reveal(_ step: Double) -> Reveal {
        let t = show.timing
        return Reveal(shown: shown, delay: t.at((step * 0.4 / t.step).rounded()))
    }

    private func big(_ size: CGFloat) -> Font { YearLook.display(size) }

    private func body(_ text: String, size: CGFloat = 16) -> some View {
        Text(text)
            .font(YearLook.text(size))
            .foregroundStyle(YearLook.white.opacity(0.82))
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func stat(_ label: String, _ value: String, small: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased()).eyebrow()
            Text(value)
                .font(small ? YearLook.text(17, bold: true) : YearLook.display(34))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1) }
    }

    private var hours: some View {
        HStack(alignment: .top, spacing: 56) {
            VStack(alignment: .leading, spacing: 0) {
                Text("RUNNING TIME").eyebrow(YearLook.accent).modifier(reveal(0))
                CountUp(value: shown ? Double(replay.totalSeconds / 3600) : 0) { "\($0)" }
                    .font(big(200))
                    .padding(.top, -11)
                Text(replay.totalSeconds >= 36000 ? "HOURS OF FOCUS" : replay.totalSeconds.focusDurationString.uppercased() + " OF FOCUS")
                    .font(YearLook.displayLight(30)).tracking(6)
                    .modifier(reveal(0.6))
                if let change = replay.changeOnLastYear {
                    Text("\(change >= 0 ? "Up" : "Down") \(abs(Int((change * 100).rounded())))% on \(String(replay.year - 1))")
                        .font(YearLook.text(14, bold: true))
                        .foregroundStyle(change >= 0 ? YearLook.green : YearLook.accent)
                        .padding(.top, 12)
                        .modifier(reveal(1.4))
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                stat("Blocks", "\(replay.blockCount)").modifier(reveal(1))
                stat("Days", "\(replay.daysFocused)").modifier(reveal(1.3))
                ForEach(Array(replay.comparisons.enumerated()), id: \.offset) { i, line in
                    stat("Or", line, small: true).modifier(reveal(1.6 + Double(i) * 0.3))
                }
            }
            .frame(width: 300)
            .padding(.top, 30)
        }
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("YOU SHOWED UP ON").eyebrow(YearLook.accent).modifier(reveal(0))
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                CountUp(value: shown ? Double(replay.daysFocused) : 0) { "\($0)" }.font(big(150))
                Text("DAYS").font(YearLook.displayLight(36)).tracking(6)
            }
            .padding(.top, -9)
            DotYear(replay: replay, progress: shown ? 1 : 0, cell: 15.2)
                .frame(width: 806, height: 106)
                .padding(.top, 18)
                .animation(reduceMotion ? nil : .easeInOut(duration: 2.4).delay(0.6), value: shown)
            body(replay.longestStreak > 1 && replay.streakEnd != nil
                 ? "Longest run: \(replay.longestStreak) days in a row, ending \(replay.streakEnd!.formatted(.dateTime.day().month(.wide)))."
                 : "Next year, try two days in a row.")
                .padding(.top, 18)
                .modifier(reveal(2.6))
        }
    }

    private var months: some View {
        HStack(alignment: .bottom, spacing: 60) {
            VStack(alignment: .leading, spacing: 0) {
                Text("YOUR BIGGEST MONTH").eyebrow(YearLook.accent).modifier(reveal(0))
                if let best = replay.bestMonth {
                    Text(best.month.formatted(.dateTime.month(.wide)).uppercased())
                        .font(big(110))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.top, -6)
                        .modifier(reveal(0.4))
                    body("\(best.seconds.focusDurationString) of focus.").modifier(reveal(0.9))
                }
            }
            .frame(width: 330, alignment: .leading)
            MonthBars(replay: replay, progress: shown ? 1 : 0, width: 24, height: 230, spacing: 11, labels: true)
        }
    }

    private var hour: some View {
        HStack(alignment: .center, spacing: 56) {
            VStack(alignment: .leading, spacing: 0) {
                Text("YOUR FOCUS HOUR").eyebrow(YearLook.accent).modifier(reveal(0))
                Text(replay.peakHour?.hourString12 ?? "")
                    .font(big(150))
                    .padding(.top, -9)
                    .modifier(reveal(0.4))
                if let day = replay.bestWeekday {
                    Text("\(Calendar.current.weekdaySymbols[day - 1].uppercased())S WERE YOUR DAY")
                        .font(YearLook.displayLight(26)).tracking(4)
                        .modifier(reveal(1))
                }
                body(replay.rhythm, size: 15)
                    .frame(width: 380, alignment: .leading)
                    .padding(.top, 14)
                    .modifier(reveal(1.6))
            }
            ClockRose(hours: replay.hours, peak: replay.peakHour, progress: shown ? 1 : 0, labels: true)
                .frame(width: 300, height: 300)
                .animation(reduceMotion ? nil : .easeOut(duration: 1.8).delay(0.5), value: shown)
        }
        .padding(.top, -40)
    }

    private var lists: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("TOP LISTS THIS YEAR").eyebrow(YearLook.accent).modifier(reveal(0))
            HStack(alignment: .bottom, spacing: 26) {
                ForEach(Array(replay.topLists.enumerated()), id: \.offset) { i, list in
                    HStack(alignment: .bottom, spacing: -14) {
                        OutlinedText(text: "\(i + 1)", font: big(170), stroke: YearLook.white.opacity(i == 0 ? 0.95 : 0.55))
                            .frame(minWidth: 96, alignment: .trailing)
                            .padding(.top, -10)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(list.name)
                                .font(YearLook.text(i == 0 ? 20 : 16, bold: true))
                                .lineLimit(2)
                                .frame(width: 150, alignment: .leading)
                            Text(list.seconds.focusDurationString).font(YearLook.text(13)).foregroundStyle(YearLook.grey)
                        }
                        .padding(14)
                        .frame(width: 178, height: 120, alignment: .bottomLeading)
                        .background(i == 0 ? YearLook.accent.opacity(0.9) : YearLook.card, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .modifier(reveal(0.5 + Double(i) * 0.5))
                }
            }
            .padding(.top, 26)
            if replay.listCount > replay.topLists.count {
                body("Out of \(replay.listCount) lists.", size: 13).padding(.top, 18).modifier(reveal(2.2))
            }
        }
    }

    private var longest: some View {
        HStack(alignment: .top, spacing: 60) {
            VStack(alignment: .leading, spacing: 0) {
                Text("YOUR LONGEST BLOCK").eyebrow(YearLook.accent).modifier(reveal(0))
                if let block = replay.longestBlock {
                    CountUp(value: shown ? Double(block.seconds) : 0) { $0.focusDurationString }
                        .font(big(150))
                        .padding(.top, -9)
                    body("\(block.start.formatted(.dateTime.weekday(.wide).day().month(.wide))), from \(block.start.formatted(date: .omitted, time: .shortened)).")
                        .modifier(reveal(1))
                }
            }
            if let day = replay.bestDay {
                VStack(alignment: .leading, spacing: 0) {
                    stat("Biggest day", day.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    stat("On that day", day.seconds.focusDurationString)
                    stat("Average block", replay.averageBlock.focusDurationString)
                }
                .frame(width: 260)
                .padding(.top, 34)
                .modifier(reveal(1.6))
            }
        }
    }

    private var together: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let top = replay.buddies.first {
                Text("YOUR STUDY BUDDY").eyebrow(YearLook.accent).modifier(reveal(0))
                Text(top.name.uppercased())
                    .font(big(130))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .frame(maxWidth: 800, alignment: .leading)
                    .padding(.top, -8)
                    .modifier(reveal(0.4))
                body("\(top.seconds.focusDurationString) of focus together.", size: 18).modifier(reveal(1))
                if replay.buddies.count > 1 {
                    body("Also with \(ListFormatter.localizedString(byJoining: replay.buddies.dropFirst().map(\.name))).", size: 14)
                        .padding(.top, 8)
                        .modifier(reveal(1.6))
                }
            }
        }
    }

    private var moods: some View {
        let average = replay.moodAverage ?? 4
        return HStack(alignment: .center, spacing: 56) {
            VStack(alignment: .leading, spacing: 0) {
                Text("HOW IT FELT").eyebrow(YearLook.accent).modifier(reveal(0))
                Text(MoodColor.tone(average).uppercased())
                    .font(big(110))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.top, -7)
                    .modifier(reveal(0.4))
                HStack(spacing: 0) {
                    stat("Pleasant", "\(Int((replay.moodMix.pleasant * 100).rounded()))%")
                    stat("Unpleasant", "\(Int((replay.moodMix.unpleasant * 100).rounded()))%")
                }
                .frame(width: 360)
                .modifier(reveal(1))
                if !replay.topFeelings.isEmpty {
                    body("Words you picked most: \(ListFormatter.localizedString(byJoining: replay.topFeelings)).", size: 14)
                        .padding(.top, 6)
                        .modifier(reveal(1.5))
                }
                if let month = replay.brightestMonth {
                    body("\(month.formatted(.dateTime.month(.wide))) felt best.", size: 14).modifier(reveal(2))
                }
            }
            .frame(width: 420, alignment: .leading)
            MoodBloom(valence: (average - 1) / 6)
                .frame(width: 230, height: 230)
                .modifier(reveal(0.8))
        }
        .padding(.top, -30)
    }

    private var type: some View {
        let type = replay.focusType
        return VStack(alignment: .leading, spacing: 0) {
            Text("YOUR FOCUS TYPE").eyebrow(YearLook.accent).modifier(reveal(0))
            Image(systemName: type.symbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(YearLook.accent)
                .padding(.top, 20)
                .modifier(reveal(0.8))
            Text(type.title.uppercased())
                .font(big(120))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, -7)
                .scaleEffect(shown || reduceMotion ? 1 : 1.6, anchor: .leading)
                .blur(radius: shown || reduceMotion ? 0 : 16)
                .opacity(shown ? 1 : 0)
                .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.3).delay(show.timing.land), value: shown)
            body(type.line, size: 18).modifier(reveal(2.6))
            HStack(spacing: 0) {
                ForEach(traits, id: \.0) { name, value in stat(name, value) }
            }
            .frame(width: 620)
            .padding(.top, 26)
            .modifier(reveal(3.4))
        }
    }

    private var traits: [(String, String)] {
        var list: [(String, String)] = [("Average block", replay.averageBlock.focusDurationString)]
        if let hour = replay.peakHour { list.append(("Focus hour", hour.hourString12)) }
        if let rate = replay.finishRate { list.append(("Ran to the bell", "\(Int((rate * 100).rounded()))%")) }
        else { list.append(("Days", "\(replay.daysFocused)")) }
        return list
    }
}

// MARK: - Charts

/// The year's days as dots, a column per week. Lit days fill in from January on.
private struct DotYear: View, @preconcurrency Animatable {
    let replay: YearReplay
    var progress: Double
    let cell: CGFloat
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            let calendar = Calendar.current
            let offset = calendar.component(.weekday, from: replay.start) - 1
            let days = calendar.range(of: .day, in: .year, for: replay.start)?.count ?? 365
            let lit = Int(Double(days) * progress)
            let dot = cell * 0.72
            for d in 0..<days {
                let index = d + offset
                let rect = CGRect(x: CGFloat(index / 7) * cell, y: CGFloat(index % 7) * cell, width: dot, height: dot)
                guard let date = calendar.date(byAdding: .day, value: d, to: replay.start) else { continue }
                let on = d < lit && replay.focusedDays.contains(date)
                let future = date >= replay.end
                let color: Color = on ? YearLook.accent : YearLook.white.opacity(future ? 0.04 : 0.12)
                context.fill(Path(roundedRect: rect, cornerRadius: dot * 0.2), with: .color(color))
            }
        }
        .accessibilityLabel("\(replay.daysFocused) days with focus")
    }
}

private struct MonthBars: View {
    let replay: YearReplay
    let progress: Double
    let width: CGFloat
    let height: CGFloat
    let spacing: CGFloat
    let labels: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let most = max(1, replay.months.map(\.seconds).max() ?? 1)
        let best = replay.bestMonth?.month
        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(Array(replay.months.enumerated()), id: \.offset) { i, month in
                VStack(spacing: 6) {
                    Rectangle()
                        .fill(month.month == best ? YearLook.accent : YearLook.white.opacity(month.seconds > 0 ? 0.42 : 0.1))
                        .frame(width: width, height: max(2, height * CGFloat(month.seconds) / CGFloat(most) * progress))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.8).delay(0.6 + Double(i) * 0.06), value: progress)
                    if labels {
                        Text(month.month.formatted(.dateTime.month(.narrow)))
                            .font(YearLook.text(11, bold: true))
                            .foregroundStyle(month.month == best ? YearLook.accent : YearLook.grey)
                    }
                }
                .help("\(month.month.formatted(.dateTime.month(.wide))): \(month.seconds.focusDurationString)")
            }
        }
        .frame(height: height + (labels ? 22 : 0), alignment: .bottom)
    }
}

/// Twenty-four bars around a dial, one per hour, the longest at the year's focus hour.
private struct ClockRose: View, @preconcurrency Animatable {
    let hours: [Int]
    let peak: Int?
    var progress: Double
    let labels: Bool
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let inner = size.width * 0.2, outer = size.width * 0.5
            let most = Double(max(1, hours.max() ?? 1))
            let line = max(2, size.width * 0.022)
            context.stroke(Path(ellipseIn: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2)),
                           with: .color(YearLook.white.opacity(0.18)), lineWidth: 1)
            for h in 0..<24 {
                let angle = Double(h) / 24 * 2 * .pi - .pi / 2
                let share = Double(hours[h]) / most
                let length = (outer - inner - line) * max(0.03, share) * progress
                var path = Path()
                path.move(to: CGPoint(x: center.x + cos(angle) * (inner + line), y: center.y + sin(angle) * (inner + line)))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * (inner + line + length), y: center.y + sin(angle) * (inner + line + length)))
                context.stroke(path, with: .color(h == peak ? YearLook.accent : YearLook.white.opacity(0.4)), lineWidth: line)
            }
            guard labels else { return }
            for (h, label) in [(0, "12A"), (6, "6A"), (12, "12P"), (18, "6P")] {
                let angle = Double(h) / 24 * 2 * .pi - .pi / 2
                let r = inner - 14
                context.draw(Text(label).font(YearLook.text(10, bold: true)).foregroundStyle(YearLook.grey),
                             at: CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r))
            }
        }
        .accessibilityLabel("Focus by hour of the day")
    }
}

/// The key art: twelve rings, one per month from January in the middle, with a tick for
/// every day. Days with focus are lit; the best month is drawn brightest.
struct YearRings: View, @preconcurrency Animatable {
    let replay: YearReplay
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let calendar = Calendar.current
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = size.width / 2 - 4
            let inner = outer * 0.2
            let step = (outer - inner) / 12
            let best = replay.bestMonth?.month
            for m in 0..<12 {
                guard let month = calendar.date(byAdding: .month, value: m, to: replay.start),
                      let days = calendar.range(of: .day, in: .month, for: month)?.count else { continue }
                let r = inner + step * CGFloat(m)
                let isBest = month == best
                for d in 0..<days {
                    guard let date = calendar.date(byAdding: .day, value: d, to: month) else { continue }
                    let angle = (Double(d) + 0.5) / Double(days) * 2 * .pi - .pi / 2
                    let lit = replay.focusedDays.contains(date) && Double(m * 31 + d) / 372 <= progress
                    var path = Path()
                    path.move(to: CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r))
                    path.addLine(to: CGPoint(x: center.x + cos(angle) * (r + step * 0.62), y: center.y + sin(angle) * (r + step * 0.62)))
                    let color: Color = lit ? (isBest ? YearLook.white : YearLook.accent) : YearLook.white.opacity(date >= replay.end ? 0.03 : 0.08)
                    context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: max(1.5, step * 0.16), lineCap: .butt))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Extras

private struct YearQuiz: View {
    let replay: YearReplay
    let onDone: () -> Void
    @State private var picked: Int?
    @Environment(YearShow.self) private var show

    var body: some View {
        let guesses = replay.hourGuesses ?? []
        let answer = replay.totalSeconds / 3600
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button(action: onDone) {
                    Image(systemName: "arrow.left").font(.system(size: 20, weight: .medium)).frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("Back")
                Spacer()
            }
            Text("SPECIAL FEATURE").eyebrow(YearLook.accent).padding(.top, 40)
            Text("GUESS THE HOURS").font(YearLook.display(72))
            Text("How many hours did you focus in \(String(replay.year))?")
                .font(YearLook.text(16))
                .foregroundStyle(YearLook.white.opacity(0.82))
            HStack(spacing: 14) {
                ForEach(Array(guesses.enumerated()), id: \.offset) { i, guess in
                    option(guess, right: guess == answer, index: i)
                }
            }
            .padding(.top, 30)
            Group {
                if let picked {
                    Text(guesses[picked] == answer ? "Right. \(answer) hours." : "Not quite. It was \(answer) hours.")
                        .foregroundStyle(guesses[picked] == answer ? YearLook.green : YearLook.white)
                } else {
                    Text(" ")
                }
            }
            .font(YearLook.text(16, bold: true))
            .padding(.top, 22)
            Spacer()
        }
        .padding(.horizontal, 64)
        .padding(.top, 24)
    }

    private func option(_ guess: Int, right: Bool, index: Int) -> some View {
        let border: Color = picked == nil ? YearLook.white.opacity(0.15) : right ? YearLook.green : (picked == index ? YearLook.accent : .clear)
        return Button {
            if picked == nil {
                picked = index
                if right { show.burst() }
                NSHapticFeedbackManager.defaultPerformer.perform(right ? .levelChange : .generic, performanceTime: .now)
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(guess)").font(YearLook.display(70))
                Text("HOURS").eyebrow()
            }
            .padding(20)
            .frame(width: 200, height: 150, alignment: .bottomLeading)
            .background(YearLook.panel, in: RoundedRectangle(cornerRadius: 4))
            .overlay { RoundedRectangle(cornerRadius: 4).stroke(border, lineWidth: 2) }
            .opacity(picked != nil && !right && picked != index ? 0.4 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .animation(.easeOut(duration: 0.25), value: picked)
    }
}

private struct YearCredits: View {
    let replay: YearReplay
    let finished: Bool
    let profile: YearProfile
    let onDone: () -> Void
    @State private var rolled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(YearShow.self) private var show

    private var entries: [(String, String)] {
        var list: [(String, String)] = [("Starring", "You")]
        if !replay.topLists.isEmpty { list.append(("Featuring", replay.topLists.map(\.name).joined(separator: "\n"))) }
        if !replay.buddies.isEmpty { list.append(("With", replay.buddies.map(\.name).joined(separator: "\n"))) }
        list.append(("Focus type", replay.focusType.title))
        list.append(("Filmed on", replay.daysFocused == 1 ? "One day" : "\(replay.daysFocused) days"))
        list.append(("Running time", replay.totalSeconds.yearHoursString))
        if let block = replay.longestBlock { list.append(("Longest take", block.seconds.focusDurationString)) }
        if let month = replay.bestMonth { list.append(("Best month", month.month.formatted(.dateTime.month(.wide)))) }
        if let credit = profile.creditPlain { list.append(("Music", credit)) }
        list.append(("Type", "Big Shoulders and Instrument Sans\nSIL Open Font License"))
        return list
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                VStack(spacing: 30) {
                    Text("YOUR \(String(replay.year)) \(finished ? "IN FOCUS" : "SO FAR")").font(YearLook.display(44))
                    ForEach(entries, id: \.0) { role, name in
                        VStack(spacing: 5) {
                            Text(role.uppercased()).eyebrow()
                            Text(name).font(YearLook.text(20, bold: true)).multilineTextAlignment(.center)
                        }
                    }
                    Text("Breaks were taken during the making of this year.")
                        .font(YearLook.text(13))
                        .foregroundStyle(YearLook.grey)
                        .padding(.top, 16)
                }
                .frame(width: proxy.size.width)
                .fixedSize(horizontal: false, vertical: true)
                .offset(y: rolled ? -CGFloat(entries.count) * 86 - 200 : proxy.size.height)
                Button(action: onDone) {
                    Image(systemName: "arrow.left").font(.system(size: 20, weight: .medium)).frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help("Back")
                .padding(.leading, 28)
                .padding(.top, 22)
            }
            .task {
                let duration = reduceMotion ? 0.01 : 4 + Double(entries.count) * 2
                withAnimation(.linear(duration: duration)) { rolled = true }
                if !reduceMotion {
                    try? await Task.sleep(for: .seconds(show.music?.cutDelay(minimum: 0.3) ?? 0.5))
                    show.burst()
                    try? await Task.sleep(for: .seconds(show.music?.cutDelay(minimum: 2.5) ?? 3))
                    show.burst()
                }
                try? await Task.sleep(for: .seconds(duration + (reduceMotion ? 8 : 1.5) - (reduceMotion ? 0 : 3)))
                guard !Task.isCancelled else { return }
                onDone()
            }
        }
        .background(YearLook.black)
    }
}

/// The shareable poster, drawn at 360 by 540 points. Numbers and the focus type only:
/// list names, friends and moods stay on this Mac.
struct YearPoster: View {
    let replay: YearReplay
    let finished: Bool

    var body: some View {
        GeometryReader { proxy in
            let s = proxy.size.width / 360
            ZStack(alignment: .topLeading) {
                YearLook.black
                    .overlay(alignment: .top) {
                        YearRings(replay: replay, progress: 1)
                            .frame(width: 420 * s, height: 420 * s)
                            .offset(y: -10 * s)
                    }
                    .clipped()
                LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: YearLook.black, location: 0.72)],
                               startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    Text("POMOFOCUS").font(YearLook.display(15 * s)).tracking(2 * s).foregroundStyle(YearLook.accent)
                    Spacer(minLength: 0)
                    Text(finished ? "YEAR IN REVIEW" : "THE YEAR SO FAR")
                        .font(YearLook.text(8 * s, bold: true)).tracking(1.6 * s)
                        .foregroundStyle(YearLook.grey)
                    Text(String(replay.year)).font(YearLook.display(104 * s)).padding(.top, 2 * s)
                    Text(finished ? "IN FOCUS" : "SO FAR").font(YearLook.displayLight(30 * s)).tracking(7 * s)
                    HStack(spacing: 8 * s) {
                        Text(replay.totalSeconds.yearHoursString).font(YearLook.text(11 * s, bold: true)).foregroundStyle(YearLook.green)
                        Text(replay.focusType.title.replacingOccurrences(of: "The ", with: "").uppercased())
                            .font(YearLook.text(8 * s, bold: true))
                            .padding(.horizontal, 5 * s)
                            .padding(.vertical, 2 * s)
                            .overlay { RoundedRectangle(cornerRadius: 2 * s).stroke(YearLook.grey, lineWidth: 1 * s) }
                            .foregroundStyle(YearLook.grey)
                    }
                    .padding(.top, 12 * s)
                    Text(billing)
                        .font(YearLook.text(7 * s))
                        .foregroundStyle(YearLook.grey)
                        .lineSpacing(2 * s)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14 * s)
                }
                .foregroundStyle(YearLook.white)
                .padding(26 * s)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .environment(\.colorScheme, .dark)
    }

    private var billing: String {
        var parts = ["\(replay.blockCount) blocks", "\(replay.daysFocused) days"]
        if replay.longestStreak > 1 { parts.append("longest run \(replay.longestStreak) days") }
        if let month = replay.bestMonth { parts.append("best month \(month.month.formatted(.dateTime.month(.wide)))") }
        if let hour = replay.peakHour { parts.append("focus hour \(hour.hourString12)") }
        return parts.joined(separator: "  ·  ").uppercased()
    }
}
