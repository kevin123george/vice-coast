import AVFoundation
import Foundation
import os

/// Real-time procedural 3-Station 80s Vice Synthwave Radio + Engine RPM + Nitro Turbo + Drift Tire Screech
/// + Police Siren + Chopper Rotor + Arcade Weapons & Explosions SFX!
final class RetroAudioEngine: @unchecked Sendable {
    enum SFX {
        case crash
        case carDoor
        case horn
        case speedTrap
        case stuntJump
        case missionSuccess
        case wantedStar
        case blaster
        case rocketLaunch
        case explosion
        case hydrantBurst
        case nitroIgnite
        case radioSwitch
        case wasted
        case pickup
        case driftBank
    }

    private struct SFXVoice {
        var active = false
        var phase: Double = 0
        var freq: Double = 440
        var targetFreq: Double = 440
        var amp: Double = 0
        var decay: Double = 0.999
        var noise: Double = 0
        var noiseDecay: Double = 0.993
    }

    private struct State {
        var masterEnabled = true
        var stationRaw: Int = 1 // 0 = off, 1 = VICE FM, 2 = PALM GROOVE, 3 = NIGHTDRIVE

        // Live vehicle & world telemetry
        var engineActive = false
        var speedRatio: Double = 0 // 0...1.3
        var isDrifting = false
        var nitroActive = false
        var sirenActive = false
        var chopperActive = false

        // Oscillator phases
        var enginePhase: Double = 0
        var sirenPhase: Double = 0
        var sirenLfoPhase: Double = 0
        var chopperPhase: Double = 0
        var radioSampleCount: Int64 = 0
        var bassPhase: Double = 0
        var leadPhase: Double = 0
        var chordPhase1: Double = 0
        var chordPhase2: Double = 0
        var chordPhase3: Double = 0
        var rng: UInt64 = 0x86C0_A57F_1986_CAFE

        var voices: [SFXVoice] = Array(repeating: SFXVoice(), count: 16)
    }

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let lock = OSAllocatedUnfairLock(initialState: State())
    private var started = false

