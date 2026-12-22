import AVFoundation
import SwiftUI

/// Reads the report aloud with the German voice of the phone (offline, nothing leaves the phone).
@MainActor
final class ReportSpeaker: NSObject, ObservableObject {
    @Published private(set) var speaking = false
    private let voice = AVSpeechSynthesizer()
    /// Paragraphs that are not read yet.
    private var left = 0

    override init() {
        super.init()
        voice.delegate = self
    }

    func toggle(_ parts: [String]) {
        if speaking {
            stop()
        } else {
            start(parts)
        }
    }

    func stop() {
        guard speaking else { return }
        speaking = false
        voice.stopSpeaking(at: .immediate)
        release()
    }

    private func start(_ parts: [String]) {
        let texts = parts.map(Self.spoken).filter { !$0.isEmpty }
        guard !texts.isEmpty else { return }
        // also with the silent switch on; music gets quieter meanwhile
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        speaking = true
        left = texts.count
        for text in texts {
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: "de-DE")
            utterance.postUtteranceDelay = 0.35
            voice.speak(utterance)
        }
    }

    private func release() {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    /// One paragraph is over: the last one ends the reading.
    private func finishedOne() {
        guard speaking else { return }
        left -= 1
        guard left <= 0 else { return }
        speaking = false
        release()
    }

    /// Units and signs the way people say them.
    static func spoken(_ text: String) -> String {
        let words: [(String, String)] = [
            ("\u{2212}", "minus "), ("°C", " Grad"), ("km/h", "Kilometer pro Stunde"), ("l/m²", "Liter pro Quadratmeter"),
            ("J/kg", "Joule pro Kilogramm"), ("hPa", "Hektopascal"), (" mm", " Millimeter"), (" cm", " Zentimeter"),
            ("„", ""), ("“", ""), ("Hess/Brezowsky", "Hess und Brezowsky"),
        ]
        var out = text
        for (sign, word) in words { out = out.replacingOccurrences(of: sign, with: word) }
        return out.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension ReportSpeaker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finishedOne() }
    }
}

extension ReportScreen {
    /// Headline, summary and the sections as paragraphs for reading aloud.
    static func spokenParts(_ r: ReportResponse) -> [String] {
        var parts: [String] = [r.schlagzeile, r.titel].compactMap { $0 }.prefix(1).map { $0 }
        parts.append(contentsOf: r.kurzfassung ?? [])
        for section in r.abschnitte {
            let text = (section.absaetze ?? []).joined(separator: " ")
            if !text.isEmpty { parts.append("\(section.titel). \(text)") }
        }
        return parts
    }
}
