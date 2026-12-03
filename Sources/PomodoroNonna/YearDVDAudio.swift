import AVFoundation
import Foundation

/// The sound of the year's disc: a slow late-night loop for the menu, plus the tray and the
/// disc spinning up. Everything is drawn once into buffers when the disc opens, so playing
/// costs next to nothing, and the engine stops when the disc is ejected.
@MainActor
final class YearDVDAudio {
    enum Effect: CaseIterable { case trayOpen, trayClose, spinUp, move, select }

    private let engine = AVAudioEngine()
    private let music = AVAudioPlayerNode()
    private let effects = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    private var loop: AVAudioPCMBuffer?
    private var sounds: [Effect: AVAudioPCMBuffer] = [:]
    private var fade: Task<Void, Never>?
    private(set) var musicPlaying = false
    var musicOn = true { didSet { musicOn ? startMusic() : stopMusic() } }
    var effectsOn = true

    init() {
        engine.attach(music)
        engine.attach(effects)
        engine.connect(music, to: engine.mainMixerNode, format: format)
        engine.connect(effects, to: engine.mainMixerNode, format: format)
        music.volume = 0
        effects.volume = 0.55
        let format = format
        Task.detached(priority: .userInitiated) {
            let loop = YearDVDSynth.musicLoop(format: format)
            let sounds = Dictionary(uniqueKeysWithValues: Effect.allCases.compactMap { effect in YearDVDSynth.effect(effect, format: format).map { (effect, $0) } })
            await MainActor.run { [weak self] in
                self?.loop = loop
                self?.sounds = sounds
                if self?.wantsMusic == true { self?.startMusic() }
            }
        }
    }

    private var wantsMusic = false

    private func ensureRunning() -> Bool {
        if engine.isRunning { return true }
        do { try engine.start(); return true } catch { return false }
    }

    func play(_ effect: Effect) {
        guard effectsOn, let buffer = sounds[effect], ensureRunning() else { return }
        effects.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !effects.isPlaying { effects.play() }
    }

    /// Starts the menu music with a slow fade in. Waits for the loop if it's still being made.
    func startMusic() {
        wantsMusic = true
        guard musicOn, !musicPlaying, let loop, ensureRunning() else { return }
        music.scheduleBuffer(loop, at: nil, options: .loops)
        music.play()
        musicPlaying = true
        ramp(to: 0.5, over: 2.5)
    }

    func stopMusic(over seconds: Double = 0.8) {
        wantsMusic = false
        guard musicPlaying else { return }
        ramp(to: 0, over: seconds) { [weak self] in
            self?.music.stop()
            self?.musicPlaying = false
        }
    }

    /// Lowers the music under the chapters and brings it back for the menu.
    func duck(_ ducked: Bool) {
        guard musicPlaying else { return }
        ramp(to: ducked ? 0.28 : 0.5, over: 0.8)
    }

    /// Everything off, the engine included.
    func shutDown() {
        fade?.cancel()
        music.stop()
        effects.stop()
        engine.stop()
        musicPlaying = false
        wantsMusic = false
    }

    private func ramp(to target: Float, over seconds: Double, then done: (@MainActor () -> Void)? = nil) {
        fade?.cancel()
        let start = music.volume
        let began = Date()
        fade = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let t = min(1, Date().timeIntervalSince(began) / max(0.01, seconds))
                self.music.volume = start + (target - start) * Float(t)
                if t >= 1 { done?(); return }
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }
}

/// Plain sample math for the music and the effects. Original material: a four-chord
/// electric piano progression with bass, brushes and a soft lead.
enum YearDVDSynth {
    static let rate = 44_100.0
    static let tempo = 72.0
    static var beat: Double { 60 / tempo }
    static var bar: Double { beat * 4 }

    private static func freq(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }

