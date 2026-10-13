import LiteracyKit
import SwiftUI

/// Speaks `text` in the learning language, or stops it when it is already speaking
/// (010-speak-words FR-001–FR-004, FR-007). `id` tells the speaker which control is playing.
struct SpeakButton: View {
    let services: AppServices
    let text: String
    let id: String

    var body: some View {
        let speaker = services.speaker
        let language = services.languages.language
        let speaking = speaker.speakingID == id
        Button {
            speaker.toggle(text, id: id, in: language)
        } label: {
            Image(systemName: speaking ? "stop.circle.fill" : "speaker.wave.2")
                .frame(minWidth: 32, minHeight: 32)
        }
        .buttonStyle(.borderless)
        .disabled(!speaker.canSpeak(language))
        .accessibilityLabel(speaking ? "Stop speaking" : "Speak")
    }
}

/// Says why the speak buttons are off (010-speak-words FR-010).
struct NoVoiceNotice: View {
    let services: AppServices

    var body: some View {
        if !services.speaker.canSpeak(services.languages.language) {
            Label("No \(services.languages.learningName) voice is installed. Add one in Settings → Accessibility → Spoken Content → Voices.",
                  systemImage: "speaker.slash")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}
