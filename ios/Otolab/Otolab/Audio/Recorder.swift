// Recorder.swift — "record a take": writes the mic (if open) to an .m4a in the
// app's Documents folder so takes can be compared later, and listed in Files.

import Foundation
import AVFoundation

final class TakeRecorder {
    private var file: AVAudioFile?
    private let engine: AVAudioEngine
    private(set) var url: URL?
    private(set) var recording = false

    init(engine: AVAudioEngine) { self.engine = engine }

    static var takesFolder: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Takes", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private var tapsMixer = false

    /// With the mic open, the mic analyzer forwards its input buffers here (one
    /// tap per bus); otherwise the mixed backing is recorded so a sung take over
    /// the speaker still leaves a timestamped file.
    func start(name: String, micFormat: AVAudioFormat?) throws {
        guard !recording else { return }
        let fmt = micFormat ?? engine.mainMixerNode.outputFormat(forBus: 0)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let u = Self.takesFolder.appendingPathComponent("\(name) \(stamp).caf")
        file = try AVAudioFile(forWriting: u, settings: fmt.settings)
        url = u
        if micFormat == nil {
            engine.mainMixerNode.installTap(onBus: 0, bufferSize: 4096, format: fmt) { [weak self] buf, _ in
                try? self?.file?.write(from: buf)
            }
            tapsMixer = true
        }
        recording = true
    }
    func write(_ buffer: AVAudioPCMBuffer) { if recording, !tapsMixer { try? file?.write(from: buffer) } }
    func stop() {
        guard recording else { return }
        if tapsMixer { engine.mainMixerNode.removeTap(onBus: 0); tapsMixer = false }
        file = nil
        recording = false
    }
    static func listTakes() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: takesFolder, includingPropertiesForKeys: [.creationDateKey]))?.sorted { $0.lastPathComponent > $1.lastPathComponent } ?? []
    }
}
