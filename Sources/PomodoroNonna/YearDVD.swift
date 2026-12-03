import AppKit
import SwiftUI

// "Your year in focus", played like an old DVD: the tray opens, the disc goes in, a warning
// screen, then a main menu with music. Play All runs the year as chapters.

// MARK: - Look

enum DVDStyle {
    static let black = Color(hex: "0B0806")
    static let amber = Color(hex: "F0B46A")
    static let cream = Color(hex: "F6E7CF")
    static let rose = Color(hex: "C65A6E")
    static let plum = Color(hex: "4A1E3A")
    static let teal = Color(hex: "1F5C5A")
    static let wine = Color(hex: "6B1E24")
    static let gold = Color(hex: "D9A441")
    static let osd = Color(hex: "A6F0A0")
    static let warning = Color(hex: "E0473C")

    static func caps(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }

    static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .regular, design: .serif).italic()
    }

    static func osdFont(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .monospaced)
    }
}

private extension View {
    func capsText(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> some View {
        font(DVDStyle.caps(size, weight)).tracking(size * 0.16)
    }
}

// MARK: - What's on the disc

private enum DVDScreen: Equatable {
    case loading, warning, menu, scenes, extras, setup, chapter(Int), quiz, deleted, credits, cover, ejecting

    var isMenuLike: Bool {
        switch self {
        case .menu, .scenes, .extras, .setup, .quiz, .deleted, .cover: true
        default: false
        }
    }
}

private enum Chapter: Hashable {
    case hours, days, months, hour, lists, longest, together, moods, type

    static func all(for replay: YearReplay) -> [Chapter] {
        guard replay.hasFocus else { return [] }
        var chapters: [Chapter] = [.hours, .days, .months, .hour]
        if !replay.topLists.isEmpty { chapters.append(.lists) }
        if replay.longestBlock != nil { chapters.append(.longest) }
        if !replay.buddies.isEmpty { chapters.append(.together) }
        if replay.hasMoods { chapters.append(.moods) }
        chapters.append(.type)
        return chapters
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

    var tint: Color {
        switch self {
        case .hours: DVDStyle.wine
        case .days: DVDStyle.teal
        case .months: DVDStyle.rose
        case .hour: DVDStyle.plum
        case .lists: DVDStyle.wine
        case .longest: Color(hex: "6A4320")
        case .together: DVDStyle.teal
        case .moods: DVDStyle.plum
        case .type: Color(hex: "7A5418")
        }
    }

    /// Seconds on screen during Play All.
    var length: Double {
        switch self {
        case .lists: 10
        case .type: 11
        default: 8.5
        }
    }
}

private enum Extra: CaseIterable {
    case quiz, deleted, credits, cover, back

    var title: String {
        switch self {
        case .quiz: "Guess the Running Time"
        case .deleted: "Deleted Scenes"
        case .credits: "The Credits"
        case .cover: "The Cover"
        case .back: "Main Menu"
        }
    }
}

extension Int {
    var hourString12: String {
        let h = self % 12 == 0 ? 12 : self % 12
        return "\(h) \(self < 12 ? "AM" : "PM")"
    }
}

// MARK: - The player

/// The year's disc. Arrow keys and Return work the menus like a remote; space pauses.
struct YearSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let year: Int
    let onClose: () -> Void

    @AppStorage("year.dvdMusic") private var musicOn = true
    @AppStorage("year.dvdEffects") private var effectsOn = true
    @State private var audio: YearDVDAudio?
    @State private var screen: DVDScreen = .loading
    @State private var loadStage = 0
    @State private var menuIndex = 0
    @State private var sceneIndex = 0
    @State private var extrasIndex = 0
    @State private var setupIndex = 0
    @State private var paused = false
    @State private var playingAll = true
    @State private var runStart = Date()
    @State private var banked: Double = 0
    @State private var advance: Task<Void, Never>?
    @State private var sequence: Task<Void, Never>?
    @State private var osd: String?
    @State private var osdTask: Task<Void, Never>?
    @State private var lastInput = Date()
    @State private var saver = false
    @State private var saverTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    private var replay: YearReplay { model.yearReplay(year) }
    private var finished: Bool {
        YearReplay.wrapUpYear(for: Date()) == year || year < Calendar.current.component(.year, from: Date())
    }

    var body: some View {
        let replay = replay
        let chapters = Chapter.all(for: replay)
        VStack(spacing: 0) {
            ZStack {
                DVDStyle.black
                content(replay: replay, chapters: chapters)
                    .transition(.opacity)
                if saver { DVDScreensaver(year: year).transition(.opacity) }
                DVDScreenFinish()
                osdLayer
            }
            .frame(width: 720, height: 480)
            .clipped()
            .contentShape(Rectangle())
            remote(chapters: chapters)
        }
        .frame(width: 720, height: 532)
        .background(DVDStyle.black)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(DVDStyle.cream)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in key(press.key, chapters: chapters) ? .handled : .ignored }
        .onAppear {
            focused = true
            let audio = YearDVDAudio()
            audio.musicOn = musicOn
            audio.effectsOn = effectsOn
            self.audio = audio
            startLoading()
        }
        .onDisappear {
            sequence?.cancel(); advance?.cancel(); osdTask?.cancel(); saverTask?.cancel()
            audio?.shutDown()
        }
        .onChange(of: musicOn) { _, on in audio?.musicOn = on }
        .onChange(of: effectsOn) { _, on in audio?.effectsOn = on }
    }

    @ViewBuilder private func content(replay: YearReplay, chapters: [Chapter]) -> some View {
        switch screen {
        case .loading, .ejecting:
            DVDLoading(stage: loadStage, year: year, ejecting: screen == .ejecting)
                .onTapGesture { if screen == .loading { finishLoading() } }
        case .warning:
            DVDWarning(replay: replay)
                .onTapGesture { showMenu() }
        case .menu:
            DVDMainMenu(replay: replay, finished: finished, selection: $menuIndex,
                        items: replay.hasFocus ? ["Play All", "Scene Selection", "Special Features", "Setup"] : ["Setup"],
                        onHover: hovered, onPick: { pickMenu($0, chapters: chapters) })
        case .scenes:
            DVDScenes(replay: replay, chapters: chapters, selection: $sceneIndex, onHover: hovered) { index in
                if index >= chapters.count { go(.menu) } else { play(from: index, all: true, chapters: chapters) }
            }
        case .extras:
            DVDListScreen(title: "Special Features", items: extras(replay).map(\.title), selection: $extrasIndex, onHover: hovered) { index in
                pickExtra(extras(replay)[index], chapters: chapters)
            }
        case .setup:
            DVDListScreen(title: "Setup", items: ["Music: \(musicOn ? "On" : "Off")", "Sound effects: \(effectsOn ? "On" : "Off")", "Main Menu"],
                          selection: $setupIndex, onHover: hovered) { index in
                switch index {
                case 0: musicOn.toggle()
                case 1: effectsOn.toggle()
                default: go(.menu)
                }
            }
        case .chapter(let index):
            if index < chapters.count {
                DVDChapterStage(chapter: chapters[index], number: index + 1, replay: replay, paused: paused,
                                started: runStart, banked: banked)
                    .id(index)
                    .transition(.opacity)
                    .onTapGesture { step(1, chapters: chapters) }
            }
        case .quiz:
            DVDQuiz(replay: replay, onDone: { go(.extras) }, sound: { audio?.play($0) })
        case .deleted:
            DVDDeletedScenes(replay: replay) { go(.extras) }
        case .credits:
            DVDCredits(replay: replay) { go(.menu) }
                .onTapGesture { go(.menu) }
        case .cover:
            DVDCoverScreen(replay: replay, finished: finished) { go(.extras) }
        }
    }