    func startIfNeeded() {
        guard !started else { return }
        let sr = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else { return }

        // Station 1: VICE FM 86.4 — 112 BPM 80s Outrun (Dm -> Bb -> F -> C)
        let s1Bass: [Double] = [73.42, 73.42, 110.0, 73.42, 58.27, 58.27, 87.31, 58.27, 87.31, 87.31, 130.81, 87.31, 65.41, 65.41, 98.00, 65.41]
        let s1Arp: [Double] = [293.66, 349.23, 440.00, 587.33, 233.08, 293.66, 349.23, 466.16, 261.63, 349.23, 440.00, 523.25, 261.63, 329.63, 392.00, 523.25]
        let s1Chords: [(Double, Double, Double)] = [
            (293.66, 349.23, 440.00),
            (233.08, 293.66, 349.23),
            (261.63, 349.23, 440.00),
            (261.63, 329.63, 392.00)
        ]

        // Station 2: PALM GROOVE 98.1 — 104 BPM Sunny Miami Disco-Funk (Fmaj7 -> Em7 -> Dm7 -> G9)
        let s2Bass: [Double] = [87.31, 174.61, 87.31, 130.81, 82.41, 164.81, 82.41, 123.47, 73.42, 146.83, 73.42, 110.0, 98.0, 196.0, 146.83, 98.0]
        let s2Arp: [Double] = [349.23, 440.0, 523.25, 659.25, 329.63, 392.0, 493.88, 587.33, 293.66, 349.23, 440.0, 523.25, 392.0, 493.88, 587.33, 659.25]
        let s2Chords: [(Double, Double, Double)] = [
            (349.23, 440.00, 523.25),
            (329.63, 392.00, 493.88),
            (293.66, 349.23, 440.00),
            (392.00, 493.88, 587.33)
        ]

        // Station 3: NIGHTDRIVE 104.7 — 126 BPM Turbo Neon Darksynth (Am -> F -> G -> Em)
        let s3Bass: [Double] = [55.0, 55.0, 110.0, 55.0, 43.65, 43.65, 87.31, 43.65, 49.0, 49.0, 98.0, 49.0, 41.20, 41.20, 82.41, 61.74]
        let s3Arp: [Double] = [440.0, 523.25, 659.25, 880.0, 349.23, 440.0, 523.25, 698.46, 392.0, 493.88, 587.33, 783.99, 329.63, 392.0, 493.88, 659.25]
        let s3Chords: [(Double, Double, Double)] = [
            (220.00, 261.63, 329.63),
            (174.61, 220.00, 261.63),
            (196.00, 246.94, 293.66),
            (164.81, 196.00, 246.94)
        ]

        let stateLock = lock
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = abl[1].mData?.assumingMemoryBound(to: Float.self)
            else { return noErr }

            let frames = Int(frameCount)

            stateLock.withLockUnchecked { st in
                for i in 0..<frames {
                    guard st.masterEnabled else {
                        left[i] = 0
                        right[i] = 0
                        continue
                    }

                    st.rng = st.rng &* 6364136223846793005 &+ 1442695040888963407
                    let white = (Double((st.rng >> 33) & 0xFFFF) / 32768.0) - 1.0

                    var mixL = 0.0
                    var mixR = 0.0

                    // 1. 3-Station Procedural 80s Radio
                    if st.stationRaw > 0 {
                        let bpm: Double
                        let bassArr: [Double]
                        let arpArr: [Double]
                        let chordsArr: [(Double, Double, Double)]
                        switch st.stationRaw {
                        case 2:
                            bpm = 104.0; bassArr = s2Bass; arpArr = s2Arp; chordsArr = s2Chords
                        case 3:
                            bpm = 126.0; bassArr = s3Bass; arpArr = s3Arp; chordsArr = s3Chords
                        default:
                            bpm = 112.0; bassArr = s1Bass; arpArr = s1Arp; chordsArr = s1Chords
                        }

                        let samplesPer16th = Int64(sr * 60.0 / bpm / 4.0)
                        let step = Int((st.radioSampleCount / max(1, samplesPer16th)) % 64)
                        let stepPos = Double(st.radioSampleCount % max(1, samplesPer16th)) / Double(max(1, samplesPer16th))
                        let bar = step / 16
                        let bassIdx = (st.stationRaw == 2) ? (step % bassArr.count) : ((step / 4) % bassArr.count)
                        let arpIdx = (bar * 4) + (step % 4)

                        // Bassline tailored per station
                        let bassFreq = bassArr[bassIdx]
                        st.bassPhase += bassFreq / sr
                        if st.bassPhase >= 1.0 { st.bassPhase -= 1.0 }
                        let bassEnv = max(0.0, 1.0 - stepPos * (st.stationRaw == 3 ? 0.95 : 1.18))
                        let sq = st.bassPhase < 0.5 ? 1.0 : -1.0
                        let saw = st.bassPhase * 2.0 - 1.0
                        let bassWave: Double = switch st.stationRaw {
                        case 2: sin(st.bassPhase * 6.28318) * 0.72 + saw * 0.28 // bouncy funk bass
                        case 3: saw * 0.65 + sq * 0.35                           // gritty darksynth bass
                        default: sq * 0.45 + sin(st.bassPhase * 6.28318) * 0.55  // warm outrun bass
                        }
                        let bass = bassWave * bassEnv * 0.095

                        // Stereo arpeggio / funk melody
                        let leadFreq = arpArr[arpIdx % arpArr.count]
                        st.leadPhase += leadFreq / sr
                        if st.leadPhase >= 1.0 { st.leadPhase -= 1.0 }
                        let arpEnv = max(0.0, 1.0 - stepPos * 1.5)
                        let leadWave = st.stationRaw == 3
                            ? (st.leadPhase * 2.0 - 1.0) * 0.45 + sin(st.leadPhase * 6.28318) * 0.55
                            : sin(st.leadPhase * 6.28318)
                        let lead = leadWave * arpEnv * 0.044

                        // Warm Juno sunset pad
                        let ch = chordsArr[bar % chordsArr.count]
                        st.chordPhase1 += ch.0 / sr; if st.chordPhase1 >= 1 { st.chordPhase1 -= 1 }
                        st.chordPhase2 += ch.1 / sr; if st.chordPhase2 >= 1 { st.chordPhase2 -= 1 }
                        st.chordPhase3 += ch.2 / sr; if st.chordPhase3 >= 1 { st.chordPhase3 -= 1 }
                        let padGate = (st.stationRaw == 2 && step % 4 == 2) ? 1.55 : 1.0
                        let pad = (sin(st.chordPhase1 * 6.28318) + sin(st.chordPhase2 * 6.28318) + sin(st.chordPhase3 * 6.28318)) * 0.015 * padGate

                        // Retro 80s drum machine (Kick + Snare + Disco Hi-Hat)
                        var drum = 0.0
                        if step % 4 == 0 && stepPos < 0.34 {
                            let kickPitch = (st.stationRaw == 3 ? 132.0 : 115.0) * (1.0 - stepPos * 2.1)
                            drum += sin(stepPos * kickPitch) * (1.0 - stepPos / 0.34) * 0.082
                        }
                        if (step % 8 == 4) && stepPos < 0.28 {
                            drum += white * (1.0 - stepPos / 0.28) * 0.035
                        }
                        if (st.stationRaw == 2 || st.stationRaw == 3) && (step % 2 == 1) && stepPos < 0.14 {
                            drum += white * (1.0 - stepPos / 0.14) * 0.016
                        }

                        mixL += bass + lead * 0.8 + pad + drum
                        mixR += bass + lead * 1.15 + pad + drum
                        st.radioSampleCount += 1
                    }

                    // 2. Dynamic Car Engine + Nitro Afterburner Whoosh
                    if st.engineActive {
                        let engFreq = 46.0 + st.speedRatio * 136.0 + (st.nitroActive ? 42.0 : 0.0)
                        st.enginePhase += engFreq / sr
                        if st.enginePhase >= 1.0 { st.enginePhase -= 1.0 }
                        let saw = st.enginePhase * 2.0 - 1.0
                        let rumble = (sin(st.enginePhase * 6.28318) * 0.65 + saw * 0.35) * (0.040 + min(1.0, st.speedRatio) * 0.036)
                        mixL += rumble
                        mixR += rumble
                        if st.nitroActive {
                            let jet = white * 0.048 + sin(st.enginePhase * 12.566) * 0.024
                            mixL += jet
                            mixR += jet * 0.92
                        }
                    }

                    // 3. Tire Drift Screech
                    if st.isDrifting {
                        let screech = white * sin(st.enginePhase * 28.0) * 0.055
                        mixL += screech
                        mixR += screech * 0.9
                    }

                    // 4. Police Cruiser Two-Tone Siren
                    if st.sirenActive {
                        st.sirenLfoPhase += 1.7 / sr
                        if st.sirenLfoPhase >= 1.0 { st.sirenLfoPhase -= 1.0 }
                        let sirenFreq = st.sirenLfoPhase < 0.5 ? 690.0 : 925.0
                        st.sirenPhase += sirenFreq / sr
                        if st.sirenPhase >= 1.0 { st.sirenPhase -= 1.0 }
                        let siren = sin(st.sirenPhase * 6.28318) * 0.028
                        mixL += siren
                        mixR += siren
                    }

                    // 5. Overhead Police Chopper Rotor Thump (★4-5)
                    if st.chopperActive {
                        st.chopperPhase += 11.5 / sr
                        if st.chopperPhase >= 1.0 { st.chopperPhase -= 1.0 }
                        let pulse = max(0.0, sin(st.chopperPhase * 6.28318))
                        let thump = (white * 0.024 + sin(st.chopperPhase * 31.4) * 0.014) * pulse * pulse
                        mixL += thump * 0.9
                        mixR += thump * 1.1
                    }

                    // 6. One-shot SFX Voices
                    for vIdx in 0..<st.voices.count where st.voices[vIdx].active {
                        var v = st.voices[vIdx]
                        v.freq += (v.targetFreq - v.freq) * 0.0014
                        v.phase += v.freq / sr
                        if v.phase >= 1.0 { v.phase -= 1.0 }
                        let sample = (sin(v.phase * 6.28318) * v.amp) + (white * v.noise)
                        mixL += sample
                        mixR += sample
                        v.amp *= v.decay
                        v.noise *= v.noiseDecay
                        if v.amp < 0.0005 && v.noise < 0.0005 {
                            v.active = false
                        }
                        st.voices[vIdx] = v
                    }

                    left[i] = Float(max(-0.75, min(0.75, mixL)))
                    right[i] = Float(max(-0.75, min(0.75, mixR)))
                }
            }
            return noErr
        }

        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try? engine.start()
        sourceNode = node
        started = true
    }

    func setMasterEnabled(_ enabled: Bool) {
        lock.withLock { $0.masterEnabled = enabled }
    }

    func setStation(_ station: RadioStation) {
        lock.withLock { $0.stationRaw = station.rawValue }
    }

    func updateTelemetry(inVehicle: Bool, speedRatio: Double, drifting: Bool, nitro: Bool, siren: Bool, chopper: Bool) {
        lock.withLock { st in
            st.engineActive = inVehicle
            st.speedRatio = min(1.3, max(0.0, speedRatio))
            st.isDrifting = inVehicle && drifting && speedRatio > 0.20
            st.nitroActive = inVehicle && nitro
            st.sirenActive = siren
            st.chopperActive = chopper
        }
    }

    func play(_ sfx: SFX) {
        startIfNeeded()
        lock.withLock { st in
            guard st.masterEnabled else { return }
            func spawn(freq: Double, target: Double, amp: Double, decay: Double, noise: Double = 0, noiseDecay: Double = 0.993) {
                let idx = st.voices.firstIndex(where: { !$0.active }) ?? 0
                st.voices[idx] = SFXVoice(active: true, phase: 0, freq: freq, targetFreq: target, amp: amp, decay: decay, noise: noise, noiseDecay: noiseDecay)
            }
            switch sfx {
            case .crash:
                spawn(freq: 115, target: 42, amp: 0.24, decay: 0.9985, noise: 0.16)
            case .carDoor:
                spawn(freq: 220, target: 140, amp: 0.16, decay: 0.997, noise: 0.04)
            case .horn:
                spawn(freq: 392, target: 392, amp: 0.14, decay: 0.9994)
                spawn(freq: 493.88, target: 493.88, amp: 0.11, decay: 0.9994)
            case .speedTrap:
                spawn(freq: 880, target: 1320, amp: 0.18, decay: 0.9995)
            case .stuntJump:
                spawn(freq: 280, target: 980, amp: 0.16, decay: 0.9996)
            case .missionSuccess:
                spawn(freq: 523.25, target: 1046.5, amp: 0.18, decay: 0.9998)
                spawn(freq: 659.25, target: 1318.5, amp: 0.14, decay: 0.99982)
            case .wantedStar:
                spawn(freq: 620, target: 440, amp: 0.16, decay: 0.9995)
            case .blaster:
                spawn(freq: 980, target: 260, amp: 0.14, decay: 0.9965, noise: 0.05, noiseDecay: 0.985)
            case .rocketLaunch:
                spawn(freq: 240, target: 680, amp: 0.16, decay: 0.9991, noise: 0.18, noiseDecay: 0.996)
            case .explosion:
                spawn(freq: 92, target: 26, amp: 0.34, decay: 0.99945, noise: 0.30, noiseDecay: 0.9978)
                spawn(freq: 165, target: 38, amp: 0.22, decay: 0.9992, noise: 0.18, noiseDecay: 0.9965)
            case .hydrantBurst:
                spawn(freq: 320, target: 880, amp: 0.14, decay: 0.9985, noise: 0.18, noiseDecay: 0.997)
            case .nitroIgnite:
                spawn(freq: 180, target: 520, amp: 0.14, decay: 0.9992, noise: 0.12, noiseDecay: 0.995)
            case .radioSwitch:
                spawn(freq: 1200, target: 600, amp: 0.08, decay: 0.994, noise: 0.12, noiseDecay: 0.988)
            case .wasted:
                spawn(freq: 220, target: 65, amp: 0.28, decay: 0.99975)
                spawn(freq: 164.81, target: 49, amp: 0.22, decay: 0.9998)
            case .pickup:
                spawn(freq: 660, target: 1320, amp: 0.16, decay: 0.9994)
                spawn(freq: 990, target: 1980, amp: 0.11, decay: 0.99945)
            case .driftBank:
                spawn(freq: 440, target: 880, amp: 0.14, decay: 0.9994)
            }
        }
    }
}
