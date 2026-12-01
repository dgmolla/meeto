import AVFoundation

/// Speaks tutor and prompt lines aloud, because pre-readers cannot read well.
/// Audio is on-device text-to-speech in v0. The audio source for later is open (see the architecture doc).
final class Speaker {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()
    var enabled = true

    init() {
        // Speech is core for pre-readers, so it plays even when the ring/silent switch is on.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func say(_ text: String) {
        guard enabled else { return }
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.rate = 0.42
        u.pitchMultiplier = 1.1
        synth.speak(u)
    }
}