    private var osdLayer: some View {
        VStack {
            HStack {
                Spacer()
                if let osd {
                    Text(osd)
                        .font(DVDStyle.osdFont(18))
                        .foregroundStyle(DVDStyle.osd)
                        .shadow(color: DVDStyle.osd.opacity(0.6), radius: 4)
                        .padding(.top, 22)
                        .padding(.trailing, 28)
                        .transition(.opacity)
                }
            }
            Spacer()
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.15), value: osd)
    }

    // MARK: Remote

    private func remote(chapters: [Chapter]) -> some View {
        HStack(spacing: 8) {
            remoteButton("MENU", label: "Main menu", wide: true) { if screen != .loading && screen != .ejecting { go(.menu) } }
            Spacer().frame(width: 10)
            remoteButton("backward.end.fill", label: "Previous chapter") { step(-1, chapters: chapters) }
            remoteButton(isPlaying ? "pause.fill" : "play.fill", label: isPlaying ? "Pause" : "Play") { playPause(chapters: chapters) }
            remoteButton("forward.end.fill", label: "Next chapter") { step(1, chapters: chapters) }
            Spacer()
            Text(counter(chapters: chapters))
                .font(DVDStyle.osdFont(12))
                .foregroundStyle(DVDStyle.osd.opacity(0.85))
                .frame(width: 120)
            Spacer()
            remoteButton(musicOn ? "speaker.wave.2.fill" : "speaker.slash.fill", label: musicOn ? "Music off" : "Music on") { musicOn.toggle() }
            remoteButton("eject.fill", label: "Eject and close") { eject() }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(
            LinearGradient(colors: [Color(hex: "2A2522"), Color(hex: "151210")], startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1) }
    }

    private var isPlaying: Bool {
        if case .chapter = screen { return !paused }
        return false
    }

    private func counter(chapters: [Chapter]) -> String {
        switch screen {
        case .chapter(let i): String(format: "CH %02d / %02d", i + 1, chapters.count)
        case .loading: "LOADING"
        case .ejecting: "EJECT"
        case .credits: "CREDITS"
        default: "MENU"
        }
    }

    private func remoteButton(_ symbol: String, label: String, wide: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            noteInput()
            action()
        } label: {
            Group {
                if wide {
                    Text(symbol).font(.system(size: 10, weight: .bold)).tracking(1.2)
                } else {
                    Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                }
            }
            .foregroundStyle(DVDStyle.cream.opacity(0.85))
            .frame(width: wide ? 58 : 34, height: 28)
            .background(
                Capsule().fill(LinearGradient(colors: [Color(hex: "3A3330"), Color(hex: "231E1B")], startPoint: .top, endPoint: .bottom))
            )
            .overlay { Capsule().stroke(Color.white.opacity(0.1), lineWidth: 0.8) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    // MARK: Moving around

    private func extras(_ replay: YearReplay) -> [Extra] {
        Extra.allCases.filter { $0 != .quiz || replay.hourGuesses != nil }
    }

    private func key(_ key: KeyEquivalent, chapters: [Chapter]) -> Bool {
        noteInput()
        switch screen {
        case .loading:
            if key == .return || key == .space || key == .escape { finishLoading() }
            return true
        case .warning:
            if key == .return || key == .space { showMenu() }
            return true
        case .ejecting:
            return true
        case .chapter:
            switch key {
            case .space, .return: playPause(chapters: chapters)
            case .rightArrow: step(1, chapters: chapters)
            case .leftArrow: step(-1, chapters: chapters)
            case .escape: go(.menu)
            default: return false
            }
            return true
        case .credits:
            if key == .escape || key == .return { go(.menu) }
            return true
        case .menu:
            if key == .escape { eject(); return true }
            return listKeys(key, count: replay.hasFocus ? 4 : 1, selection: $menuIndex) { pickMenu($0, chapters: chapters) }
        case .scenes:
            if key == .escape { go(.menu); return true }
            let count = chapters.count + 1
            switch key {
            case .leftArrow: moveSelection($sceneIndex, by: -1, count: count)
            case .rightArrow: moveSelection($sceneIndex, by: 1, count: count)
            case .upArrow: moveSelection($sceneIndex, by: -3, count: count)
            case .downArrow: moveSelection($sceneIndex, by: 3, count: count)
            case .return, .space:
                audio?.play(.select)
                if sceneIndex >= chapters.count { go(.menu) } else { play(from: sceneIndex, all: true, chapters: chapters) }
            default: return false
            }
            return true
        case .extras:
            if key == .escape { go(.menu); return true }
            let items = extras(replay)
            return listKeys(key, count: items.count, selection: $extrasIndex) { pickExtra(items[$0], chapters: chapters) }
        case .setup:
            if key == .escape { go(.menu); return true }
            return listKeys(key, count: 3, selection: $setupIndex) { index in
                switch index {
                case 0: musicOn.toggle()
                case 1: effectsOn.toggle()
                default: go(.menu)
                }
            }
        case .quiz, .deleted, .cover:
            if key == .escape { go(.extras); return true }
            return false
        }
    }

    private func listKeys(_ key: KeyEquivalent, count: Int, selection: Binding<Int>, pick: (Int) -> Void) -> Bool {
        switch key {
        case .upArrow: moveSelection(selection, by: -1, count: count)
        case .downArrow: moveSelection(selection, by: 1, count: count)
        case .return, .space:
            audio?.play(.select)
            pick(min(selection.wrappedValue, count - 1))
        default: return false
        }
        return true
    }

    private func moveSelection(_ selection: Binding<Int>, by delta: Int, count: Int) {
        let next = min(count - 1, max(0, selection.wrappedValue + delta))
        guard next != selection.wrappedValue else { return }
        selection.wrappedValue = next
        audio?.play(.move)
    }

    private func hovered() {
        noteInput()
        audio?.play(.move)
    }

    private func pickMenu(_ index: Int, chapters: [Chapter]) {
        audio?.play(.select)
        guard replay.hasFocus else { go(.setup); return }
        switch index {
        case 0: play(from: 0, all: true, chapters: chapters)
        case 1: sceneIndex = 0; go(.scenes)
        case 2: extrasIndex = 0; go(.extras)
        default: setupIndex = 0; go(.setup)
        }
    }

    private func pickExtra(_ extra: Extra, chapters: [Chapter]) {
        audio?.play(.select)
        switch extra {
        case .quiz: go(.quiz)
        case .deleted: go(.deleted)
        case .credits: go(.credits)
        case .cover: go(.cover)
        case .back: go(.menu)
        }
    }

    private func go(_ next: DVDScreen) {
        advance?.cancel()
        paused = false
        withAnimation(.easeInOut(duration: reduceMotion ? 0.15 : 0.45)) { screen = next }
        if next != .quiz { focused = true }
        if next.isMenuLike {
            audio?.startMusic()
            audio?.duck(false)
        } else if next == .credits {
            audio?.duck(false)
        }
        scheduleSaver()
    }

    // MARK: Playback

    private func play(from index: Int, all: Bool, chapters: [Chapter]) {
        guard index >= 0, index < chapters.count else { return }
        playingAll = all
        paused = false
        banked = 0
        runStart = Date()
        saver = false
        saverTask?.cancel()
        withAnimation(.easeInOut(duration: reduceMotion ? 0.15 : 0.5)) { screen = .chapter(index) }
        audio?.startMusic()
        audio?.duck(true)
        show(osd: "▶ PLAY")
        scheduleAdvance(chapters: chapters)
    }

    private func scheduleAdvance(chapters: [Chapter]) {
        advance?.cancel()
        guard case .chapter(let index) = screen, !paused, index < chapters.count else { return }
        let remaining = max(0.1, chapters[index].length - banked)
        advance = Task { @MainActor in
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            step(1, chapters: chapters, quiet: true)
        }
    }

    private func step(_ delta: Int, chapters: [Chapter], quiet: Bool = false) {
        guard case .chapter(let index) = screen else {
            if delta > 0, screen == .menu, replay.hasFocus { play(from: 0, all: true, chapters: chapters) }
            return
        }
        let next = index + delta
        if next < 0 { banked = 0; runStart = Date(); scheduleAdvance(chapters: chapters); return }
        if next >= chapters.count { go(.credits); return }
        if !quiet { show(osd: delta > 0 ? "▶▶|" : "|◀◀") }
        banked = 0
        runStart = Date()
        paused = false
        withAnimation(.easeInOut(duration: reduceMotion ? 0.15 : 0.5)) { screen = .chapter(next) }
        scheduleAdvance(chapters: chapters)
    }

    private func playPause(chapters: [Chapter]) {
        guard case .chapter = screen else {
            if screen == .menu, replay.hasFocus { play(from: 0, all: true, chapters: chapters) }
            return
        }
        if paused {
            paused = false
            runStart = Date()
            show(osd: "▶ PLAY")
            scheduleAdvance(chapters: chapters)
        } else {
            banked += Date().timeIntervalSince(runStart)
            paused = true
            advance?.cancel()
            osdTask?.cancel()
            osd = "❚❚ PAUSE"
        }
    }

    private func show(osd text: String) {
        osdTask?.cancel()
        osd = text
        osdTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            if !paused { osd = nil }
        }
    }

    // MARK: Loading and ejecting

    private func startLoading() {
        screen = .loading
        loadStage = 0
        sequence?.cancel()
        sequence = Task { @MainActor in
            let steps: [(Double, Int, String?, YearDVDAudio.Effect?)] = reduceMotion
                ? [(0.2, 4, "LOADING", nil)]
                : [(0.5, 1, "OPEN", .trayOpen), (1.0, 2, nil, nil), (0.9, 3, "CLOSE", .trayClose), (1.0, 4, "LOADING", .spinUp)]
            for (wait, stage, text, effect) in steps {
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                if let effect { audio?.play(effect) }
                withAnimation(.spring(duration: 0.8, bounce: 0.15)) { loadStage = stage }
                if let text { osdTask?.cancel(); osd = text }
            }
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            finishLoading()
        }
    }

    private func finishLoading() {
        sequence?.cancel()
        osd = nil
        withAnimation(.easeInOut(duration: 0.5)) { screen = replay.hasFocus ? .warning : .menu }
        if !replay.hasFocus { audio?.startMusic(); return }
        sequence = Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, screen == .warning else { return }
            showMenu()
        }
    }

    private func showMenu() {
        sequence?.cancel()
        menuIndex = 0
        go(.menu)
    }

    private func eject() {
        guard screen != .ejecting else { return }
        sequence?.cancel()
        advance?.cancel()
        audio?.stopMusic(over: 0.5)
        audio?.play(.trayOpen)
        loadStage = reduceMotion ? 3 : 4
        withAnimation(.easeInOut(duration: 0.3)) { screen = .ejecting }
        osd = "EJECT"
        sequence = Task { @MainActor in
            if !reduceMotion {
                try? await Task.sleep(for: .seconds(0.3))
                withAnimation(.spring(duration: 0.8, bounce: 0.1)) { loadStage = 2 }
                try? await Task.sleep(for: .seconds(0.9))
            }
            onClose()
        }
    }

    // MARK: Screensaver

    private func noteInput() {
        lastInput = Date()
        if saver { withAnimation(.easeOut(duration: 0.3)) { saver = false } }
        scheduleSaver()
    }

    private func scheduleSaver() {
        saverTask?.cancel()
        guard screen.isMenuLike, !reduceMotion else { return }
        saverTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(45))
            guard !Task.isCancelled, screen.isMenuLike else { return }
            withAnimation(.easeIn(duration: 0.6)) { saver = true }
        }
    }
}