    /// Chords as MIDI notes, one bar each: Dbmaj9, Cm7, Bbm9, Ebm9 to Ab13.
    private static let chords: [[Double]] = [
        [49, 56, 60, 63, 65],
        [48, 55, 58, 63, 67],
        [46, 53, 56, 60, 61],
        [51, 58, 61, 65, 66],
    ]
    private static let roots: [Double] = [37, 36, 34, 39]
    /// The lead: (bar, beat, length in beats, note).
    private static let lead: [(Int, Double, Double, Double)] = [
        (0, 1.5, 1, 72), (0, 2.5, 0.5, 75), (0, 3, 1.5, 77),
        (1, 2, 0.5, 75), (1, 2.5, 2, 72),
        (2, 1.5, 0.5, 68), (2, 2, 0.5, 70), (2, 2.5, 1.5, 72),
        (3, 1, 1, 70), (3, 2, 2.5, 68),
    ]

    static func musicLoop(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let loopSeconds = bar * Double(chords.count)
        let loopFrames = Int(loopSeconds * rate)
        // Two passes, keeping the second, so the echo from the end carries into the start.
        let total = loopFrames * 2
        var left = [Float](repeating: 0, count: total)
        var right = [Float](repeating: 0, count: total)

        func add(_ start: Double, _ length: Double, pan: Float, _ voice: (Double) -> Double) {
            let first = Int(start * rate)
            let count = Int(length * rate)
            for i in 0..<count {
                let index = first + i
                guard index < total else { break }
                let v = Float(voice(Double(i) / rate))
                left[index] += v * (1 - pan) * 0.5 + v * 0.25
                right[index] += v * (1 + pan) * 0.5 + v * 0.25
            }
        }

        for pass in 0..<2 {
            let offset = Double(pass) * loopSeconds
            for (barIndex, chord) in chords.enumerated() {
                let barStart = offset + Double(barIndex) * bar
                // Electric piano: a held chord on 1, pushed again on the and of 3.
                for (hit, at) in [(0, 0.0), (1, 2.5)] {
                    for (n, note) in chord.enumerated() {
                        let f = freq(note)
                        let gain = (hit == 0 ? 0.075 : 0.045) * (n == 0 ? 0.8 : 1)
                        let pan = Float(n) / Float(chord.count) * 0.8 - 0.4
                        let length = hit == 0 ? bar * 0.7 : bar * 0.4
                        add(barStart + at * beat + Double(n) * 0.012, length + 0.6, pan: pan) { t in
                            let env = min(1, t / 0.006) * exp(-t * 1.6) * (t > length ? exp(-(t - length) * 9) : 1)
                            let tine = sin(2 * .pi * f * 7 * t) * exp(-t * 14) * 0.25
                            let tremolo = 1 + 0.18 * sin(2 * .pi * 4.5 * t)
                            return gain * env * tremolo * (sin(2 * .pi * f * t) + 0.3 * sin(4 * .pi * f * t) + tine)
                        }
                    }
                }
                // Bass on 1 and the and of 2.
                for (at, length) in [(0.0, 1.4), (1.5, 2.2)] {
                    let f = freq(roots[barIndex])
                    add(barStart + at * beat, length * beat + 0.2, pan: 0) { t in
                        let env = min(1, t / 0.01) * exp(-t * 1.1) * (t > length * beat ? exp(-(t - length * beat) * 12) : 1)
                        return 0.16 * env * (sin(2 * .pi * f * t) + 0.25 * sin(4 * .pi * f * t))
                    }
                }
                // Soft kick on 1 and 3, brushes on every eighth, a little louder on 2 and 4.
                for k in [0.0, 2.0] {
                    add(barStart + k * beat, 0.35, pan: 0) { t in
                        0.18 * exp(-t * 16) * sin(2 * .pi * (48 + 60 * exp(-t * 30)) * t)
                    }
                }
                var seed: UInt32 = UInt32(barIndex * 977 + pass * 13 + 1)
                for eighth in 0..<8 {
                    let loud = eighth == 2 || eighth == 6
                    var low: Double = 0
                    add(barStart + Double(eighth) * beat / 2, loud ? 0.22 : 0.09, pan: 0.25) { t in
                        seed = seed &* 1_664_525 &+ 1_013_904_223
                        let white = Double(seed >> 9) / Double(1 << 23) * 2 - 1
                        low += (white - low) * 0.35
                        let hiss = white - low
                        return (loud ? 0.05 : 0.022) * hiss * exp(-t * (loud ? 14 : 30))
                    }
                }
            }
            // The lead: a breathy sine with slow vibrato.
            for (barIndex, at, beats, note) in lead {
                let f = freq(note)
                let length = beats * beat
                add(offset + Double(barIndex) * bar + at * beat, length + 0.3, pan: -0.2) { t in
                    let env = min(1, t / 0.08) * (t > length ? exp(-(t - length) * 10) : 1)
                    let vibrato = 1 + 0.004 * sin(2 * .pi * 5.2 * t) * min(1, t / 0.4)
                    let phase = 2 * .pi * f * vibrato * t
                    return 0.055 * env * (sin(phase) + 0.18 * sin(2 * phase) + 0.08 * sin(3 * phase))
                }
            }
        }

        // A soft room: a few feedback echoes, a little different left and right.
        func room(_ samples: inout [Float], delays: [Int]) {
            var out = samples
            for (n, delay) in delays.enumerated() {
                let gain: Float = 0.32 - Float(n) * 0.05
                var buffer = [Float](repeating: 0, count: delay)
                var position = 0
                var smooth: Float = 0
                for i in 0..<samples.count {
                    let delayed = buffer[position]
                    smooth += (delayed - smooth) * 0.4
                    buffer[position] = samples[i] + smooth * gain * 1.6
                    out[i] += smooth * gain
                    position = (position + 1) % delay
                }
            }
            samples = out
        }
        room(&left, delays: [1557, 2617, 3491, 4211])
        room(&right, delays: [1617, 2557, 3557, 4111])

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(loopFrames)),
              let channels = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(loopFrames)
        var peak: Float = 0.001
        for i in loopFrames..<total { peak = max(peak, abs(left[i]), abs(right[i])) }
        let scale = 0.8 / peak
        for i in 0..<loopFrames {
            channels[0][i] = left[loopFrames + i] * scale
            channels[1][i] = right[loopFrames + i] * scale
        }
        return buffer
    }

    static func effect(_ effect: YearDVDAudio.Effect, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let length: Double
        switch effect {
        case .trayOpen, .trayClose: length = 0.9
        case .spinUp: length = 1.8
        case .move: length = 0.07
        case .select: length = 0.22
        }
        let frames = Int(length * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let channels = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(frames)
        var seed: UInt32 = 7
        var low: Double = 0
        var phase: Double = 0
        for i in 0..<frames {
            let t = Double(i) / rate
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let white = Double(seed >> 9) / Double(1 << 23) * 2 - 1
            var v: Double
            switch effect {
            case .trayOpen, .trayClose:
                // A small motor whirr, then the clunk at the end of travel.
                low += (white - low) * 0.06
                let motorF = 110 + 30 * sin(t * 9)
                phase += 2 * .pi * motorF / rate
                let motor = (0.5 * sin(phase) + 0.5 * low) * (t < 0.7 ? min(1, t / 0.05) : 0) * 0.18
                let clunkAt = 0.7
                let clunk = t >= clunkAt ? exp(-(t - clunkAt) * 40) * (sin(2 * .pi * 70 * (t - clunkAt)) + 0.6 * white) * 0.5 : 0
                v = motor + clunk
            case .spinUp:
                // A rising whine with a little air.
                let progress = t / length
                let f = 140 + 900 * progress * progress
                phase += 2 * .pi * f / rate
                low += (white - low) * 0.1
                let env = min(1, t / 0.2) * (1 - pow(progress, 3))
                v = env * (0.08 * sin(phase) + 0.05 * low)
            case .move:
                phase += 2 * .pi * 1320 / rate
                v = 0.22 * sin(phase) * exp(-t * 70)
            case .select:
                let f = t < 0.08 ? 880.0 : 1320.0
                phase += 2 * .pi * f / rate
                v = 0.2 * sin(phase) * exp(-(t.truncatingRemainder(dividingBy: 0.08)) * 30) * (t < 0.2 ? 1 : 0)
            }
            channels[0][i] = Float(v)
            channels[1][i] = Float(v)
        }
        return buffer
    }
}
