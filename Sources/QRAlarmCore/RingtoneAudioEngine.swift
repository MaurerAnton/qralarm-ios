// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import AVFoundation
import AudioToolbox
import UIKit
import Combine

// MARK: - Pure Swift Bundled Ringtone PCM/WAV Synthesizer

/// Synthesizes distinct, real playable WAV audio buffers for each bundled ringtone
/// so that the app requires zero copyrighted third-party audio assets.
public enum RingtoneAudioSynthesizer {

    public static func synthesizeWAVData(for ringtone: Alarm.Ringtone, sampleRate: Double = 22050, durationSeconds: Double = 4.0) -> Data {
        let samples = generateSamples(for: ringtone, sampleRate: sampleRate, durationSeconds: durationSeconds)
        return encodePCM16WAV(samples: samples, sampleRate: Int(sampleRate))
    }

    public static func generateSamples(for ringtone: Alarm.Ringtone, sampleRate: Double = 22050, durationSeconds: Double = 4.0) -> [Float] {
        let count = Int(sampleRate * durationSeconds)
        var samples = [Float](repeating: 0, count: count)

        switch ringtone {
        case .gentleGuitar:
            // Warm arpeggiated major 7th plucks fading gently
            let notes: [Double] = [261.63, 329.63, 392.00, 493.88, 392.00, 329.63, 293.66, 369.99]
            let noteDuration = durationSeconds / Double(notes.count)
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let noteIndex = min(notes.count - 1, Int(t / noteDuration))
                let localT = t - Double(noteIndex) * noteDuration
                let freq = notes[noteIndex]
                let env = exp(-localT * 3.8)
                let fundamental = sin(2.0 * .pi * freq * localT)
                let harmonic2 = 0.35 * sin(2.0 * .pi * freq * 2.0 * localT)
                samples[i] = Float(0.45 * env * (fundamental + harmonic2))
            }

        case .kalimba:
            // Bright metallic thumb-piano sequences
            let notes: [Double] = [523.25, 659.25, 783.99, 659.25, 880.00, 783.99, 659.25, 523.25]
            let noteDuration = durationSeconds / Double(notes.count)
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let idx = min(notes.count - 1, Int(t / noteDuration))
                let localT = t - Double(idx) * noteDuration
                let freq = notes[idx]
                let env = exp(-localT * 6.5)
                let tone = sin(2.0 * .pi * freq * localT) + 0.5 * sin(2.0 * .pi * freq * 2.76 * localT)
                samples[i] = Float(0.42 * env * tone)
            }