// MARK: - The disc

/// A disc with a rainbow sheen that stays put while the printed label turns, the way light
/// sits still on a spinning disc.
struct DVDDisc: View {
    let year: Int
    var spinning = false
    var speed: Double = 2.4
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turned = false

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().fill(Color(hex: "BFC3C9"))
                Circle().fill(AngularGradient(colors: [
                    Color(hex: "C9CDD3"), Color(hex: "F4A6C8"), Color(hex: "F7E08A"), Color(hex: "9FE6D8"),
                    Color(hex: "A9B4F5"), Color(hex: "C9CDD3"), Color(hex: "F4C59A"), Color(hex: "B6F0B0"),
                    Color(hex: "C8A9F2"), Color(hex: "C9CDD3"),
                ], center: .center))
                .opacity(0.75)
                Circle().fill(RadialGradient(colors: [.white.opacity(0.0), .white.opacity(0.35), .white.opacity(0)],
                                             center: .center, startRadius: size * 0.2, endRadius: size * 0.5))
                label(size)
                    .rotationEffect(.degrees(turned ? 360 : 0))
                Circle().fill(Color(hex: "D9DCE0").opacity(0.9)).frame(width: size * 0.2)
                Circle().fill(DVDStyle.black).frame(width: size * 0.09)
                Circle().stroke(Color.white.opacity(0.5), lineWidth: max(0.5, size * 0.004))
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { spin() }
            .onChange(of: spinning) { _, _ in spin() }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func spin() {
        guard spinning, !reduceMotion else { return }
        turned = false
        withAnimation(.linear(duration: speed).repeatForever(autoreverses: false)) { turned = true }
    }

    private func label(_ size: CGFloat) -> some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [DVDStyle.wine, Color(hex: "2A0F14")], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.62)
            Text(String(year))
                .font(DVDStyle.title(size * 0.11))
                .foregroundStyle(DVDStyle.amber)
                .offset(y: -size * 0.17)
            Text("IN FOCUS")
                .font(DVDStyle.caps(size * 0.035, .bold))
                .tracking(size * 0.008)
                .foregroundStyle(DVDStyle.cream.opacity(0.85))
                .offset(y: size * 0.17)
        }
    }
}

// MARK: - Screens

/// The tray opens, the disc drops in, the tray closes, then it spins up.
private struct DVDLoading: View {
    let stage: Int
    let year: Int
    let ejecting: Bool

    var body: some View {
        ZStack {
            // Tray with the disc: out for stages 1 to 3, the disc in from stage 2.
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "2C2826"), Color(hex: "161311")], startPoint: .top, endPoint: .bottom))
                    .frame(width: 420, height: 260)
                    .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.08)) }
                Circle().fill(Color(hex: "0E0C0B")).frame(width: 236)
                Circle().stroke(Color.white.opacity(0.06), lineWidth: 1).frame(width: 236)
                DVDDisc(year: year)
                    .frame(width: 220)
                    .offset(y: stage >= 2 ? 0 : -520)
                    .opacity(stage >= 2 ? 1 : 0)
            }
            .offset(y: stage >= 1 && stage <= 2 ? 40 : 420)
            .opacity(stage == 4 ? 0 : 1)

            if stage == 4 && !ejecting {
                VStack(spacing: 18) {
                    DVDDisc(year: year, spinning: true, speed: 0.6)
                        .frame(width: 70)
                    BlinkingText(text: "LOADING")
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Loading the disc")
    }
}

private struct BlinkingText: View {
    let text: String
    @State private var on = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(text)
            .font(DVDStyle.osdFont(16))
            .foregroundStyle(DVDStyle.osd)
            .opacity(on ? 1 : 0.15)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.55).repeatForever()) { on = false }
            }
    }
}

private struct DVDWarning: View {
    let replay: YearReplay

    var body: some View {
        VStack(spacing: 22) {
            Text("WARNING")
                .capsText(30, .heavy)
                .foregroundStyle(DVDStyle.warning)
            Text("This disc contains \(replay.totalSeconds.yearHoursString) of focus, recorded on \(replay.daysFocused == 1 ? "one day" : "\(replay.daysFocused) days") in \(String(replay.year)).")
                .font(.system(size: 17, weight: .medium))
                .multilineTextAlignment(.center)
            Text("Skipping breaks is strongly discouraged. Any resemblance to procrastination is purely coincidental.")
                .font(.system(size: 13))
                .foregroundStyle(DVDStyle.cream.opacity(0.65))
                .multilineTextAlignment(.center)
            Text("Click or press Return")
                .font(DVDStyle.osdFont(11))
                .foregroundStyle(DVDStyle.osd.opacity(0.7))
                .padding(.top, 12)
        }
        .frame(width: 500)
        .padding(34)
        .overlay { Rectangle().stroke(DVDStyle.cream.opacity(0.35), lineWidth: 1) }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: "08061A"))
    }
}

