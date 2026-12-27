import Foundation
import AVFoundation

/// CoreAudio / AVFoundation sound effects & procedural ASMR ambient audio engine.
final class SoundEngine {
    static let embeddedCueNames: [String] = [
        "meow", "chirp", "pat", "tap", "both",
        "rub", "drop", "roll", "fall", "purr", "sleep"
    ]

    private static let ambientSampleRate: Int = 22_050
    private static let ambientLoopSeconds: Double = 4.0

    private let silentTestMode: Bool
    private var volume: Int = 50
    private var muted: Bool = false
    private var currentAmbientMode: AmbientSoundMode = .off
    private var disposed: Bool = false

    private var cueData: [String: Data] = [:]
    private var cuePlayers: [String: AVAudioPlayer] = [:]
    private var lastCueTime: [String: TimeInterval] = [:]

    private var ambientBuffers: [AmbientSoundMode: Data] = [:]
    private var ambientPlayer: AVAudioPlayer?

    /// Records cue names played while running in `silentTestMode` without opening audio hardware.
    var testedCues: Set<String> = []

    init(silentTestMode: Bool = false) {
        self.silentTestMode = silentTestMode
        preloadEmbeddedCues()
    }

    deinit {
        dispose()
    }

    // MARK: - Public API

    func setVolume(_ volume: Int, muted: Bool) {
        guard !disposed else { return }
        self.volume = max(0, min(100, volume))
        self.muted = muted

        let cueGain = effectiveCueGain
        for player in cuePlayers.values {
            player.volume = cueGain
            if cueGain <= 0, player.isPlaying {
                player.stop()
            }
        }

        if let ambient = ambientPlayer {
            if effectiveAmbientGain <= 0 {
                ambient.volume = 0
                if ambient.isPlaying {
                    ambient.pause()
                }
            } else {
                ambient.volume = effectiveAmbientGain
                if currentAmbientMode != .off, !ambient.isPlaying, !silentTestMode {
                    ambient.play()
                }
            }
        } else if currentAmbientMode != .off, effectiveAmbientGain > 0, !silentTestMode {
            startAmbientPlayback(for: currentAmbientMode)
        }
    }

    func setAmbient(_ mode: AmbientSoundMode) {
        guard !disposed else { return }
        let modeChanged = (currentAmbientMode != mode)
        currentAmbientMode = mode

        if mode == .off {
            stopAmbientPlayer()
            return
        }

        if silentTestMode {
            // Ensure procedural buffer generation stays valid without touching audio hardware.
            if ambientBuffers[mode] == nil {
                ambientBuffers[mode] = synthesizeAmbientWAV(mode: mode)
            }
            return
        }

        if !modeChanged, let existing = ambientPlayer {
            if effectiveAmbientGain > 0 {
                existing.volume = effectiveAmbientGain
                if !existing.isPlaying {
                    existing.play()
                }
            } else if existing.isPlaying {
                existing.pause()
            }
            return
        }

        stopAmbientPlayer()
        if effectiveAmbientGain > 0 {
            startAmbientPlayback(for: mode)
        }
    }

