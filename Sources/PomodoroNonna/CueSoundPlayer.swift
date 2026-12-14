import AVFoundation
import Foundation

/// Timer cues as a small bell "ding", or a chime from a pack, generated locally like the
/// ambient soundscapes. Every cue uses the same voice, so they sound like one family. Pitch,
/// count, and level tell them apart.
@MainActor
final class CueSoundPlayer {
    enum Cue: Hashable {
        case start
        case pause
        case resume
        case complete
        case presence
        case overtimeReminder
    }

    private var players: [AVAudioPlayer] = []
    private var cache: [Cue: Data] = [:]
    /// A chime's `PackItem` id, or empty for the bell.
    private var voice = ""

    func play(_ cue: Cue, voice: String = "") {
        if voice != self.voice { self.voice = voice; cache = [:] }
        let data = cache[cue] ?? Self.waveData(samples: Self.samples(for: cue, voice: voice))
        cache[cue] = data
        play(data, volume: Self.volume(for: cue))
    }

    /// A pack tearing open: a short rush of noise that thins out.
    func playTear() {
        var random = SystemRandomNumberGenerator()
        var low = 0.0
        let count = Int(0.34 * Double(Self.sampleRate))
        let samples = (0..<count).map { index -> Int16 in
            let time = Double(index) / Double(Self.sampleRate)
            let noise = Double.random(in: -1...1, using: &random)
            low += (noise - low) * 0.35
            let crackle = 0.55 + 0.45 * sin(2 * .pi * 46 * time + 3 * sin(2 * .pi * 17 * time))
            return Int16((noise - low) * crackle * min(1, time / 0.01) * exp(-time / 0.11) * 0.7 * Double(Int16.max))
        }
        play(Self.waveData(samples: samples), volume: 0.4)
    }

    private func play(_ data: Data, volume: Float) {
        players.removeAll { !$0.isPlaying }
        guard let player = try? AVAudioPlayer(data: data) else { return }
        player.volume = volume
        player.prepareToPlay()
        player.play()
        players.append(player)
    }

    // MARK: - Voicing

    private struct Strike {
        let frequency: Double
        let offset: Double
        let level: Double
        let decay: Double
    }

    private static func strikes(for cue: Cue) -> [Strike] {
        switch cue {
        case .start, .resume:
            [Strike(frequency: 1_174.66, offset: 0, level: 0.9, decay: 0.42)]
        case .pause:
            [Strike(frequency: 880, offset: 0, level: 0.8, decay: 0.26)]
        case .complete:
            [
                Strike(frequency: 1_174.66, offset: 0, level: 0.9, decay: 0.5),
                Strike(frequency: 1_567.98, offset: 0.24, level: 0.9, decay: 0.75)
            ]
        case .presence:
            [Strike(frequency: 1_567.98, offset: 0, level: 0.7, decay: 0.34)]
        case .overtimeReminder:
            [Strike(frequency: 1_174.66, offset: 0, level: 0.85, decay: 0.38)]
        }
    }

    private static func volume(for cue: Cue) -> Float {
        switch cue {
        case .complete: 0.62
        case .start, .overtimeReminder: 0.5
        case .resume, .pause: 0.4
        case .presence: 0.3
        }
    }

    // MARK: - Synthesis

    private static let sampleRate = 44_100

    /// A struck bell: a clear fundamental plus two inharmonic partials that fade faster,
    /// which is what makes it read as "ding" rather than a beep.
    private static func render(_ strikes: [Strike]) -> [Int16] {
        let tail = strikes.map { $0.offset + $0.decay * 6 }.max() ?? 1
        let count = Int(tail * Double(sampleRate))
        var buffer = [Double](repeating: 0, count: count)

        for strike in strikes {
            let first = Int(strike.offset * Double(sampleRate))
            guard first < count else { continue }
            for index in first..<count {
                let time = Double(index - first) / Double(sampleRate)
                let attack = min(1, time / 0.002)
                let body = sin(2 * .pi * strike.frequency * time) * exp(-time / strike.decay)
                let shimmer = sin(2 * .pi * strike.frequency * 2.76 * time) * exp(-time / (strike.decay * 0.45)) * 0.32
                let sparkle = sin(2 * .pi * strike.frequency * 5.4 * time) * exp(-time / (strike.decay * 0.2)) * 0.14
                buffer[index] += (body + shimmer + sparkle) * attack * strike.level * 0.6
            }
        }

        return buffer.map { sample in
            Int16(max(-1, min(1, tanh(sample))) * Double(Int16.max))
        }
    }

    static func samples(for cue: Cue, voice: String) -> [Int16] {
        let strikes = strikes(for: cue)
        return Voice.all[voice].map { render(strikes, $0) } ?? render(strikes)
    }