/// Soft coloured light drifting behind the menus, like the moving backgrounds of old discs.
private struct DVDMotion: View {
    var colors: [Color] = [DVDStyle.wine, DVDStyle.plum, Color(hex: "7A4A18")]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        DVDStyle.black
            .overlay {
                ZStack {
                    ForEach(Array(colors.enumerated()), id: \.offset) { i, color in
                        RadialGradient(colors: [color.opacity(0.9), color.opacity(0)], center: .center, startRadius: 0, endRadius: 300)
                            .frame(width: 640, height: 640)
                            .offset(x: offset(i).width * (drift ? 1 : -1), y: offset(i).height * (drift ? -1 : 1))
                            .animation(reduceMotion ? nil : .easeInOut(duration: 9 + Double(i) * 3).repeatForever(autoreverses: true), value: drift)
                    }
                }
            }
            .clipped()
            .compositingGroup()
        .onAppear { if !reduceMotion { drift = true } }
    }

    private func offset(_ i: Int) -> CGSize {
        [CGSize(width: -180, height: -90), CGSize(width: 200, height: 120), CGSize(width: 40, height: -160)][i % 3]
    }
}

/// Grain, scan lines and a dark edge over the whole screen. Drawn once.
private struct DVDScreenFinish: View {
    var body: some View {
        ZStack {
            Canvas { context, size in
                var y: CGFloat = 0
                while y < size.height {
                    context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.12)))
                    y += 3
                }
                var seed: UInt32 = 3
                for _ in 0..<2400 {
                    seed = seed &* 1_664_525 &+ 1_013_904_223
                    let x = CGFloat(seed % 720)
                    seed = seed &* 1_664_525 &+ 1_013_904_223
                    let yy = CGFloat(seed % 480)
                    context.fill(Path(CGRect(x: x, y: yy, width: 1, height: 1)), with: .color(.white.opacity(0.05)))
                }
            }
            RadialGradient(colors: [.clear, .black.opacity(0.55)], center: .center, startRadius: 220, endRadius: 520)
        }
        .drawingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct DVDMenuItem: View {
    let text: String
    let selected: Bool
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "play.fill")
                .font(.system(size: size * 0.6))
                .opacity(selected ? 1 : 0)
            Text(text.uppercased()).capsText(size, selected ? .bold : .medium)
        }
        .foregroundStyle(selected ? DVDStyle.amber : DVDStyle.cream.opacity(0.6))
        .shadow(color: selected ? DVDStyle.amber.opacity(0.7) : .clear, radius: 8)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}

private struct DVDMainMenu: View {
    let replay: YearReplay
    let finished: Bool
    @Binding var selection: Int
    let items: [String]
    let onHover: () -> Void
    let onPick: (Int) -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            DVDMotion()
            DVDDisc(year: replay.year, spinning: true, speed: 14)
                .frame(width: 430)
                .offset(x: 260, y: 40)
                .opacity(0.9)
                .shadow(color: .black.opacity(0.6), radius: 30)
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text("POMOFOCUS PRESENTS")
                        .capsText(10)
                        .foregroundStyle(DVDStyle.cream.opacity(0.6))
                    Text(finished ? "Your \(String(replay.year))" : "Your \(String(replay.year))")
                        .font(DVDStyle.title(58))
                        .foregroundStyle(DVDStyle.amber)
                        .padding(.top, 10)
                    Text(finished ? "in Focus" : "so Far")
                        .font(DVDStyle.title(58))
                        .foregroundStyle(DVDStyle.cream)
                        .offset(x: 40, y: -10)
                    if replay.hasFocus {
                        Text("\(replay.totalSeconds.yearHoursString.uppercased())  ·  \(replay.daysFocused) DAYS")
                            .capsText(10)
                            .foregroundStyle(DVDStyle.cream.opacity(0.55))
                    } else {
                        Text("Finish a block or two and this disc fills in.")
                            .font(.system(size: 13))
                            .foregroundStyle(DVDStyle.cream.opacity(0.65))
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                            DVDMenuItem(text: item, selected: i == selection)
                                .onHover { inside in if inside && selection != i { selection = i; onHover() } }
                                .onTapGesture { selection = i; onPick(i) }
                        }
                    }
                    .padding(.top, 38)
                }
                .padding(.leading, 56)
                .opacity(shown ? 1 : 0)
                .offset(x: shown ? 0 : -20)
                Spacer()
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 1.0).delay(0.2)) { shown = true } }
    }
}

private struct DVDListScreen: View {
    let title: String
    let items: [String]
    @Binding var selection: Int
    let onHover: () -> Void
    let onPick: (Int) -> Void

    var body: some View {
        ZStack {
            DVDMotion(colors: [DVDStyle.plum, DVDStyle.teal, DVDStyle.wine])
            HStack(alignment: .center, spacing: 40) {
                VStack(alignment: .leading, spacing: 18) {
                    Text(title)
                        .font(DVDStyle.title(44))
                        .foregroundStyle(DVDStyle.amber)
                        .padding(.bottom, 16)
                    ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                        DVDMenuItem(text: item, selected: i == selection, size: 14)
                            .onHover { inside in if inside && selection != i { selection = i; onHover() } }
                            .onTapGesture { selection = i; onPick(i) }
                    }
                }
                Spacer()
            }
            .padding(.leading, 64)
        }
    }
}

private struct DVDScenes: View {
    let replay: YearReplay
    let chapters: [Chapter]
    @Binding var selection: Int
    let onHover: () -> Void
    let onPick: (Int) -> Void

    var body: some View {
        ZStack {
            DVDMotion(colors: [DVDStyle.teal, DVDStyle.wine, DVDStyle.plum])
            VStack(alignment: .leading, spacing: 16) {
                Text("Scene Selection")
                    .font(DVDStyle.title(34))
                    .foregroundStyle(DVDStyle.amber)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(186), spacing: 18), count: 3), spacing: 14) {
                    ForEach(Array(chapters.enumerated()), id: \.offset) { i, chapter in
                        thumb(chapter, number: i + 1, selected: selection == i)
                            .onHover { inside in if inside && selection != i { selection = i; onHover() } }
                            .onTapGesture { selection = i; onPick(i) }
                    }
                }
                DVDMenuItem(text: "Main Menu", selected: selection >= chapters.count, size: 12)
                    .onHover { inside in if inside && selection != chapters.count { selection = chapters.count; onHover() } }
                    .onTapGesture { onPick(chapters.count) }
            }
            .padding(.horizontal, 48)
        }
    }

    private func thumb(_ chapter: Chapter, number: Int, selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(RadialGradient(colors: [chapter.tint, chapter.tint.opacity(0.35)], center: .center, startRadius: 0, endRadius: 120))
                Text(glyph(chapter))
                    .font(DVDStyle.title(28))
                    .foregroundStyle(DVDStyle.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 10)
            }
            .frame(height: chapters.count > 6 ? 70 : 92)
            .overlay { RoundedRectangle(cornerRadius: 4).stroke(selected ? DVDStyle.amber : DVDStyle.cream.opacity(0.2), lineWidth: selected ? 2 : 1) }
            .shadow(color: selected ? DVDStyle.amber.opacity(0.5) : .clear, radius: 10)
            Text("\(number). \(chapter.title)".uppercased())
                .capsText(8.5, selected ? .bold : .medium)
                .foregroundStyle(selected ? DVDStyle.amber : DVDStyle.cream.opacity(0.65))
                .lineLimit(1)
        }
        .scaleEffect(selected ? 1.04 : 1)
        .animation(.spring(duration: 0.3, bounce: 0.3), value: selected)
        .contentShape(Rectangle())
    }

    private func glyph(_ chapter: Chapter) -> String {
        switch chapter {
        case .hours: replay.totalSeconds.yearHoursString
        case .days: "\(replay.daysFocused) days"
        case .months: replay.bestMonth?.month.formatted(.dateTime.month(.wide)) ?? "Months"
        case .hour: replay.peakHour?.hourString12 ?? "Hours"
        case .lists: "No. 1"
        case .longest: replay.longestBlock?.seconds.focusDurationString ?? "Long"
        case .together: "Together"
        case .moods: MoodColor.tone(replay.moodAverage ?? 4)
        case .type: "?"
        }
    }
}

