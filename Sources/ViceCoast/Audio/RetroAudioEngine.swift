import AVFoundation
import Foundation
import os

/// Real-time procedural 80s Vice Synthwave Radio + Engine RPM + Drift Tire Screech + Police Siren + Retro SFX!
final class RetroAudioEngine: @unchecked Sendable {
    enum SFX {
        case crash
        case carDoor
        case horn
        case speedTrap
        case stuntJump
        case missionSuccess
        case wantedStar
    }

    private struct SFXVoice {
        var active = false
        var phase: Double = 0
        var freq: Double = 440
        var targetFreq: Double = 440
        var amp: Double = 0
        var decay: Double = 0.999
        var noise: Double = 0
    }

    private struct State {
        var masterEnabled = true
        var radioEnabled = true

        // Live vehicle telemetry
        var engineActive = false
        var speedRatio: Double = 0 // 0...1
        var isDrifting = false
        var sirenActive = false

        // Oscillator phases
        var enginePhase: Double = 0
        var sirenPhase: Double = 0
        var sirenLfoPhase: Double = 0
        var radioSampleCount: Int64 = 0
        var bassPhase: Double = 0
        var leadPhase: Double = 0
        var chordPhase1: Double = 0
        var chordPhase2: Double = 0
        var chordPhase3: Double = 0
        var rng: UInt64 = 0x86C0_A57F_1986_CAFE

        var voices: [SFXVoice] = Array(repeating: SFXVoice(), count: 10)
    }

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let lock = OSAllocatedUnfairLock(initialState: State())
    private var started = false