    func playCue(_ name: String) {
        guard !disposed, !muted, volume > 0 else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let cooldown = cooldownForCue(name)
        if let last = lastCueTime[name], now - last < cooldown {
            return
        }
        lastCueTime[name] = now

        if silentTestMode {
            testedCues.insert(name)
            return
        }

        guard let data = dataForCue(name) else { return }

        if let existing = cuePlayers[name] {
            existing.stop()
            existing.currentTime = 0
            existing.volume = effectiveCueGain
            existing.play()
            return
        }

        do {
            let player = try AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue)
            player.numberOfLoops = 0
            player.volume = effectiveCueGain
            player.prepareToPlay()
            player.play()
            cuePlayers[name] = player
        } catch {
            // Audio hardware unavailable or malformed buffer; fail safely without crashing.
        }
    }

    func stopAll() {
        for player in cuePlayers.values {
            player.stop()
        }
        cuePlayers.removeAll()
        stopAmbientPlayer()
    }

    func dispose() {
        guard !disposed else { return }
        disposed = true
        stopAll()
        cueData.removeAll()
        ambientBuffers.removeAll()
        lastCueTime.removeAll()
    }

    // MARK: - Internal Helpers

    private var effectiveCueGain: Float {
        guard !muted, volume > 0 else { return 0 }
        return Float(volume) / 100.0
    }

    private var effectiveAmbientGain: Float {
        guard !muted, volume > 0 else { return 0 }
        return (Float(volume) / 100.0) * 0.36
    }

    private func preloadEmbeddedCues() {
        for name in Self.embeddedCueNames {
            if let data = ResourceLoader.loadSoundData("\(name).wav") {
                cueData[name] = data
            }
        }
    }

    private func dataForCue(_ name: String) -> Data? {
        if let cached = cueData[name] {
            return cached
        }
        if let loaded = ResourceLoader.loadSoundData("\(name).wav") {
            cueData[name] = loaded
            return loaded
        }
        return nil
    }

    private func cooldownForCue(_ name: String) -> TimeInterval {
        switch name {
        case "pat", "tap", "both", "drop":
            return 0.14
        case "chirp", "rub", "roll", "fall":
            return 0.35
        case "meow":
            return 0.45
        case "purr", "sleep":
            return 0.90
        default:
            return 0.25
        }
    }

    private func stopAmbientPlayer() {
        ambientPlayer?.stop()
        ambientPlayer = nil
    }

    private func startAmbientPlayback(for mode: AmbientSoundMode) {
        guard !silentTestMode, !disposed, mode != .off else { return }
        let wavData: Data
        if let cached = ambientBuffers[mode] {
            wavData = cached
        } else {
            let generated = synthesizeAmbientWAV(mode: mode)
            ambientBuffers[mode] = generated
            wavData = generated
        }

        do {
            let player = try AVAudioPlayer(data: wavData, fileTypeHint: AVFileType.wav.rawValue)
            player.numberOfLoops = -1
            player.volume = effectiveAmbientGain
            player.prepareToPlay()
            player.play()
            ambientPlayer = player
        } catch {
            ambientPlayer = nil
        }
    }

    // MARK: - Procedural ASMR WAV Synthesis (22050Hz Mono 16-bit PCM, ~4s Seamless Loops)

    private struct FastPRNG {
        private var state: UInt64

        init(seed: UInt64) {
            self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
        }

        mutating func nextUnit() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let bits = (state >> 11)
            return Double(bits) / Double(1 << 53)
        }

        mutating func nextSigned() -> Double {
            nextUnit() * 2.0 - 1.0
        }
    }

    private func synthesizeAmbientWAV(mode: AmbientSoundMode) -> Data {
        let sampleRate = Self.ambientSampleRate
        let frameCount = Int(Double(sampleRate) * Self.ambientLoopSeconds) // 88,200 samples
        let crossfadeCount = sampleRate / 4 // 0.25s equal-power loop crossfade

        let samples: [Float]
        switch mode {
        case .purr:
            samples = synthesizePurrLoop(frameCount: frameCount, sampleRate: sampleRate, crossfade: crossfadeCount)
        case .rain:
            samples = synthesizeRainLoop(frameCount: frameCount, sampleRate: sampleRate, crossfade: crossfadeCount)
        case .fireplace:
            samples = synthesizeFireplaceLoop(frameCount: frameCount, sampleRate: sampleRate, crossfade: crossfadeCount)
        case .off:
            samples = [Float](repeating: 0, count: frameCount)
        }

        return encodePCM16MonoWAV(samples: samples, sampleRate: sampleRate)
    }

    /// Warm 26Hz cat purr with integer-cycle harmonic warmth and gentle 0.5Hz breathing envelope.
    private func synthesizePurrLoop(frameCount: Int, sampleRate: Int, crossfade: Int) -> [Float] {
        let totalCount = frameCount + crossfade
        var raw = [Double](repeating: 0, count: totalCount)
        var rng = FastPRNG(seed: 0x50555252_0001)
        let sr = Double(sampleRate)
        let twoPi = Double.pi * 2.0

        // Low-pass filter state for soft throat air texture (~170Hz cutoff)
        let lpAlpha = (twoPi * 170.0 / sr) / (1.0 + twoPi * 170.0 / sr)
        var lpState = 0.0

        for i in 0..<totalCount {
            let t = Double(i) / sr

            // Exact integer cycles over 4.0s: 26Hz (104), 52Hz (208), 78Hz (312), 13Hz (52), breath 0.5Hz (2)
            let breathPhase = twoPi * 0.5 * t
            let breathWave = 0.5 - 0.5 * cos(breathPhase) // 0...1 smooth swell
            let inhaleBias = 0.08 * sin(twoPi * 1.0 * t)
            let env = 0.36 + 0.64 * pow(breathWave, 0.85) + inhaleBias

            let fundamental = sin(twoPi * 26.0 * t)
            let harmonic2 = 0.38 * sin(twoPi * 52.0 * t + 0.3)
            let harmonic3 = 0.14 * sin(twoPi * 78.0 * t + 0.7)
            let subWarmth = 0.16 * sin(twoPi * 13.0 * t)

            // Subtle amplitude micro-flutter (4Hz = 16 exact cycles)
            let flutter = 1.0 + 0.07 * sin(twoPi * 4.0 * t)

            // Soft low-passed breath/throat noise
            let white = rng.nextSigned()
            lpState += lpAlpha * (white - lpState)
            let throatTexture = lpState * 0.24

            let combined = ((fundamental + harmonic2 + harmonic3 + subWarmth) * 0.42 * flutter + throatTexture) * env
            raw[i] = tanh(combined * 1.15) * 0.48
        }

        return applySeamlessCrossfade(raw: raw, frameCount: frameCount, crossfade: crossfade)
    }

    /// Pink-noise filtered cozy window rainfall with soft droplet detail.
    private func synthesizeRainLoop(frameCount: Int, sampleRate: Int, crossfade: Int) -> [Float] {
        let totalCount = frameCount + crossfade
        var raw = [Double](repeating: 0, count: totalCount)
        var rng = FastPRNG(seed: 0x5241494E_0002)
        let sr = Double(sampleRate)
        let twoPi = Double.pi * 2.0

        // Paul Kellet 7-stage pink noise filter state
        var b0 = 0.0, b1 = 0.0, b2 = 0.0, b3 = 0.0, b4 = 0.0, b5 = 0.0, b6 = 0.0

        // Windowpane muffling low-pass (~2400Hz) + gentle DC-blocking high-pass (~90Hz)
        let lpAlpha = (twoPi * 2400.0 / sr) / (1.0 + twoPi * 2400.0 / sr)
        let hpAlpha = 1.0 / (1.0 + twoPi * 90.0 / sr)
        var lpState = 0.0
        var hpState = 0.0
        var prevLp = 0.0

        // Soft raindrop resonant tap state
        var dropEnv = 0.0
        var dropPhase = 0.0
        var dropFreq = 1100.0
        var nextDropCountdown = Int(sr * 0.09)

        for i in 0..<totalCount {
            let t = Double(i) / sr
            let white = rng.nextSigned()

            b0 = 0.99886 * b0 + white * 0.0555179
            b1 = 0.99332 * b1 + white * 0.0750759
            b2 = 0.96900 * b2 + white * 0.1538520
            b3 = 0.86650 * b3 + white * 0.3104856
            b4 = 0.55000 * b4 + white * 0.5329522
            b5 = -0.7616 * b5 - white * 0.0168980
            let pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.11
            b6 = white * 0.115926

            lpState += lpAlpha * (pink - lpState)
            hpState = hpAlpha * (hpState + lpState - prevLp)
            prevLp = lpState

            // Slow atmospheric rain swell (0.25Hz = 1 cycle per 4s)
            let swell = 0.92 + 0.08 * sin(twoPi * 0.25 * t)

            // Occasional gentle glass droplet tap
            nextDropCountdown -= 1
            if nextDropCountdown <= 0 {
                dropEnv = 0.035 + 0.045 * rng.nextUnit()
                dropFreq = 750.0 + 950.0 * rng.nextUnit()
                dropPhase = 0.0
                nextDropCountdown = Int(sr * (0.04 + 0.18 * rng.nextUnit()))
            }

            var droplet = 0.0
            if dropEnv > 0.0005 {
                dropPhase += twoPi * dropFreq / sr
                droplet = sin(dropPhase) * dropEnv
                dropEnv *= 0.986
            }

            raw[i] = tanh((hpState * swell * 0.85 + droplet) * 1.1) * 0.42
        }

        return applySeamlessCrossfade(raw: raw, frameCount: frameCount, crossfade: crossfade)
    }

    /// Warm low hearth rumble with soft random wooden ember crackles.
    private func synthesizeFireplaceLoop(frameCount: Int, sampleRate: Int, crossfade: Int) -> [Float] {
        let totalCount = frameCount + crossfade
        var raw = [Double](repeating: 0, count: totalCount)
        var rng = FastPRNG(seed: 0x46495245_0003)
        let sr = Double(sampleRate)
        let twoPi = Double.pi * 2.0

        // Deep brown-noise hearth bed (~130Hz low-pass + ~28Hz DC block)
        var brown = 0.0
        let bedLpAlpha = (twoPi * 130.0 / sr) / (1.0 + twoPi * 130.0 / sr)
        let bedHpAlpha = 1.0 / (1.0 + twoPi * 28.0 / sr)
        var bedLp = 0.0
        var bedHp = 0.0
        var prevBedLp = 0.0

        // Mid-warmth flame hiss (~600Hz low-pass)
        let flameLpAlpha = (twoPi * 600.0 / sr) / (1.0 + twoPi * 600.0 / sr)
        var flameLp = 0.0

        // Crackle high-pass filter state (~1500Hz)
        let crackleHpAlpha = 1.0 / (1.0 + twoPi * 1500.0 / sr)
        var crackleHp = 0.0
        var prevCrackleIn = 0.0

        // Pre-place soft organic ember crackle bursts across the timeline
        var crackleLayer = [Double](repeating: 0, count: totalCount)
        var cursor = Int(sr * 0.08)
        while cursor < totalCount - 260 {
            let amp = 0.14 + 0.30 * pow(rng.nextUnit(), 1.8)
            let decaySamples = 35.0 + 130.0 * rng.nextUnit()
            let burstLen = min(Int(decaySamples * 3.5), totalCount - cursor)
            for k in 0..<burstLen {
                let env = exp(-Double(k) / decaySamples)
                let grain = rng.nextSigned() * env * amp
                crackleLayer[cursor + k] += grain
            }
            // Sometimes emit a tiny double-crackle pair
            if rng.nextUnit() < 0.35 {
                cursor += Int(sr * (0.015 + 0.03 * rng.nextUnit()))
            } else {
                cursor += Int(sr * (0.07 + 0.24 * rng.nextUnit()))
            }
        }

        for i in 0..<totalCount {
            let t = Double(i) / sr
            let white = rng.nextSigned()

            brown = (brown + 0.04 * white) / 1.02
            bedLp += bedLpAlpha * (brown - bedLp)
            bedHp = bedHpAlpha * (bedHp + bedLp - prevBedLp)
            prevBedLp = bedLp

            flameLp += flameLpAlpha * (white - flameLp)

            // Gentle organic flicker (integer cycles over 4.0s: 0.25Hz, 0.75Hz, 1.5Hz)
            let flicker = 0.78
                + 0.12 * sin(twoPi * 0.25 * t)
                + 0.07 * sin(twoPi * 0.75 * t + 1.1)
                + 0.05 * sin(twoPi * 1.50 * t + 2.3)

            let crackleIn = crackleLayer[i]
            crackleHp = crackleHpAlpha * (crackleHp + crackleIn - prevCrackleIn)
            prevCrackleIn = crackleIn

            let hearth = (bedHp * 2.4 + flameLp * 0.12) * flicker
            raw[i] = tanh((hearth + crackleHp * 0.55) * 1.15) * 0.45
        }

        return applySeamlessCrossfade(raw: raw, frameCount: frameCount, crossfade: crossfade)
    }

    /// Equal-power loop wraparound crossfade so looping audio has zero click or energy dip.
    private func applySeamlessCrossfade(raw: [Double], frameCount: Int, crossfade: Int) -> [Float] {
        var out = [Float](repeating: 0, count: frameCount)
        let fadeLen = min(crossfade, frameCount / 2, raw.count - frameCount)

        for i in 0..<frameCount {
            if i < fadeLen {
                let ratio = Double(i) / Double(fadeLen)
                let fadeIn = sin(ratio * Double.pi * 0.5)
                let fadeOut = cos(ratio * Double.pi * 0.5)
                let blended = raw[i] * fadeIn + raw[frameCount + i] * fadeOut
                out[i] = Float(max(-1.0, min(1.0, blended)))
            } else {
                out[i] = Float(max(-1.0, min(1.0, raw[i])))
            }
        }
        return out
    }

    /// Encodes normalized [-1, 1] mono samples into a standard 44-byte RIFF/WAVE 16-bit PCM buffer.
    private func encodePCM16MonoWAV(samples: [Float], sampleRate: Int) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataSize = UInt32(samples.count * 2)
        let chunkSize = 36 + dataSize

        var data = Data(capacity: 44 + Int(dataSize))
        func appendASCII(_ s: String) {
            data.append(contentsOf: s.utf8)
        }
        func appendUInt32LE(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendUInt16LE(_ v: UInt16) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendUInt32LE(chunkSize)
        appendASCII("WAVE")

        appendASCII("fmt ")
        appendUInt32LE(16)
        appendUInt16LE(1) // PCM
        appendUInt16LE(numChannels)
        appendUInt32LE(UInt32(sampleRate))
        appendUInt32LE(byteRate)
        appendUInt16LE(blockAlign)
        appendUInt16LE(bitsPerSample)

        appendASCII("data")
        appendUInt32LE(dataSize)

        for sample in samples {
            let clamped = max(-1.0, min(1.0, sample))
            let intSample = Int16((clamped * 32767.0).rounded())
            var le = intSample.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        return data
    }
}