/// The bouncing logo, after a while with nothing pressed. It changes colour on every wall.
private struct DVDScreensaver: View {
    let year: Int
    private let colors = [DVDStyle.amber, DVDStyle.rose, DVDStyle.osd, Color(hex: "8FB8FF"), DVDStyle.cream]

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let w: Double = 720 - 150, h: Double = 480 - 70
            let x = bounce(t * 70, w), y = bounce(t * 55 + 120, h)
            let hits = Int(t * 70 / w) + Int((t * 55 + 120) / h)
            ZStack(alignment: .topLeading) {
                Color.black
                HStack(spacing: 8) {
                    DVDDisc(year: year).frame(width: 40)
                    Text("FOCUS").capsText(18, .heavy)
                }
                .foregroundStyle(colors[hits % colors.count])
                .colorMultiply(colors[hits % colors.count])
                .frame(width: 150, height: 70)
                .offset(x: x, y: y)
            }
        }
        .allowsHitTesting(false)
    }

    private func bounce(_ value: Double, _ span: Double) -> Double {
        let m = value.truncatingRemainder(dividingBy: span * 2)
        return m < span ? m : span * 2 - m
    }
}

// MARK: - Chapters

private struct DVDChapterStage: View {
    let chapter: Chapter
    let number: Int
    let replay: YearReplay
    let paused: Bool
    let started: Date
    let banked: Double
    @State private var titleShown = false

    var body: some View {
        ZStack {
            DVDMotion(colors: [chapter.tint, DVDStyle.black, chapter.tint.opacity(0.6)])
            VStack(spacing: 0) {
                Color.black.frame(height: 38)
                ZStack(alignment: .topLeading) {
                    DVDChapterContent(chapter: chapter, replay: replay)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(format: "CHAPTER %d", number))
                            .capsText(9)
                            .foregroundStyle(DVDStyle.amber)
                        Text(chapter.title)
                            .font(DVDStyle.title(20))
                    }
                    .padding(.leading, 30)
                    .padding(.top, 16)
                    .opacity(titleShown ? 1 : 0)
                    .offset(x: titleShown ? 0 : -12)
                }
                ZStack(alignment: .leading) {
                    Color.black
                    ChapterProgress(length: chapter.length, paused: paused, started: started, banked: banked)
                        .frame(height: 2)
                        .padding(.horizontal, 30)
                }
                .frame(height: 38)
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.6).delay(0.1)) { titleShown = true } }
    }
}

private struct ChapterProgress: View {
    let length: Double
    let paused: Bool
    let started: Date
    let banked: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { context in
            let elapsed = banked + (paused ? 0 : context.date.timeIntervalSince(started))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(DVDStyle.cream.opacity(0.15))
                    Capsule().fill(DVDStyle.amber)
                        .frame(width: proxy.size.width * min(1, max(0, elapsed / length)))
                }
            }
        }
    }
}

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

private struct Reveal: ViewModifier {
    let shown: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 18)
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.8, bounce: 0.15).delay(delay), value: shown)
    }
}