        case .classicAlarm:
            // Classic digital dual-tone beep pattern
            let beepPeriod = 0.5
            let beepWidth = 0.25
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let phase = t.truncatingRemainder(dividingBy: beepPeriod)
                if phase < beepWidth {
                    let edgeFade = min(1.0, phase * 40.0) * min(1.0, (beepWidth - phase) * 40.0)
                    let freq = phase < beepWidth / 2.0 ? 880.0 : 1108.73
                    samples[i] = Float(0.55 * edgeFade * sin(2.0 * .pi * freq * t))
                }
            }

        case .alarmClock:
            // Urgent rapid mechanical bell pulse
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let pulse = fmod(t, 0.18) < 0.12 ? 1.0 : 0.0
                let vibrato = 1.0 + 0.02 * sin(2.0 * .pi * 18.0 * t)
                let base = sin(2.0 * .pi * 1320.0 * vibrato * t) + 0.4 * sin(2.0 * .pi * 1760.0 * t)
                samples[i] = Float(0.55 * pulse * base)
            }

        case .rooster:
            // Ascending/descending crowing whistle pattern
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let cycle = t.truncatingRemainder(dividingBy: 1.0)
                if cycle < 0.75 {
                    let normalized = cycle / 0.75
                    let env = sin(.pi * normalized)
                    let freq = 550.0 + 480.0 * sin(.pi * normalized) + 35.0 * sin(2.0 * .pi * 14.0 * t)
                    let wave = sin(2.0 * .pi * freq * t) + 0.3 * sin(4.0 * .pi * freq * t)
                    samples[i] = Float(0.5 * env * wave)
                }
            }

        case .airHorn:
            // Loud harmonic sawtooth-like chord blast
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let pulse = fmod(t, 0.8) < 0.6 ? 1.0 : 0.0
                let f1 = 220.0
                let f2 = 277.18
                let s1 = (2.0 / .pi) * asin(sin(2.0 * .pi * f1 * t))
                let s2 = (2.0 / .pi) * asin(sin(2.0 * .pi * f2 * t))
                samples[i] = Float(0.6 * pulse * (0.5 * s1 + 0.5 * s2))
            }

        case .systemDefault:
            // Clean standard iOS-style marimba/chime
            let notes: [Double] = [440.0, 554.37, 659.25, 880.0]
            let noteDuration = durationSeconds / 4.0
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let idx = min(notes.count - 1, Int(t / noteDuration))
                let localT = t - Double(idx) * noteDuration
                let env = exp(-localT * 4.5)
                samples[i] = Float(0.5 * env * sin(2.0 * .pi * notes[idx] * localT))
            }

        case .customSound:
            // Fallback pleasant chime if custom file unavailable
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let env = exp(-t.truncatingRemainder(dividingBy: 0.5) * 5.0)
                samples[i] = Float(0.45 * env * sin(2.0 * .pi * 587.33 * t))
            }
        }

        return samples
    }

    public static func encodePCM16WAV(samples: [Float], sampleRate: Int) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate * Int(numChannels) * Int(bitsPerSample / 8))
        let blockAlign = UInt16(numChannels * (bitsPerSample / 8))
        let dataSize = UInt32(samples.count * 2)
        let chunkSize = 36 + dataSize

        var data = Data()
        func appendString(_ s: String) {
            data.append(contentsOf: Array(s.utf8))
        }
        func appendUInt32LE(_ v: UInt32) {
            var little = v.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        func appendUInt16LE(_ v: UInt16) {
            var little = v.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }

        appendString("RIFF")
        appendUInt32LE(chunkSize)
        appendString("WAVE")
        appendString("fmt ")
        appendUInt32LE(16)
        appendUInt16LE(1) // PCM
        appendUInt16LE(numChannels)
        appendUInt32LE(UInt32(sampleRate))
        appendUInt32LE(byteRate)
        appendUInt16LE(blockAlign)
        appendUInt16LE(bitsPerSample)
        appendString("data")
        appendUInt32LE(dataSize)

        for sample in samples {
            let clamped = max(-1.0, min(1.0, sample))
            let intVal = Int16(clamped * 32767.0)
            var little = intVal.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        return data
    }
}

// MARK: - Ringtone Player Protocol

public protocol AlarmRingtonePlayer: AnyObject {
    var isVibrationIntensitySupported: Bool { get }
    func isSystemDefaultAlarmRingtoneAvailable() -> Bool
    func playAlarmRingtone(ringtone: Alarm.Ringtone, volumeIncreaseSeconds: Int)
    func playAlarmRingtone(alarmRingtoneUri: String, volumeIncreaseSeconds: Int)
    func playAlarmRingtonePreview(ringtone: Alarm.Ringtone, onPreviewCompleted: @escaping (Bool) -> Void)
    func playAlarmRingtonePreview(alarmRingtoneUri: String, onPreviewCompleted: @escaping (Bool) -> Void)
    func startVibration(intensityPercentage: Int, delaySeconds: Int)
    func vibrateOnce(intensityPercentage: Int)
    func stop()
    func onDestroy()
}

// MARK: - AVAudioSession / AVAudioPlayer Implementation

public final class AVAudioAlarmRingtonePlayer: NSObject, AlarmRingtonePlayer, AVAudioPlayerDelegate {
    private var audioPlayer: AVAudioPlayer?
    private var previewPlayer: AVAudioPlayer?
    private var rampTimer: Timer?
    private var vibrationTimer: Timer?
    private var previewCompletion: ((Bool) -> Void)?
    private var currentVolumeTarget: Float = 1.0
    private let vibration = SystemVibrationHelper()

