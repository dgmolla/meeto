import AVFoundation
import os
import UIKit
import MeadowEngine

/// Speaks tutor and prompt lines aloud, because pre-readers cannot read well.
/// Once Bee's recorded voice is live, a line whose every sentence has a clip plays them; any other line is read by on-device text-to-speech,
/// using the best English voice installed (premium and enhanced voices are the family's download in iOS Settings; the system
/// default voice is used only when no English voice is installed). Nothing is fetched or generated on the phone.
/// The audio session is active only while speaking, so other audio is not ducked for the whole app lifetime.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()
    var enabled = true

    private var chosenVoice: AVSpeechSynthesisVoice?
    private var voiceIsChosen = false

    override init() {
        super.init()
        synth.delegate = self
        // VoiceOver started while a card was reading: it speaks the screen itself, so Bee stops.
        NotificationCenter.default.addObserver(forName: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            if UIAccessibility.isVoiceOverRunning, self?.readsOnItsOwn == true { self?.stop() }
        }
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
    /// True from the first sound of a line to its last, or to the cut that ends it.
    private(set) var isSpeaking = false
    /// True while the line Bee is reading was started by a card arriving, not by a tap: the speaker dot shows its ring then.
    private(set) var readsOnItsOwn = false
    static let stateDidChange = Notification.Name("MeadowSpeakerStateDidChange")
    private func report(_ speaking: Bool) {
        isSpeaking = speaking
        if !speaking { readsOnItsOwn = false }
        NotificationCenter.default.post(name: Self.stateDidChange, object: nil)
        onSpeakingChange?(speaking)
    }

    /// The key of the card that last read itself on arrival. A layout swap (`ViewThatFits` at a text size change or an iPad rotation)
    /// rebuilds a speaker dot that may read, and the key keeps that rebuilt dot from reading its card again. A sheet is held back by `reads`, not by this.
    private var lastArrivalKey: String?

    /// A launch with `-uitest-voiceover` stands in for VoiceOver (debug builds only).
    static var voiceOverIsOn: Bool {
        #if DEBUG
        if LaunchOptions.current.voiceOver { return true }
        #endif
        return UIAccessibility.isVoiceOverRunning
    }

    /// True while a right answer's card is held on screen: that card is the question the child just answered, and Bee would read it over the chime.
    var holdsArrivals = false

    /// A card that has just settled reads itself, unless VoiceOver is on (it reads the screen its own way, and two voices talk over each other) or a right answer is held (the card on screen is the one just answered).
    func readOnArrival(key: String, text: String) {
        guard !Self.voiceOverIsOn, !holdsArrivals, key != lastArrivalKey else { return }
        lastArrivalKey = key
        ArrivalLog.shared.record(text)
        say(text)
        readsOnItsOwn = isSpeaking
        NotificationCenter.default.post(name: Self.stateDidChange, object: nil)
    }

    /// A new session or placement starts with no card read yet, so its first card reads even when it repeats the last one's key.
    func forgetArrivals() { lastArrivalKey = nil }

    private let clips = SpokenClips.bundled
    /// Plays Bee's clips instead of the phone voice; see `SpokenClips.recordedVoiceIsLive`.
    var recordedVoice = SpokenClips.recordedVoiceIsLive
    private let log = Logger(subsystem: "com.dgmolla.meadow", category: "speaker")
    private var player: AVAudioPlayer?
    /// The success cue, played in the session Bee's voice uses. Kept apart from `player` so a cue never reads as a line of speech.
    private var cuePlayer: AVAudioPlayer?
    private var segments: [SpeechSegment] = []
    private var next = 0
    /// Bumped by every new line, so a clip or utterance that ends after being cut off cannot move the line that replaced it.
    private var generation = 0
    private var currentUtterance: AVSpeechUtterance?
    /// The rest of the clips of a joined sentence (numbers and template pieces), played one after another before the sentence counts as done.
    private var pendingPieces: [AVAudioPlayer] = []
    /// The words of the joined sentence being played, for the phone voice to read whole if a later clip will not start.
    private var joinedSentence = ""

    /// One sentence at a time with a pause after each (longer after a clip, as the clips' pace assumes) so a line breathes instead of running on. Clips play only when the
    /// recorded voice is on and every sentence has one; otherwise the phone's voice reads the whole line.
    func say(_ text: String) {
        readsOnItsOwn = false
        start(clips.segments(for: text, recorded: recordedVoice))
    }

    private func start(_ parts: [SpeechSegment]) {
        guard enabled, !parts.isEmpty else { return }
        report(true)
        // Speech plays even when the ring/silent switch is on, since it is core for pre-readers.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        player?.stop(); player = nil
        synth.stopSpeaking(at: .immediate)
        currentUtterance = nil
        pendingPieces = []
        generation += 1
        segments = parts; next = 0
        advance(generation)
    }

    /// Plays one beat of a walkthrough now: the clips that say it, or the phone's voice when it has none. Whatever Bee was saying is cut off,
    /// so a beat that starts late never runs under the one after it. The page's own clock decides when a beat starts.
    func playBeat(files: [String], sentence: String) {
        guard enabled, !sentence.isEmpty else { return }
        let segment: SpeechSegment
        // Clips play only while the recorded voice is on, as `say` does; otherwise the phone's voice reads the line.
        if !recordedVoice || files.isEmpty { segment = .text(sentence) }
        else if files.count == 1 { segment = .clip(sentence: sentence, file: files[0]) }
        else { segment = .joined(sentence: sentence, files: files) }
        start([segment])
    }

    /// Stops Bee, then plays one success cue from the bundle at once. The session is the one Bee's voice plays in, so the silent switch does not mute it;
    /// the grown-up Sounds switch does (checked by the caller). A cue that will not play is skipped.
    @discardableResult
    func playCue(file: String) -> Bool {
        guard enabled || LaunchOptions.current.cueAudio, let url = Bundle.main.url(forResource: file, withExtension: "wav") else { return false }
        stop()
        cuePlayer?.stop(); cuePlayer = nil
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        guard let p = try? AVAudioPlayer(contentsOf: url) else { release(generation); return false }
        p.delegate = self
        cuePlayer = p
        if !p.play() { cuePlayer = nil; release(generation); return false }
        return true
    }

    /// Stops Bee mid-word, at once. A line cut off never reports its end, so the end is reported here.
    func stop() {
        guard isSpeaking else { return }
        generation += 1
        player?.stop(); player = nil
        pendingPieces = []
        synth.stopSpeaking(at: .immediate)
        currentUtterance = nil
        segments = []; next = 0
        report(false)
        release(generation)
    }

    private func advance(_ gen: Int) {
        guard gen == generation else { return }
        guard next < segments.count else {
            report(false)
            release(gen)
            return
        }
        let segment = segments[next]; next += 1
        switch segment {
        case .clip(let sentence, let file):
            if let url = clips.url(forFile: file), let p = try? AVAudioPlayer(contentsOf: url) {
                p.delegate = self
                if p.play() { player = p; log.info("clip \(file, privacy: .public)"); return }
            }
            // A clip that will not play must not leave Bee silent.
            speakWithPhoneVoice(sentence, gen)
        case .joined(let sentence, let files):
            // Open every clip first: a sentence with one clip unreadable is read whole by the phone voice, never with a hole in it or a wrong number.
            let players = files.compactMap { clips.url(forFile: $0) }.compactMap { try? AVAudioPlayer(contentsOf: $0) }
            guard players.count == files.count, let first = players.first else { speakWithPhoneVoice(sentence, gen); return }
            // Prepared before the first one plays, so no clip adds start-up delay to the gap between two of them.
            players.forEach { $0.delegate = self; $0.prepareToPlay() }
            pendingPieces = Array(players.dropFirst()); joinedSentence = sentence
            if first.play() { player = first } else { pendingPieces = []; speakWithPhoneVoice(sentence, gen) }
        case .text(let sentence):
            speakWithPhoneVoice(sentence, gen)
        }
    }

    private func speakWithPhoneVoice(_ sentence: String, _ gen: Int) {
        let u = AVSpeechUtterance(string: sentence)
        log.info("phone voice")
        u.voice = voice
        u.rate = 0.48   // just under the system default of 0.5
        u.pitchMultiplier = 1.03
        u.preUtteranceDelay = next == 1 ? 0.1 : 0
        currentUtterance = u
        synth.speak(u)
    }

    private func finishedSegment() {
        let gen = generation
        let more = next < segments.count
        var pause = 0.0
        if more {
            switch segments[next - 1] {
            case .clip, .joined: pause = SpokenClips.sentencePause
            case .text: pause = 0.2
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + pause) { [weak self] in self?.advance(gen) }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if player === cuePlayer { cuePlayer = nil; release(generation); return }
        guard player === self.player else { return }
        self.player = nil
        if !pendingPieces.isEmpty {
            let gen = generation
            DispatchQueue.main.asyncAfter(deadline: .now() + SpokenClips.pieceGap) { [weak self] in
                guard let self, gen == self.generation, !self.pendingPieces.isEmpty else { return }
                let next = self.pendingPieces.removeFirst()
                if next.play() { self.player = next } else {
                    // Part of the sentence was already said, so the phone voice says all of it rather than leave a hole where a number was.
                    self.pendingPieces = []; self.speakWithPhoneVoice(self.joinedSentence, gen)
                }
            }
            return
        }
        finishedSegment()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if utterance === currentUtterance { currentUtterance = nil; finishedSegment() }
    }

    /// Deactivate once nothing is speaking, so other audio is not left ducked. A line that began in the meantime owns the session.
    private func release(_ gen: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self, gen == self.generation, self.player == nil, self.cuePlayer == nil, !self.synth.isSpeaking else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

/// What the last card that read itself said, for the UI tests to see (shown only in debug builds, as `beeReadsOnArrival`).
final class ArrivalLog: ObservableObject {
    static let shared = ArrivalLog()
    @Published private(set) var last: String?
    @Published private(set) var count = 0
    func record(_ text: String) { last = text; count += 1 }
}