private struct DVDChapterContent: View {
    let chapter: Chapter
    let replay: YearReplay
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch chapter {
            case .hours: hours
            case .days: days
            case .months: months
            case .hour: hour
            case .lists: lists
            case .longest: longest
            case .together: together
            case .moods: moods
            case .type: DVDTypeReveal(replay: replay)
            }
        }
        .padding(.horizontal, 50)
        .padding(.top, 30)
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 1.8).delay(0.5)) { shown = true }
        }
    }

    private func reveal(_ step: Double) -> Reveal { Reveal(shown: shown, delay: 0.4 + step * 0.35) }

    private func caption(_ text: String) -> some View {
        Text(text.uppercased()).capsText(10).foregroundStyle(DVDStyle.amber)
    }

    private func line(_ text: String, size: CGFloat = 15) -> some View {
        Text(text)
            .font(.system(size: size))
            .foregroundStyle(DVDStyle.cream.opacity(0.8))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var hours: some View {
        VStack(spacing: 12) {
            caption("Running time").modifier(reveal(0))
            CountUp(value: shown ? Double(replay.totalSeconds) : 0) { $0.yearHoursString }
                .font(.system(size: 92, weight: .heavy).width(.condensed))
                .monospacedDigit()
                .foregroundStyle(DVDStyle.cream)
                .shadow(color: DVDStyle.amber.opacity(0.4), radius: 20)
            line("in \(replay.blockCount) \(replay.blockCount == 1 ? "block" : "blocks") across \(replay.daysFocused == 1 ? "one day" : "\(replay.daysFocused) days").")
                .modifier(reveal(1))
            VStack(spacing: 4) {
                ForEach(replay.comparisons, id: \.self) { text in
                    Text("= \(text)").font(DVDStyle.title(20)).foregroundStyle(DVDStyle.amber)
                }
            }
            .padding(.top, 8)
            .modifier(reveal(2.2))
            if let change = replay.changeOnLastYear {
                Text("\(change >= 0 ? "+" : "")\(Int((change * 100).rounded()))% on \(String(replay.year - 1))")
                    .font(DVDStyle.osdFont(13))
                    .foregroundStyle(DVDStyle.osd)
                    .padding(.top, 6)
                    .modifier(reveal(3.4))
            }
        }
    }

    private var days: some View {
        VStack(spacing: 14) {
            caption("You showed up on").modifier(reveal(0))
            CountUp(value: shown ? Double(replay.daysFocused) : 0) { "\($0) days" }
                .font(.system(size: 64, weight: .heavy).width(.condensed))
                .monospacedDigit()
            DotYear(replay: replay, progress: shown ? 1 : 0)
                .frame(width: 583, height: 74)
                .animation(reduceMotion ? nil : .easeInOut(duration: 2.4).delay(0.6), value: shown)
            if replay.longestStreak > 1, let end = replay.streakEnd {
                line("Longest run: \(replay.longestStreak) days in a row, ending \(end.formatted(.dateTime.day().month(.wide))).")
                    .modifier(reveal(3))
            } else {
                line("Next year: try two days in a row.").modifier(reveal(3))
            }
        }
    }

    private var months: some View {
        let most = max(1, replay.months.map(\.seconds).max() ?? 1)
        let best = replay.bestMonth?.month
        return VStack(spacing: 14) {
            if let bestMonth = replay.bestMonth {
                caption("Your biggest month").modifier(reveal(0))
                Text(bestMonth.month.formatted(.dateTime.month(.wide)))
                    .font(DVDStyle.title(54))
                    .foregroundStyle(DVDStyle.amber)
                    .modifier(reveal(0.6))
                line("\(bestMonth.seconds.focusDurationString) of focus.").modifier(reveal(1.2))
            }
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(Array(replay.months.enumerated()), id: \.offset) { i, month in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(month.month == best ? DVDStyle.amber : DVDStyle.cream.opacity(month.seconds > 0 ? 0.45 : 0.12))
                            .frame(width: 26, height: shown ? max(3, 130 * CGFloat(month.seconds) / CGFloat(most)) : 3)
                            .animation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.25).delay(0.8 + Double(i) * 0.06), value: shown)
                        Text(month.month.formatted(.dateTime.month(.narrow)))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(month.month == best ? DVDStyle.amber : DVDStyle.cream.opacity(0.6))
                    }
                    .help("\(month.month.formatted(.dateTime.month(.wide))): \(month.seconds.focusDurationString)")
                }
            }
            .frame(height: 150, alignment: .bottom)
        }
    }

    private var hour: some View {
        HStack(spacing: 40) {
            ClockRose(hours: replay.hours, peak: replay.peakHour, progress: shown ? 1 : 0)
                .frame(width: 230, height: 230)
                .animation(reduceMotion ? nil : .easeOut(duration: 1.8).delay(0.5), value: shown)
            VStack(alignment: .leading, spacing: 10) {
                caption("Your focus hour").modifier(reveal(0))
                Text(replay.peakHour?.hourString12 ?? "")
                    .font(.system(size: 72, weight: .heavy).width(.condensed))
                    .modifier(reveal(0.8))
                if let day = replay.bestWeekday {
                    Text("\(Calendar.current.weekdaySymbols[day - 1])s were your day.")
                        .font(DVDStyle.title(22))
                        .foregroundStyle(DVDStyle.amber)
                        .modifier(reveal(1.6))
                }
                Text(replay.rhythm)
                    .font(.system(size: 13))
                    .foregroundStyle(DVDStyle.cream.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 280, alignment: .leading)
                    .modifier(reveal(2.4))
            }
        }
    }

    /// Third, then second, then the big one.
    private var lists: some View {
        let ranked = Array(replay.topLists.enumerated())
        return VStack(spacing: 14) {
            caption("Your top lists").modifier(reveal(0))
            ForEach(ranked.reversed(), id: \.offset) { i, list in
                let first = i == 0
                HStack(alignment: .firstTextBaseline, spacing: 18) {
                    Text("\(i + 1)")
                        .font(.system(size: first ? 62 : 34, weight: .heavy).width(.condensed))
                        .foregroundStyle(first ? DVDStyle.amber : DVDStyle.cream.opacity(0.5))
                        .frame(width: 50, alignment: .trailing)
                    Text(list.name)
                        .font(first ? DVDStyle.title(44) : DVDStyle.title(26))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Spacer(minLength: 10)
                    Text(list.seconds.focusDurationString)
                        .font(DVDStyle.osdFont(first ? 16 : 13))
                        .foregroundStyle(DVDStyle.osd.opacity(0.9))
                }
                .frame(maxWidth: 520)
                .scaleEffect(shown || reduceMotion ? 1 : (first ? 1.3 : 0.9))
                .modifier(Reveal(shown: shown, delay: 0.6 + Double(ranked.count - 1 - i) * 1.1))
            }
            if replay.listCount > replay.topLists.count {
                line("Out of \(replay.listCount) lists.", size: 12).modifier(reveal(4))
            }
        }
    }

    private var longest: some View {
        VStack(spacing: 12) {
            if let block = replay.longestBlock {
                caption("Your longest single block").modifier(reveal(0))
                CountUp(value: shown ? Double(block.seconds) : 0) { $0.focusDurationString }
                    .font(.system(size: 88, weight: .heavy).width(.condensed))
                    .monospacedDigit()
                line("on \(block.start.formatted(.dateTime.weekday(.wide).day().month(.wide))), from \(block.start.formatted(date: .omitted, time: .shortened)).")
                    .modifier(reveal(1.2))
            }
            if let day = replay.bestDay {
                VStack(spacing: 4) {
                    Text("BIGGEST DAY").capsText(9).foregroundStyle(DVDStyle.amber)
                    Text("\(day.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))): \(day.seconds.focusDurationString)")
                        .font(DVDStyle.title(26))
                }
                .padding(.top, 18)
                .modifier(reveal(2.4))
            }
        }
    }

    private var together: some View {
        VStack(spacing: 12) {
            if let top = replay.buddies.first {
                caption("Your study buddy").modifier(reveal(0))
                Text(top.name)
                    .font(DVDStyle.title(68))
                    .foregroundStyle(DVDStyle.amber)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .modifier(reveal(0.7))
                line("\(top.seconds.focusDurationString) of focus together.", size: 17).modifier(reveal(1.4))
                if replay.buddies.count > 1 {
                    line("Also with \(ListFormatter.localizedString(byJoining: replay.buddies.dropFirst().map(\.name))).", size: 13)
                        .modifier(reveal(2.2))
                }
            }
        }
    }

    private var moods: some View {
        let average = replay.moodAverage ?? 4
        return HStack(spacing: 40) {
            MoodBloom(valence: (average - 1) / 6)
                .frame(width: 170, height: 170)
                .modifier(reveal(0.5))
            VStack(alignment: .leading, spacing: 10) {
                caption("How it felt").modifier(reveal(0))
                Text(MoodColor.tone(average))
                    .font(DVDStyle.title(40))
                    .foregroundStyle(DVDStyle.amber)
                    .modifier(reveal(0.8))
                Text("Pleasant \(Int((replay.moodMix.pleasant * 100).rounded()))%  ·  Unpleasant \(Int((replay.moodMix.unpleasant * 100).rounded()))%")
                    .font(DVDStyle.osdFont(12))
                    .foregroundStyle(DVDStyle.osd.opacity(0.9))
                    .modifier(reveal(1.4))
                if !replay.topFeelings.isEmpty {
                    Text("Words you picked most: \(ListFormatter.localizedString(byJoining: replay.topFeelings)).")
                        .font(.system(size: 13))
                        .foregroundStyle(DVDStyle.cream.opacity(0.75))
                        .modifier(reveal(2))
                }
                if let month = replay.brightestMonth {
                    Text("\(month.formatted(.dateTime.month(.wide))) felt best.")
                        .font(.system(size: 13))
                        .foregroundStyle(DVDStyle.cream.opacity(0.75))
                        .modifier(reveal(2.6))
                }
            }
            .frame(maxWidth: 300, alignment: .leading)
        }
    }
}

/// The year's days as dots, a column per week. Lit days fill in from January on.
private struct DotYear: View, @preconcurrency Animatable {
    let replay: YearReplay
    var progress: Double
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
            for d in 0..<days {
                let cell = d + offset
                let rect = CGRect(x: CGFloat(cell / 7) * 11, y: CGFloat(cell % 7) * 11, width: 8, height: 8)
                guard let date = calendar.date(byAdding: .day, value: d, to: replay.start) else { continue }
                let on = d < lit && replay.focusedDays.contains(date)
                let future = date >= replay.end
                let color: Color = on ? DVDStyle.amber : DVDStyle.cream.opacity(future ? 0.04 : 0.13)
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }
        }
        .accessibilityLabel("\(replay.daysFocused) days with focus")
    }
}

/// Twenty-four bars around a dial, one per hour, the longest at the year's focus hour.
private struct ClockRose: View, @preconcurrency Animatable {
    let hours: [Int]
    let peak: Int?
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let inner = size.width * 0.18, outer = size.width * 0.5
            let most = Double(max(1, hours.max() ?? 1))
            context.stroke(Path(ellipseIn: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2)),
                           with: .color(DVDStyle.cream.opacity(0.2)), lineWidth: 1)
            for h in 0..<24 {
                let angle = Double(h) / 24 * 2 * .pi - .pi / 2
                let share = Double(hours[h]) / most
                let length = (outer - inner) * max(0.03, share) * progress
                var path = Path()
                path.move(to: CGPoint(x: center.x + cos(angle) * (inner + 4), y: center.y + sin(angle) * (inner + 4)))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * (inner + 4 + length), y: center.y + sin(angle) * (inner + 4 + length)))
                context.stroke(path, with: .color(h == peak ? DVDStyle.amber : DVDStyle.cream.opacity(0.4)),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
            for (h, label) in [(0, "12a"), (6, "6a"), (12, "12p"), (18, "6p")] {
                let angle = Double(h) / 24 * 2 * .pi - .pi / 2
                let r = inner - 13
                context.draw(Text(label).font(.system(size: 9, weight: .semibold)).foregroundStyle(DVDStyle.cream.opacity(0.5)),
                             at: CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r))
            }
        }
        .accessibilityLabel("Focus by hour of the day")
    }
}