    public var isVibrationIntensitySupported: Bool { true }

    public override init() {
        super.init()
    }

    public func isSystemDefaultAlarmRingtoneAvailable() -> Bool {
        true
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.duckOthers])
        try? session.setActive(true)
    }

    private func resolveAudioData(for ringtone: Alarm.Ringtone, customUri: String?) -> Data? {
        if ringtone == .customSound, let customUri {
            if let url = URL(string: customUri), FileManager.default.fileExists(atPath: url.path) {
                if let data = try? Data(contentsOf: url) {
                    return data
                }
            }
        }
        return RingtoneAudioSynthesizer.synthesizeWAVData(for: ringtone)
    }

    public func playAlarmRingtone(ringtone: Alarm.Ringtone, volumeIncreaseSeconds: Int) {
        guard let data = resolveAudioData(for: ringtone, customUri: nil) else { return }
        playData(data, volumeIncreaseSeconds: volumeIncreaseSeconds)
    }

    public func playAlarmRingtone(alarmRingtoneUri: String, volumeIncreaseSeconds: Int) {
        guard let data = resolveAudioData(for: .customSound, customUri: alarmRingtoneUri) else {
            playAlarmRingtone(ringtone: .gentleGuitar, volumeIncreaseSeconds: volumeIncreaseSeconds)
            return
        }
        playData(data, volumeIncreaseSeconds: volumeIncreaseSeconds)
    }

    private func playData(_ data: Data, volumeIncreaseSeconds: Int) {
        configureAudioSession()
        stopAudioOnly()
        do {
            let player = try AVAudioPlayer(data: data)
            player.numberOfLoops = -1
            player.delegate = self
            currentVolumeTarget = 1.0
            if volumeIncreaseSeconds > 0 {
                player.volume = 0.08
            } else {
                player.volume = 1.0
            }
            player.prepareToPlay()
            player.play()
            self.audioPlayer = player

            if volumeIncreaseSeconds > 0 {
                startVolumeRamp(targetDurationSeconds: volumeIncreaseSeconds)
            }
        } catch {
            // Playback failure is non-fatal; session remains managed.
        }
    }

    private func startVolumeRamp(targetDurationSeconds: Int) {
        rampTimer?.invalidate()
        let startVolume: Float = 0.08
        let steps = max(1, targetDurationSeconds * 4)
        let interval = 0.25
        var stepIndex = 0
        rampTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] timer in
            guard let self, let player = self.audioPlayer else {
                timer.invalidate()
                return
            }
            stepIndex += 1
            let progress = min(1.0, Float(stepIndex) / Float(steps))
            player.volume = startVolume + (self.currentVolumeTarget - startVolume) * progress
            if stepIndex >= steps {
                player.volume = self.currentVolumeTarget
                timer.invalidate()
            }
        }
    }

    public func playAlarmRingtonePreview(ringtone: Alarm.Ringtone, onPreviewCompleted: @escaping (Bool) -> Void) {
        guard let data = resolveAudioData(for: ringtone, customUri: nil) else {
            onPreviewCompleted(true)
            return
        }
        playPreviewData(data, onPreviewCompleted: onPreviewCompleted)
    }

    public func playAlarmRingtonePreview(alarmRingtoneUri: String, onPreviewCompleted: @escaping (Bool) -> Void) {
        guard let data = resolveAudioData(for: .customSound, customUri: alarmRingtoneUri) else {
            onPreviewCompleted(true)
            return
        }
        playPreviewData(data, onPreviewCompleted: onPreviewCompleted)
    }

    private func playPreviewData(_ data: Data, onPreviewCompleted: @escaping (Bool) -> Void) {
        configureAudioSession()
        previewPlayer?.stop()
        previewCompletion = onPreviewCompleted
        do {
            let player = try AVAudioPlayer(data: data)
            player.numberOfLoops = 0
            player.delegate = self
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            previewPlayer = player
        } catch {
            previewCompletion = nil
            onPreviewCompleted(true)
        }
    }

    public func startVibration(intensityPercentage: Int, delaySeconds: Int) {
        guard areVibrationsEnabled(intensityPercentage: intensityPercentage) else { return }
        vibrationTimer?.invalidate()
        let fire: () -> Void = { [weak self] in
            self?.vibration.startPattern(intensityPercentage: intensityPercentage, repeating: true)
        }
        if delaySeconds > 0 {
            vibrationTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(delaySeconds), repeats: false) { _ in
                fire()
            }
        } else {
            fire()
        }
    }

    public func vibrateOnce(intensityPercentage: Int) {
        guard areVibrationsEnabled(intensityPercentage: intensityPercentage) else { return }
        vibration.vibrateOnce(intensityPercentage: intensityPercentage)
    }

    private func stopAudioOnly() {
        rampTimer?.invalidate()
        rampTimer = nil
        audioPlayer?.stop()
        audioPlayer = nil
    }

    public func stop() {
        stopAudioOnly()
        previewPlayer?.stop()
        previewPlayer = nil
        previewCompletion = nil
        vibrationTimer?.invalidate()
        vibrationTimer = nil
        vibration.stop()
    }

    public func onDestroy() {
        stop()
    }

    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if player === previewPlayer {
            let completion = previewCompletion
            previewCompletion = nil
            previewPlayer = nil
            completion?(!flag)
        }
    }
}