    func startIfNeeded() {
        guard !started else { return }
        let sr = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else { return }

        // 80s Outrun progression in D minor (Dm -> Bb -> F -> C)
        let bassNotes: [Double] = [73.42, 73.42, 110.0, 73.42, 58.27, 58.27, 87.31, 58.27, 87.31, 87.31, 130.81, 87.31, 65.41, 65.41, 98.00, 65.41]
        let arpNotes: [Double] = [293.66, 349.23, 440.00, 587.33, 233.08, 293.66, 349.23, 466.16, 261.63, 349.23, 440.00, 523.25, 261.63, 329.63, 392.00, 523.25]
        let chordRoots: [(Double, Double, Double)] = [
            (293.66, 349.23, 440.00), // Dm
            (233.08, 293.66, 349.23), // Bb
            (261.63, 349.23, 440.00), // F
            (261.63, 329.63, 392.00)  // C
        ]

        let stateLock = lock
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = abl[1].mData?.assumingMemoryBound(to: Float.self)
            else { return noErr }

            let frames = Int(frameCount)
            let samplesPer16th = Int64(sr * 60.0 / 112.0 / 4.0) // 112 BPM 16th-note pulse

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

                    // 1. 80s VICE FM 86.4 Procedural Synthwave Radio
                    if st.radioEnabled {
                        let step = Int((st.radioSampleCount / samplesPer16th) % 64)
                        let stepPos = Double(st.radioSampleCount % samplesPer16th) / Double(samplesPer16th)
                        let bar = step / 16
                        let bassIdx = (step / 4) % bassNotes.count
                        let arpIdx = (bar * 4) + (step % 4)

                        // Driving saw/triangle synth bassline
                        let bassFreq = bassNotes[bassIdx]
                        st.bassPhase += bassFreq / sr
                        if st.bassPhase >= 1.0 { st.bassPhase -= 1.0 }
                        let bassEnv = max(0.0, 1.0 - stepPos * 1.15)
                        let bassWave = (st.bassPhase < 0.5 ? 1.0 : -1.0) * 0.45 + sin(st.bassPhase * 2.0 * .pi) * 0.55
                        let bass = bassWave * bassEnv * 0.095

                        // Shimmering stereo arpeggio lead
                        let leadFreq = arpNotes[arpIdx % arpNotes.count]
                        st.leadPhase += leadFreq / sr
                        if st.leadPhase >= 1.0 { st.leadPhase -= 1.0 }
                        let arpEnv = max(0.0, 1.0 - stepPos * 1.55)
                        let lead = sin(st.leadPhase * 2.0 * .pi) * arpEnv * 0.045

                        // Warm Juno sunset pad chord
                        let ch = chordRoots[bar % chordRoots.count]
                        st.chordPhase1 += ch.0 / sr; if st.chordPhase1 >= 1 { st.chordPhase1 -= 1 }
                        st.chordPhase2 += ch.1 / sr; if st.chordPhase2 >= 1 { st.chordPhase2 -= 1 }
                        st.chordPhase3 += ch.2 / sr; if st.chordPhase3 >= 1 { st.chordPhase3 -= 1 }
                        let pad = (sin(st.chordPhase1 * 6.28318) + sin(st.chordPhase2 * 6.28318) + sin(st.chordPhase3 * 6.28318)) * 0.016

                        // Subtle kick on beats 0, 4, 8, 12 + snare burst on 4, 12
                        var drum = 0.0
                        if step % 4 == 0 && stepPos < 0.35 {
                            let kickPitch = 115.0 * (1.0 - stepPos * 2.1)
                            drum += sin(stepPos * kickPitch) * (1.0 - stepPos / 0.35) * 0.08
                        }
                        if (step % 8 == 4) && stepPos < 0.28 {
                            drum += white * (1.0 - stepPos / 0.28) * 0.032
                        }

                        mixL += bass + lead * 0.8 + pad + drum
                        mixR += bass + lead * 1.15 + pad + drum
                        st.radioSampleCount += 1
                    }

                    // 2. Dynamic Car Engine Synth
                    if st.engineActive {
                        let engFreq = 46.0 + st.speedRatio * 128.0
                        st.enginePhase += engFreq / sr
                        if st.enginePhase >= 1.0 { st.enginePhase -= 1.0 }
                        let saw = (st.enginePhase * 2.0 - 1.0)
                        let rumble = (sin(st.enginePhase * 6.28318) * 0.65 + saw * 0.35) * (0.042 + st.speedRatio * 0.035)
                        mixL += rumble
                        mixR += rumble
                    }

                    // 3. Tire Drift Screech
                    if st.isDrifting {
                        let screech = white * sin(st.enginePhase * 28.0) * 0.055
                        mixL += screech
                        mixR += screech * 0.9
                    }

                    // 4. Police Cruiser Two-Tone Siren
                    if st.sirenActive {
                        st.sirenLfoPhase += 1.65 / sr
                        if st.sirenLfoPhase >= 1.0 { st.sirenLfoPhase -= 1.0 }
                        let sirenFreq = st.sirenLfoPhase < 0.5 ? 690.0 : 920.0
                        st.sirenPhase += sirenFreq / sr
                        if st.sirenPhase >= 1.0 { st.sirenPhase -= 1.0 }
                        let siren = sin(st.sirenPhase * 6.28318) * 0.032
                        mixL += siren
                        mixR += siren
                    }

                    // 5. One-shot SFX Voices
                    for vIdx in 0..<st.voices.count where st.voices[vIdx].active {
                        var v = st.voices[vIdx]
                        v.freq += (v.targetFreq - v.freq) * 0.0012
                        v.phase += v.freq / sr
                        if v.phase >= 1.0 { v.phase -= 1.0 }
                        let sample = (sin(v.phase * 6.28318) * v.amp) + (white * v.noise)
                        mixL += sample
                        mixR += sample
                        v.amp *= v.decay
                        v.noise *= 0.992
                        if v.amp < 0.0005 && v.noise < 0.0005 {
                            v.active = false
                        }
                        st.voices[vIdx] = v
                    }

                    left[i] = Float(max(-0.7, min(0.7, mixL)))
                    right[i] = Float(max(-0.7, min(0.7, mixR)))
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

    func setRadioEnabled(_ enabled: Bool) {
        lock.withLock { $0.radioEnabled = enabled }
    }

    func updateTelemetry(inVehicle: Bool, speedRatio: Double, drifting: Bool, siren: Bool) {
        lock.withLock { st in
            st.engineActive = inVehicle
            st.speedRatio = min(1.0, max(0.0, speedRatio))
            st.isDrifting = inVehicle && drifting && speedRatio > 0.20
            st.sirenActive = siren
        }
    }

    func play(_ sfx: SFX) {
        startIfNeeded()
        lock.withLock { st in
            guard st.masterEnabled else { return }
            func spawn(freq: Double, target: Double, amp: Double, decay: Double, noise: Double = 0) {
                let idx = st.voices.firstIndex(where: { !$0.active }) ?? 0
                st.voices[idx] = SFXVoice(active: true, phase: 0, freq: freq, targetFreq: target, amp: amp, decay: decay, noise: noise)
            }
            switch sfx {
            case .crash:
                spawn(freq: 110, target: 42, amp: 0.24, decay: 0.9985, noise: 0.16)
            case .carDoor:
                spawn(freq: 220, target: 140, amp: 0.16, decay: 0.997, noise: 0.04)
            case .horn:
                spawn(freq: 392, target: 392, amp: 0.14, decay: 0.9994)
                spawn(freq: 493.88, target: 493.88, amp: 0.11, decay: 0.9994)
            case .speedTrap:
                spawn(freq: 880, target: 1320, amp: 0.18, decay: 0.9995)
            case .stuntJump:
                spawn(freq: 280, target: 960, amp: 0.16, decay: 0.9996)
            case .missionSuccess:
                spawn(freq: 523.25, target: 1046.5, amp: 0.18, decay: 0.9998)
                spawn(freq: 659.25, target: 1318.5, amp: 0.14, decay: 0.99982)
            case .wantedStar:
                spawn(freq: 620, target: 440, amp: 0.16, decay: 0.9995)
            }
        }
    }
}
