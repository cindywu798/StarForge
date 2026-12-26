import Foundation
import AVFoundation

@MainActor
final class SoundEngine {
    static let shared = SoundEngine()

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayerIndex: Int = 0
    private var buffers: [RTSSoundEvent: AVAudioPCMBuffer] = [:]
    private var isStarted = false
    private let sampleRate: Double = 44100.0

    private init() {
        setupAudio()
    }

    private func setupAudio() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Silently ignore on simulator or restricted session
        }

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.mainMixerNode.outputVolume = 0.45

        // Pre-synthesize crisp procedural sci-fi sound buffers
        buffers[.select] = makeTone(duration: 0.06, f0: 740, f1: 1080, wave: .sine, gain: 0.35)
        buffers[.orderMove] = makeDualChime(f0: 520, f1: 780, duration: 0.11, gain: 0.32)
        buffers[.orderAttack] = makeDualChime(f0: 420, f1: 290, duration: 0.13, gain: 0.42)
        buffers[.laserFire] = makeTone(duration: 0.08, f0: 1320, f1: 420, wave: .saw, gain: 0.22)
        buffers[.heavyCannon] = makeExplosion(duration: 0.24, baseFreq: 130, noiseMix: 0.65, gain: 0.55)
        buffers[.plasmaBeam] = makeTone(duration: 0.16, f0: 660, f1: 980, wave: .triangle, gain: 0.30)
        buffers[.acidSpit] = makeExplosion(duration: 0.12, baseFreq: 380, noiseMix: 0.50, gain: 0.28)
        buffers[.explosionSmall] = makeExplosion(duration: 0.26, baseFreq: 110, noiseMix: 0.80, gain: 0.45)
        buffers[.explosionLarge] = makeExplosion(duration: 0.55, baseFreq: 75, noiseMix: 0.88, gain: 0.72)
        buffers[.buildComplete] = makeArpeggio(freqs: [523.25, 659.25, 783.99, 1046.5], stepDur: 0.065, gain: 0.38)
        buffers[.unitReady] = makeArpeggio(freqs: [440.0, 587.33, 880.0], stepDur: 0.055, gain: 0.30)
        buffers[.abilityTrigger] = makeTone(duration: 0.22, f0: 360, f1: 1280, wave: .sine, gain: 0.45)
        buffers[.alertWarning] = makeDualChime(f0: 620, f1: 460, duration: 0.22, gain: 0.45)
        buffers[.victory] = makeArpeggio(freqs: [392.0, 523.25, 659.25, 783.99, 1046.5], stepDur: 0.11, gain: 0.50)
        buffers[.defeat] = makeArpeggio(freqs: [392.0, 349.23, 311.13, 261.63], stepDur: 0.14, gain: 0.48)
    }

    func play(_ event: RTSSoundEvent) {
        guard ProgressStore.shared.soundEnabled else { return }
        guard let buf = buffers[event], !players.isEmpty else { return }

        if !isStarted {
            do {
                try engine.start()
                isStarted = true
            } catch {
                return
            }
        }

        let player = players[nextPlayerIndex]
        nextPlayerIndex = (nextPlayerIndex + 1) % players.count
        player.stop()
        player.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        player.play()
    }

    private enum WaveType { case sine, saw, triangle }

    private func makeTone(duration: Double, f0: Double, f1: Double, wave: WaveType, gain: Float) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let count = AVAudioFrameCount(sampleRate * duration)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
        buf.frameLength = count
        let data = buf.floatChannelData![0]
        var phase = 0.0

        for i in 0..<Int(count) {
            let t = Double(i) / Double(count)
            let freq = f0 + (f1 - f0) * t
            phase += 2.0 * .pi * freq / sampleRate
            let env = Float(sin(.pi * min(1.0, t * 8.0)) * (1.0 - t))
            let s: Float
            switch wave {
            case .sine:
                s = Float(sin(phase))
            case .saw:
                let p = (phase / (2.0 * .pi)).truncatingRemainder(dividingBy: 1.0)
                s = Float(2.0 * p - 1.0)
            case .triangle:
                let p = (phase / (2.0 * .pi)).truncatingRemainder(dividingBy: 1.0)
                s = Float(1.0 - 4.0 * abs(p - 0.5))
            }
            data[i] = s * env * gain
        }
        return buf
    }

    private func makeDualChime(f0: Double, f1: Double, duration: Double, gain: Float) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let count = AVAudioFrameCount(sampleRate * duration)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
        buf.frameLength = count
        let data = buf.floatChannelData![0]
        let half = Int(count) / 2
        for i in 0..<Int(count) {
            let freq = i < half ? f0 : f1
            let localT = Double(i < half ? i : (i - half)) / Double(max(1, half))
            let env = Float(min(1.0, localT * 10.0) * (1.0 - localT))
            data[i] = Float(sin(2.0 * .pi * freq * Double(i) / sampleRate)) * env * gain
        }
        return buf
    }

    private func makeArpeggio(freqs: [Double], stepDur: Double, gain: Float) -> AVAudioPCMBuffer {
        let totalDur = stepDur * Double(freqs.count)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let count = AVAudioFrameCount(sampleRate * totalDur)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
        buf.frameLength = count
        let data = buf.floatChannelData![0]
        let perStep = Int(sampleRate * stepDur)
        for i in 0..<Int(count) {
            let stepIdx = min(freqs.count - 1, i / max(1, perStep))
            let local = Double(i % max(1, perStep)) / Double(max(1, perStep))
            let env = Float(min(1.0, local * 12.0) * (1.0 - local * 0.75))
            let f = freqs[stepIdx]
            let s = sin(2.0 * .pi * f * Double(i) / sampleRate) + 0.35 * sin(4.0 * .pi * f * Double(i) / sampleRate)
            data[i] = Float(s) * 0.75 * env * gain
        }
        return buf
    }

    private func makeExplosion(duration: Double, baseFreq: Double, noiseMix: Float, gain: Float) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let count = AVAudioFrameCount(sampleRate * duration)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
        buf.frameLength = count
        let data = buf.floatChannelData![0]
        var lcg: UInt64 = 0x5DEECE66D
        var lp: Float = 0

        for i in 0..<Int(count) {
            let t = Double(i) / Double(count)
            let env = Float(pow(1.0 - t, 1.8))
            lcg = lcg &* 6364136223846793005 &+ 1442695040888963407
            let white = Float(Int32(bitPattern: UInt32(truncatingIfNeeded: lcg >> 32))) / Float(Int32.max)
            lp = lp * 0.72 + white * 0.28
            let boom = Float(sin(2.0 * .pi * (baseFreq * (1.0 - t * 0.65)) * Double(i) / sampleRate))
            data[i] = (lp * noiseMix + boom * (1.0 - noiseMix)) * env * gain
        }
        return buf
    }
}
