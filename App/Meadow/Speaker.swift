import AVFoundation
import UIKit
import MeadowEngine

/// Speaks tutor and prompt lines aloud, because pre-readers cannot read well.
/// Audio is on-device text-to-speech in v0, using the best English voice installed (premium and enhanced voices are
/// the family's download in iOS Settings; the system default voice is used only when no English voice is installed).
/// The audio source for later is open (see the architecture doc).
/// The audio session is active only while speaking, so other audio is not ducked for the whole app lifetime.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()
    var enabled = true

    private var chosenVoice: AVSpeechSynthesisVoice?
    private var voiceIsChosen = false

    override init() {
        super.init()
        synth.delegate = self
        // A grown-up may download a better voice in Settings and come straight back: choose again then, not only at launch.
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.voiceIsChosen = false
        }
        if #available(iOS 17, *) {
            NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.voiceIsChosen = false
            }
        }
    }

    /// Cached between voice changes: listing the installed voices is not free.
    private var voice: AVSpeechSynthesisVoice? {
        if !voiceIsChosen {
            let candidates = AVSpeechSynthesisVoice.speechVoices().map { v in
                VoiceCandidate(id: v.identifier, name: v.name, language: v.language, quality: Self.quality(v.quality))
            }
            chosenVoice = SpeechVoice.best(from: candidates).flatMap { AVSpeechSynthesisVoice(identifier: $0.id) }
            voiceIsChosen = true
        }
        return chosenVoice
    }

    private static func quality(_ q: AVSpeechSynthesisVoiceQuality) -> VoiceCandidate.Quality {
        switch q {
        case .premium: return .premium
        case .enhanced: return .enhanced
        default: return .standard
        }
    }

    /// Told when Bee starts speaking a line and when its last sentence ends, whoever asked for it (a tutor line or the
    /// problem's speaker button). A line cut off by another one never reports the end. The session uses it to time how long a child looks.
    var onSpeakingChange: ((Bool) -> Void)?
    private var lastUtterance: AVSpeechUtterance?

    func say(_ text: String) {
        let sentences = SpeechText.sentences(text)
        guard enabled, !sentences.isEmpty else { return }
        onSpeakingChange?(true)
        // Speech plays even when the ring/silent switch is on, since it is core for pre-readers.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        synth.stopSpeaking(at: .immediate)
        // One utterance per sentence with a short pause after each, so a line breathes instead of running on.
        for (i, sentence) in sentences.enumerated() {
            let u = AVSpeechUtterance(string: sentence)
            u.voice = voice
            u.rate = 0.48   // just under the system default of 0.5
            u.pitchMultiplier = 1.03
            if i == 0 { u.preUtteranceDelay = 0.1 }
            if i < sentences.count - 1 { u.postUtteranceDelay = 0.2 }
            lastUtterance = u
            synth.speak(u)
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if utterance === lastUtterance { DispatchQueue.main.async { [weak self] in self?.onSpeakingChange?(false) } }
        release(synthesizer)
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { release(synthesizer) }

    /// Deactivate once nothing is speaking, so other audio is not left ducked.
    private func release(_ synthesizer: AVSpeechSynthesizer) {
        DispatchQueue.main.async {
            if !synthesizer.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }
}
