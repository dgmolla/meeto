import AVFoundation

/// Speaks tutor and prompt lines aloud, because pre-readers cannot read well.
/// Audio is on-device text-to-speech in v0. The audio source for later is open (see the architecture doc).
/// The audio session is active only while speaking, so other audio is not ducked for the whole app lifetime.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()
    var enabled = true

    override init() {
        super.init()
        synth.delegate = self
    }

    func say(_ text: String) {
        guard enabled else { return }
        // Speech plays even when the ring/silent switch is on, since it is core for pre-readers.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.rate = 0.42
        u.pitchMultiplier = 1.1
        synth.speak(u)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { release(synthesizer) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { release(synthesizer) }

    /// Deactivate once nothing is speaking, so other audio is not left ducked.
    private func release(_ synthesizer: AVSpeechSynthesizer) {
        DispatchQueue.main.async {
            if !synthesizer.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }
}