/// The finale: a card turns over to show the year's focus type.
private struct DVDTypeReveal: View {
    let replay: YearReplay
    @State private var flipped = false
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let type = replay.focusType
        VStack(spacing: 18) {
            Text("YOUR FOCUS TYPE").capsText(10).foregroundStyle(DVDStyle.amber)
            ZStack {
                back.opacity(flipped ? 0 : 1)
                front(type).opacity(flipped ? 1 : 0).rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            }
            .frame(width: 400, height: 210)
            .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            HStack(spacing: 12) {
                ForEach(traits, id: \.0) { name, value in
                    VStack(spacing: 2) {
                        Text(value).font(.system(size: 20, weight: .heavy).width(.condensed)).monospacedDigit()
                        Text(name.uppercased()).capsText(7.5).foregroundStyle(DVDStyle.cream.opacity(0.6))
                    }
                    .frame(width: 120)
                }
            }
            .opacity(shown ? 1 : 0)
            .animation(.easeOut(duration: 0.6), value: shown)
        }
        .padding(.top, 10)
        .task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0.3 : 1.6))
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 1.1, bounce: 0.25)) { flipped = true }
            try? await Task.sleep(for: .seconds(0.9))
            shown = true
        }
    }

    private var traits: [(String, String)] {
        var list: [(String, String)] = [("Average block", replay.averageBlock.focusDurationString)]
        if let hour = replay.peakHour { list.append(("Focus hour", hour.hourString12)) }
        if let rate = replay.finishRate { list.append(("Ran to the bell", "\(Int((rate * 100).rounded()))%")) }
        else { list.append(("Days", "\(replay.daysFocused)")) }
        return list
    }

    private var back: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(LinearGradient(colors: [DVDStyle.wine, Color(hex: "2A0F14")], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DVDStyle.amber.opacity(0.6), lineWidth: 1.5) }
            .overlay { Text("?").font(DVDStyle.title(96)).foregroundStyle(DVDStyle.amber) }
    }

    private func front(_ type: YearReplay.FocusType) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(LinearGradient(colors: [DVDStyle.amber, Color(hex: "C27A2E")], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: type.symbol).font(.system(size: 30, weight: .semibold))
                    Text(type.title).font(DVDStyle.title(42))
                    Text(type.line).font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(DVDStyle.black)
            }
            .shadow(color: DVDStyle.amber.opacity(0.5), radius: 24)
    }
}

// MARK: - Special features

private struct DVDQuiz: View {
    let replay: YearReplay
    let onDone: () -> Void
    let sound: (YearDVDAudio.Effect) -> Void
    @State private var picked: Int?
    @State private var selection = 0
    @FocusState private var focused: Bool

    var body: some View {
        let guesses = replay.hourGuesses ?? []
        let answer = replay.totalSeconds / 3600
        ZStack {
            DVDMotion(colors: [DVDStyle.plum, DVDStyle.wine, DVDStyle.teal])
            VStack(spacing: 22) {
                Text("Guess the Running Time").font(DVDStyle.title(40)).foregroundStyle(DVDStyle.amber)
                Text("How many hours of focus are on this disc?")
                    .font(.system(size: 15))
                    .foregroundStyle(DVDStyle.cream.opacity(0.8))
                HStack(spacing: 18) {
                    ForEach(Array(guesses.enumerated()), id: \.offset) { i, guess in
                        option(letter: ["A", "B", "C"][i], guess: guess, answer: answer, index: i)
                    }
                }
                Group {
                    if let picked {
                        Text(guesses[picked] == answer ? "Correct. \(answer) hours." : "Not quite. It runs \(answer) hours.")
                            .font(DVDStyle.osdFont(16))
                            .foregroundStyle(guesses[picked] == answer ? DVDStyle.osd : DVDStyle.rose)
                    } else {
                        Text(" ").font(DVDStyle.osdFont(16))
                    }
                }
                .frame(height: 22)
                DVDMenuItem(text: "Back", selected: picked != nil, size: 12)
                    .onTapGesture(perform: onDone)
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(phases: .down) { press in
            switch press.key {
            case .leftArrow: selection = max(0, selection - 1); sound(.move)
            case .rightArrow: selection = min(guesses.count - 1, selection + 1); sound(.move)
            case .return, .space:
                if picked == nil { pick(selection, guesses: guesses, answer: answer) } else { onDone() }
            case .escape: onDone()
            default: return .ignored
            }
            return .handled
        }
    }

    private func option(letter: String, guess: Int, answer: Int, index: Int) -> some View {
        let isRight = guess == answer
        let border: Color = picked == nil ? (selection == index ? DVDStyle.amber : DVDStyle.cream.opacity(0.25))
            : isRight ? DVDStyle.osd : (picked == index ? DVDStyle.rose : DVDStyle.cream.opacity(0.15))
        return VStack(spacing: 4) {
            Text(letter).capsText(10).foregroundStyle(DVDStyle.amber)
            Text("\(guess)").font(.system(size: 44, weight: .heavy).width(.condensed)).monospacedDigit()
            Text("HOURS").capsText(8).foregroundStyle(DVDStyle.cream.opacity(0.6))
        }
        .frame(width: 140, height: 130)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).stroke(border, lineWidth: 2) }
        .scaleEffect(picked != nil && isRight ? 1.08 : 1)
        .opacity(picked != nil && !isRight && picked != index ? 0.45 : 1)
        .animation(.spring(duration: 0.4, bounce: 0.4), value: picked)
        .contentShape(Rectangle())
        .onHover { if $0, picked == nil, selection != index { selection = index; sound(.move) } }
        .onTapGesture { if picked == nil { pick(index, guesses: [guess], answer: answer, guessValue: guess) } }
    }

    private func pick(_ index: Int, guesses: [Int], answer: Int, guessValue: Int? = nil) {
        picked = index
        let value = guessValue ?? guesses[index]
        sound(value == answer ? .select : .move)
        NSHapticFeedbackManager.defaultPerformer.perform(value == answer ? .levelChange : .generic, performanceTime: .now)
    }
}

private struct DVDDeletedScenes: View {
    let replay: YearReplay
    let onDone: () -> Void