/// Helper to drive haptic/vibration patterns mapped to intensity percentage.
public final class SystemVibrationHelper {
    private var timer: Timer?

    public init() {}

    public func startPattern(intensityPercentage: Int, repeating: Bool) {
        stop()
        let clamped = Float(max(0, min(100, intensityPercentage))) / 100.0
        let impact = UIImpactFeedbackGenerator(style: clamped < 0.34 ? .light : (clamped < 0.67 ? .medium : .heavy))
        impact.prepare()
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        impact.impactOccurred(intensity: CGFloat(max(0.1, clamped)))
        guard repeating else { return }
        let interval = max(0.35, 1.15 - Double(clamped) * 0.7)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            impact.impactOccurred(intensity: CGFloat(max(0.1, clamped)))
        }
    }

    public func vibrateOnce(intensityPercentage: Int) {
        let clamped = Float(max(0, min(100, intensityPercentage))) / 100.0
        let impact = UIImpactFeedbackGenerator(style: clamped < 0.34 ? .light : (clamped < 0.67 ? .medium : .heavy))
        impact.impactOccurred(intensity: CGFloat(max(0.1, clamped)))
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - RingtonePreviewController

public final class RingtonePreviewController {
    private let alarmRingtonePlayer: AlarmRingtonePlayer
    public let playingRingtoneBox = ObservableBox<Alarm.Ringtone?>(nil)

    public init(alarmRingtonePlayer: AlarmRingtonePlayer) {
        self.alarmRingtonePlayer = alarmRingtonePlayer
    }

    public var playingRingtone: Alarm.Ringtone? {
        playingRingtoneBox.value
    }

    public var playingRingtonePublisher: AnyPublisher<Alarm.Ringtone?, Never> {
        playingRingtoneBox.publisher
    }

    public var isVibrationIntensitySupported: Bool {
        alarmRingtonePlayer.isVibrationIntensitySupported
    }

    public func getAvailableRingtones() -> [Alarm.Ringtone] {
        let isSystemDefaultAvailable = alarmRingtonePlayer.isSystemDefaultAlarmRingtoneAvailable()
        return Alarm.Ringtone.allCases.filter { $0 != .systemDefault || isSystemDefaultAvailable }
    }

    public func toggle(
        ringtone: Alarm.Ringtone,
        customRingtoneUri: String?,
        onPlaybackError: @escaping () -> Void
    ) {
        if playingRingtoneBox.value == ringtone {
            stop()
            return
        }

        playingRingtoneBox.value = ringtone

        let onPreviewCompleted: (Bool) -> Void = { [weak self] hasErrorOccurred in
            self?.playingRingtoneBox.value = nil
            if hasErrorOccurred {
                onPlaybackError()
            }
        }

        if ringtone == .customSound, let customRingtoneUri {
            alarmRingtonePlayer.playAlarmRingtonePreview(
                alarmRingtoneUri: customRingtoneUri,
                onPreviewCompleted: onPreviewCompleted
            )
        } else {
            alarmRingtonePlayer.playAlarmRingtonePreview(
                ringtone: ringtone,
                onPreviewCompleted: onPreviewCompleted
            )
        }
    }

    public func previewVibration(intensityPercentage: Int) {
        alarmRingtonePlayer.vibrateOnce(intensityPercentage: intensityPercentage)
    }

    public func stop() {
        alarmRingtonePlayer.stop()
        playingRingtoneBox.value = nil
    }

    public func release() {
        alarmRingtonePlayer.onDestroy()
        playingRingtoneBox.value = nil
    }
}

// MARK: - RingingSession

public final class RingingSession {
    public let alarm: Alarm
    private let alarmRingtonePlayer: AlarmRingtonePlayer
    private let alarmMuteController: AlarmMuteController
    private let alarmVolumeController: AlarmVolumeController
    private var isStopped = false
    private let lock = NSLock()

    private init(
        alarm: Alarm,
        alarmRingtonePlayer: AlarmRingtonePlayer,
        alarmMuteController: AlarmMuteController,
        alarmVolumeController: AlarmVolumeController
    ) {
        self.alarm = alarm
        self.alarmRingtonePlayer = alarmRingtonePlayer
        self.alarmMuteController = alarmMuteController
        self.alarmVolumeController = alarmVolumeController
    }

    public func start() {
        alarmMuteController.start(
            stopRinging: { [weak self] in
                self?.alarmRingtonePlayer.stop()
            },
            resumeRinging: { [weak self] in
                self?.play()
            }
        )
        alarmVolumeController.start(alarm: alarm)
        play()
    }

    public func stop() {
        lock.lock()
        if isStopped {
            lock.unlock()
            return
        }
        isStopped = true
        lock.unlock()

        alarmMuteController.stop()
        alarmRingtonePlayer.stop()
        alarmRingtonePlayer.onDestroy()
        alarmVolumeController.stop()
    }

    private func play() {
        lock.lock()
        let stopped = isStopped
        lock.unlock()
        if stopped { return }

        if alarm.ringtone == .customSound {
            if let customUri = alarm.customRingtoneUriString {
                alarmRingtonePlayer.playAlarmRingtone(
                    alarmRingtoneUri: customUri,
                    volumeIncreaseSeconds: alarm.gentleWakeUpDurationInSeconds
                )
            } else {
                alarmRingtonePlayer.playAlarmRingtone(
                    ringtone: .gentleGuitar,
                    volumeIncreaseSeconds: alarm.gentleWakeUpDurationInSeconds
                )
            }
        } else {
            alarmRingtonePlayer.playAlarmRingtone(
                ringtone: alarm.ringtone,
                volumeIncreaseSeconds: alarm.gentleWakeUpDurationInSeconds
            )
        }

        if areVibrationsEnabled(intensityPercentage: alarm.vibrationIntensityPercentage) {
            alarmRingtonePlayer.startVibration(
                intensityPercentage: alarm.vibrationIntensityPercentage,
                delaySeconds: alarm.gentleWakeUpDurationInSeconds
            )
        }
    }

    public final class Factory {
        private let playerFactory: () -> AlarmRingtonePlayer
        private let alarmMuteController: AlarmMuteController
        private let alarmVolumeController: AlarmVolumeController

        public init(
            playerFactory: @escaping () -> AlarmRingtonePlayer,
            alarmMuteController: AlarmMuteController,
            alarmVolumeController: AlarmVolumeController
        ) {
            self.playerFactory = playerFactory
            self.alarmMuteController = alarmMuteController
            self.alarmVolumeController = alarmVolumeController
        }

        public func create(alarm: Alarm) -> RingingSession {
            RingingSession(
                alarm: alarm,
                alarmRingtonePlayer: playerFactory(),
                alarmMuteController: alarmMuteController,
                alarmVolumeController: alarmVolumeController
            )
        }
    }
}
