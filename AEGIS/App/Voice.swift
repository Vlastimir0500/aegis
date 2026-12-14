import AVFoundation
import SwiftUI

/// Calm spoken guidance using voices already on the device.
@MainActor
final class Voice {
    private let synthesizer = AVSpeechSynthesizer()
    private let english = AVSpeechSynthesisVoice(language: "en-US")

    var isSpeaking: Bool { synthesizer.isSpeaking }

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
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }
}