    var body: some View {
        ZStack {
            DVDMotion(colors: [DVDStyle.wine, DVDStyle.black, DVDStyle.plum])
            VStack(spacing: 18) {
                Text("Deleted Scenes").font(DVDStyle.title(44)).foregroundStyle(DVDStyle.amber)
                if replay.endedEarlyCount > 0 {
                    Text("\(replay.endedEarlyCount)")
                        .font(.system(size: 96, weight: .heavy).width(.condensed))
                    Text("\(replay.endedEarlyCount == 1 ? "block was" : "blocks were") cut short this year, \(replay.endedEarlySeconds.focusDurationString) in all. They still count.")
                        .font(.system(size: 15))
                        .foregroundStyle(DVDStyle.cream.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                } else {
                    Text("None. Every block ran to the bell.")
                        .font(.system(size: 17))
                        .foregroundStyle(DVDStyle.cream.opacity(0.85))
                }
                DVDMenuItem(text: "Back", selected: true, size: 12)
                    .padding(.top, 14)
                    .onTapGesture(perform: onDone)
            }
        }
    }
}

private struct DVDCredits: View {
    let replay: YearReplay
    let onDone: () -> Void
    @State private var rolled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var entries: [(String, String)] {
        var list: [(String, String)] = [("Starring", "You")]
        if !replay.topLists.isEmpty { list.append(("Featuring", replay.topLists.map(\.name).joined(separator: "\n"))) }
        if !replay.buddies.isEmpty { list.append(("With", replay.buddies.map(\.name).joined(separator: "\n"))) }
        list.append(("Focus type", replay.focusType.title))
        list.append(("Filmed on", replay.daysFocused == 1 ? "One day" : "\(replay.daysFocused) days"))
        list.append(("Running time", replay.totalSeconds.yearHoursString))
        if let block = replay.longestBlock { list.append(("Longest take", block.seconds.focusDurationString)) }
        if let month = replay.bestMonth { list.append(("Best month", month.month.formatted(.dateTime.month(.wide)))) }
        list.append(("Music", "The Pomofocus House Band"))
        return list
    }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 34) {
                Text("Your \(String(replay.year)) in Focus").font(DVDStyle.title(40)).foregroundStyle(DVDStyle.amber)
                ForEach(entries, id: \.0) { role, name in
                    VStack(spacing: 6) {
                        Text(role.uppercased()).capsText(9).foregroundStyle(DVDStyle.cream.opacity(0.55))
                        Text(name).font(DVDStyle.title(24)).multilineTextAlignment(.center)
                    }
                }
                Text("Breaks were taken during the making of this year.")
                    .font(.system(size: 12))
                    .foregroundStyle(DVDStyle.cream.opacity(0.55))
                    .padding(.top, 20)
                Text("Thanks for watching.").font(DVDStyle.title(28)).foregroundStyle(DVDStyle.amber)
            }
            .frame(width: proxy.size.width)
            .fixedSize(horizontal: false, vertical: true)
            .offset(y: rolled ? -CGFloat(entries.count) * 90 - 260 : proxy.size.height)
            .task {
                let duration = reduceMotion ? 0.01 : 4 + Double(entries.count) * 2.2
                withAnimation(.linear(duration: duration)) { rolled = true }
                try? await Task.sleep(for: .seconds(duration + (reduceMotion ? 8 : 1.5)))
                guard !Task.isCancelled else { return }
                onDone()
            }
        }
        .background(DVDStyle.black)
    }
}

// MARK: - The cover

private struct DVDCoverScreen: View {
    let replay: YearReplay
    let finished: Bool
    let onDone: () -> Void
    @State private var copied = false

    var body: some View {
        ZStack {
            DVDMotion(colors: [DVDStyle.wine, DVDStyle.plum, Color(hex: "7A4A18")])
            HStack(spacing: 40) {
                DVDCase(replay: replay, finished: finished)
                    .frame(width: 270, height: 390)
                    .rotation3DEffect(.degrees(-12), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                    .shadow(color: .black.opacity(0.7), radius: 24, x: 10, y: 14)
                VStack(alignment: .leading, spacing: 16) {
                    Text("The Cover").font(DVDStyle.title(40)).foregroundStyle(DVDStyle.amber)
                    Text("Your year as a DVD case, to save or share. Only numbers and your focus type go on it. List names, friends and moods stay on this Mac.")
                        .font(.system(size: 13))
                        .foregroundStyle(DVDStyle.cream.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 260, alignment: .leading)
                    DVDMenuItem(text: "Save Image…", selected: true, size: 12).onTapGesture { save() }
                    DVDMenuItem(text: copied ? "Copied" : "Copy", selected: false, size: 12).onTapGesture { copy() }
                    DVDMenuItem(text: "Back", selected: false, size: 12).onTapGesture(perform: onDone)
                }
            }
        }
    }

    @MainActor private func render() -> NSImage? {
        let renderer = ImageRenderer(content: DVDCover(replay: replay, finished: finished).frame(width: 360, height: 510))
        renderer.scale = 3   // 1080 by 1530, the shape of a DVD sleeve
        return renderer.nsImage
    }

    @MainActor private func save() {
        guard let image = render(), let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "My \(String(replay.year)) in focus.png"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? png.write(to: url)
        }
    }

    @MainActor private func copy() {
        guard let image = render() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        copied = true
    }
}

/// The cover in its plastic case, for the preview.
private struct DVDCase: View {
    let replay: YearReplay
    let finished: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6).fill(Color(hex: "121212"))
            DVDCover(replay: replay, finished: finished)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .padding(.vertical, 6)
                .padding(.leading, 14)
                .padding(.trailing, 6)
            Rectangle().fill(LinearGradient(colors: [.white.opacity(0.18), .clear, .white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1).padding(.leading, 9)
        }
    }
}

/// The shareable cover, drawn at 360 by 510 points. Numbers and the focus type only.
struct DVDCover: View {
    let replay: YearReplay
    let finished: Bool

    var body: some View {
        GeometryReader { proxy in
            let s = proxy.size.width / 360
            ZStack {
                DVDStyle.black
                RadialGradient(colors: [DVDStyle.wine, .clear], center: UnitPoint(x: 0.2, y: 0.2), startRadius: 0, endRadius: 320 * s)
                RadialGradient(colors: [Color(hex: "7A4A18").opacity(0.9), .clear], center: UnitPoint(x: 0.9, y: 0.75), startRadius: 0, endRadius: 280 * s)
                DVDDisc(year: replay.year)
                    .frame(width: 240 * s)
                    .offset(x: 140 * s, y: 60 * s)
                    .opacity(0.85)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("POMOFOCUS PRESENTS").font(DVDStyle.caps(8 * s)).tracking(1.5 * s)
                        Spacer()
                        Text("DVD").font(.system(size: 10 * s, weight: .black).italic())
                            .padding(.horizontal, 5 * s).padding(.vertical, 1 * s)
                            .overlay { RoundedRectangle(cornerRadius: 2 * s).stroke(lineWidth: 1 * s) }
                    }
                    .foregroundStyle(DVDStyle.cream.opacity(0.75))
                    Text("\(String(replay.year))").font(DVDStyle.title(64 * s)).foregroundStyle(DVDStyle.amber).padding(.top, 26 * s)
                    Text(finished ? "in Focus" : "so Far").font(DVDStyle.title(40 * s)).foregroundStyle(DVDStyle.cream).offset(x: 34 * s, y: -10 * s)
                    Text(replay.focusType.title.uppercased())
                        .font(DVDStyle.caps(10 * s, .bold)).tracking(2 * s)
                        .foregroundStyle(DVDStyle.amber)
                        .padding(.top, 10 * s)
                    Text(replay.totalSeconds.yearHoursString)
                        .font(.system(size: 50 * s, weight: .heavy).width(.condensed))
                        .foregroundStyle(DVDStyle.cream)
                        .padding(.top, 14 * s)
                    Text("OF FOCUS").font(DVDStyle.caps(8 * s)).tracking(1.5 * s).foregroundStyle(DVDStyle.cream.opacity(0.65))
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom) {
                        Text(billing)
                            .font(.system(size: 7 * s, weight: .medium).width(.condensed))
                            .foregroundStyle(DVDStyle.cream.opacity(0.7))
                            .lineSpacing(1.5 * s)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 10 * s)
                        VStack(spacing: 0) {
                            Text("F").font(.system(size: 18 * s, weight: .black))
                            Text("FOCUS").font(.system(size: 5 * s, weight: .bold))
                        }
                        .foregroundStyle(DVDStyle.cream)
                        .frame(width: 34 * s, height: 36 * s)
                        .overlay { Rectangle().stroke(DVDStyle.cream, lineWidth: 1.2 * s) }
                    }
                }
                .padding(24 * s)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var billing: String {
        var parts = ["STARRING YOU", "\(replay.blockCount) BLOCKS", "\(replay.daysFocused) DAYS"]
        if replay.longestStreak > 1 { parts.append("LONGEST RUN \(replay.longestStreak) DAYS") }
        if let month = replay.bestMonth { parts.append("BEST MONTH \(month.month.formatted(.dateTime.month(.wide)).uppercased())") }
        if let hour = replay.peakHour { parts.append("FOCUS HOUR \(hour.hourString12)") }
        parts.append("MUSIC BY THE POMOFOCUS HOUSE BAND")
        return parts.joined(separator: "  ·  ")
    }
}
