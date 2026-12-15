import AVFoundation
import SwiftUI

/// Calm spoken guidance using voices already on the device.
@MainActor
final class Voice {
    // Opening a page, polling for silence and stopping unused speech must
    // never bring up the audio service or enumerate voices.
    private var synthesizer: AVSpeechSynthesizer?
    private lazy var english = AVSpeechSynthesisVoice(language: "en-US")

    var isSpeaking: Bool { synthesizer?.isSpeaking == true }

    func say(_ text: String, rate: Double) {
        stop()
        #if os(iOS)
        // Guidance was asked for, so it plays even with the silent switch on,
        // and lowers other audio instead of stopping it.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        #endif
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = english
        utterance.rate = Float(min(max(rate, 0.3), 0.6))
        utterance.postUtteranceDelay = 0.1
        let speaker = synthesizer ?? AVSpeechSynthesizer()
        synthesizer = speaker
        speaker.speak(utterance)
    }

    func stop() {
        if let synthesizer, synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }
}