    /// A chime from a pack, as the overtones that make it up.
    private struct Voice {
        /// Pitch beside the bell's, and how long it rings beside it.
        var pitch: Double
        var ring: Double
        var attack = 0.002
        /// Overtones: pitch, level, and how long each lasts beside the first.
        var partials: [(ratio: Double, level: Double, length: Double)]
        /// How far each note starts below its pitch, and how fast it gets there.
        var rise: (amount: Double, time: Double) = (0, 1)
        /// Squares the wave off, for the arcade.
        var square = false
        /// Plays each note as two, the second this much higher.
        var skip: Double?

        static let all: [String: Voice] = [
            "chime.woodblock": Voice(pitch: 0.62, ring: 0.11, attack: 0.0006, partials: [(1, 1, 1), (2.42, 0.55, 0.5), (4.1, 0.2, 0.3)]),
            "chime.marimba": Voice(pitch: 0.5, ring: 0.62, partials: [(1, 1, 1), (3.93, 0.34, 0.22), (9.2, 0.1, 0.08)]),
            "chime.glass": Voice(pitch: 1.34, ring: 1.15, attack: 0.001, partials: [(1, 1, 1), (2.32, 0.42, 0.6), (4.25, 0.24, 0.35), (6.63, 0.1, 0.2)]),
            "chime.droplet": Voice(pitch: 0.95, ring: 0.2, partials: [(1, 1, 1), (2, 0.12, 0.6)], rise: (0.55, 0.035)),
            "chime.musicbox": Voice(pitch: 2, ring: 0.85, attack: 0.001, partials: [(1, 1, 1), (2, 0.3, 0.5), (3.01, 0.22, 0.25), (5.2, 0.12, 0.1)]),
            "chime.arcade": Voice(pitch: 0.5, ring: 0.22, partials: [(1, 1, 1)], square: true, skip: 1.5),
            "chime.bowl": Voice(pitch: 0.25, ring: 3.4, attack: 0.035, partials: [(1, 1, 1), (1.004, 0.8, 1), (2.71, 0.5, 0.6), (2.722, 0.4, 0.6), (5.1, 0.16, 0.3)]),
            "chime.tower": Voice(pitch: 0.25, ring: 2.6, attack: 0.003, partials: [(0.5, 0.55, 1.3), (1, 0.9, 1), (1.2, 0.5, 0.7), (1.5, 0.35, 0.5), (2, 0.8, 0.55), (3.01, 0.25, 0.25), (4.2, 0.16, 0.15)]),
        ]
    }

    private static func render(_ strikes: [Strike], _ voice: Voice) -> [Int16] {
        let notes = strikes.flatMap { note -> [Strike] in
            let first = Strike(frequency: note.frequency * voice.pitch, offset: note.offset, level: note.level, decay: note.decay * voice.ring)
            guard let skip = voice.skip else { return [first] }
            return [first, Strike(frequency: first.frequency * skip, offset: note.offset + 0.075, level: note.level, decay: first.decay)]
        }
        let tail = notes.map { $0.offset + $0.decay * 6 }.max() ?? 1
        var buffer = [Double](repeating: 0, count: Int(tail * Double(sampleRate)))
        for note in notes {
            let first = Int(note.offset * Double(sampleRate))
            for (ratio, level, length) in voice.partials {
                let decay = note.decay * length
                let last = min(buffer.count, first + Int(decay * 6 * Double(sampleRate)))
                guard first < last else { continue }
                for index in first..<last {
                    let time = Double(index - first) / Double(sampleRate)
                    let turns = time - voice.rise.amount * voice.rise.time * (1 - exp(-time / voice.rise.time))
                    var wave = sin(2 * .pi * note.frequency * ratio * turns)
                    if voice.square { wave = tanh(wave * 5) * 0.6 }
                    buffer[index] += wave * exp(-time / decay) * min(1, time / voice.attack) * level * note.level
                }
            }
        }
        // As loud at its peak as the bell, whatever it's made of. The last stretch fades out.
        let peak = max(0.0001, buffer.reduce(0) { max($0, abs($1)) })
        let fade = Double(min(buffer.count, sampleRate / 20))
        return buffer.enumerated().map { index, sample in
            Int16(sample / peak * 0.62 * min(1, Double(buffer.count - index) / fade) * Double(Int16.max))
        }
    }

    private static func waveData(samples: [Int16]) -> Data {
        let byteCount = UInt32(samples.count * MemoryLayout<Int16>.size)
        var data = Data()
        func ascii(_ string: String) { data.append(contentsOf: string.utf8) }
        func little<T: FixedWidthInteger>(_ value: T) {
            var encoded = value.littleEndian
            Swift.withUnsafeBytes(of: &encoded) { data.append(contentsOf: $0) }
        }
        ascii("RIFF")
        little(UInt32(36) + byteCount)
        ascii("WAVE")
        ascii("fmt ")
        little(UInt32(16))
        little(UInt16(1))
        little(UInt16(1))
        little(UInt32(sampleRate))
        little(UInt32(sampleRate * 2))
        little(UInt16(2))
        little(UInt16(16))
        ascii("data")
        little(byteCount)
        samples.withUnsafeBytes { data.append(contentsOf: $0) }   // little-endian host
        return data
    }
}
