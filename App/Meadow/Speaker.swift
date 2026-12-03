import AVFoundation
import MeadowEngine

/// Speaks tutor and prompt lines aloud, because pre-readers cannot read well.
/// Audio is on-device text-to-speech in v0, with the best English voice installed (premium and enhanced voices are
/// the family's download in iOS Settings; without one the system default voice is used). The audio source for later is open (see the architecture doc).
/// The audio session is active only while speaking, so other audio is not ducked for the whole app lifetime.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()
    var enabled = true

    /// Chosen once: listing the installed voices is not free and the answer does not change while the app runs.
    private lazy var voice: AVSpeechSynthesisVoice? = {
        let all = AVSpeechSynthesisVoice.speechVoices()
        let candidates = all.map { v in
            VoiceCandidate(id: v.identifier, name: v.name, language: v.language, quality: Self.quality(v.quality))
        }
        guard let best = SpeechVoice.best(from: candidates) else { return nil }
        return AVSpeechSynthesisVoice(identifier: best.id)
    }()

    private static func quality(_ q: AVSpeechSynthesisVoiceQuality) -> VoiceCandidate.Quality {
        switch q {
        case .premium: return .premium
        case .enhanced: return .enhanced
        default: return .standard
        }
    }

    override init() {
        super.init()
        synth.delegate = self
    }

    func say(_ text: String) {
        guard enabled, !SpeechText.sentences(text).isEmpty else { return }
        // Speech plays even when the ring/silent switch is on, since it is core for pre-readers.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        synth.stopSpeaking(at: .immediate)
        // One utterance per sentence with a short pause after each, so a line breathes instead of running on.
        let sentences = SpeechText.sentences(text)
        for (i, sentence) in sentences.enumerated() {
            let u = AVSpeechUtterance(string: sentence)
            u.voice = voice
            u.rate = 0.48   // the system default is 0.5; 0.42 was the slow, robotic reading
            u.pitchMultiplier = 1.03
            if i == 0 { u.preUtteranceDelay = 0.1 }
            if i < sentences.count - 1 { u.postUtteranceDelay = 0.2 }
            synth.speak(u)
        }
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
