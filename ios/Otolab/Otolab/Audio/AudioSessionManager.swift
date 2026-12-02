// AudioSessionManager.swift — the AVAudioSession rules from the deep dive:
// .playback when the mic is off (stereo, loud, no voice processing);
// .playAndRecord only while "check my notes" is on; headphones keep the mic
// open, the built-in speaker closes it (feedback); Bluetooth gets a latency
// disclosure; interruptions and route changes stop playback cleanly.

import Foundation
import AVFoundation
import Observation

@Observable
final class AudioSessionManager {
    enum Output: String { case speaker, wiredHeadphones, bluetooth, airPlay, unknown }
    private(set) var output: Output = .speaker
    private(set) var micAllowedByRoute = false   // mic can stay open only off-speaker
    private(set) var bluetoothLatencyWarning = false
    private(set) var interrupted = false
    private(set) var outputLatencyMs: Double = 0
    var onInterruption: (() -> Void)?
    var onRouteChange: (() -> Void)?

    private let session = AVAudioSession.sharedInstance()

    init() {
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshRoute(); self?.onRouteChange?()
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began { self.interrupted = true; self.onInterruption?() } else { self.interrupted = false }
        }
        refreshRoute()
    }

    /// Playback only: full-quality stereo output, mic closed.
    func configurePlayback() throws {
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)
        refreshRoute()
    }

    /// Mic on: play-and-record, measurement mode (no voice processing / AGC),
    /// Bluetooth A2DP allowed for output, speaker default so a phone on a stand still works.
    func configurePlayAndRecord() throws {
        try session.setCategory(.playAndRecord, mode: .measurement,
                                options: [.defaultToSpeaker, .allowBluetoothA2DP, .allowAirPlay])
        try session.setPreferredIOBufferDuration(0.01)
        try session.setActive(true)
        refreshRoute()
    }

    func deactivate() { try? session.setActive(false, options: .notifyOthersOnDeactivation) }

    private func refreshRoute() {
        let outs = session.currentRoute.outputs.map(\.portType)
        if outs.contains(.headphones) || outs.contains(.usbAudio) || outs.contains(.lineOut) { output = .wiredHeadphones }
        else if outs.contains(.bluetoothA2DP) || outs.contains(.bluetoothHFP) || outs.contains(.bluetoothLE) { output = .bluetooth }
        else if outs.contains(.airPlay) { output = .airPlay }
        else if outs.contains(.builtInSpeaker) || outs.contains(.builtInReceiver) { output = .speaker }
        else { output = .unknown }
        micAllowedByRoute = output == .wiredHeadphones || output == .bluetooth
        outputLatencyMs = (session.outputLatency + session.inputLatency + session.ioBufferDuration) * 1000
        bluetoothLatencyWarning = output == .bluetooth
    }

    /// Current output volume 0…1 (for the ≤60 % default + warning).
    var outputVolume: Double { Double(session.outputVolume) }
    var isHeadphones: Bool { output == .wiredHeadphones || output == .bluetooth }

    static func requestMicPermission(_ done: @escaping (Bool) -> Void) {
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission { ok in DispatchQueue.main.async { done(ok) } }
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission { ok in DispatchQueue.main.async { done(ok) } }
        }
    }
    static var micPermissionGranted: Bool {
        if #available(iOS 17.0, *) { return AVAudioApplication.shared.recordPermission == .granted }
        return AVAudioSession.sharedInstance().recordPermission == .granted
    }
}
