import LiteracyKit
import SwiftUI

/// A ringing alarm's cards (012-alarm-practice, stories 2 and 3), drawn with word practice's card views. The kit's
/// `AlarmChallenge` decides every card and count. This view shows them and the cards that snoozes added, forwards
/// snooze, and closes when the alarm stops. The alarm is silent while the cards are answered. There is no way to give
/// up: Close only leaves the screen, and the alarm rings again a minute later.
struct AlarmChallengeView: View {
    let alarms: AlarmServices
    let services: AppServices
    let onClose: () -> Void
    @AppStorage(DebugMode.key) private var debugMode = false

    var body: some View {
        NavigationStack {
            Group {
                if let challenge = alarms.coordinator.challenge {
                    cards(challenge)
                } else {
                    ProgressView().frame(maxHeight: .infinity)   // the ring is still being handled
                }
            }
            .navigationTitle("Answer to stop the alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", action: onClose) } }
        }
        .onChange(of: alarms.coordinator.challenge == nil) { _, stopped in if stopped { onClose() } }
        .onDisappear { services.speaker.stop() }
    }

    private func cards(_ challenge: AlarmChallenge) -> some View {
        VStack(spacing: 0) {
            Text("Right answers to go: \(challenge.needed)").font(.headline).padding(.top, 8)
                .accessibilityIdentifier("alarm-left")
            if challenge.added > 0 {
                Text("+\(challenge.added) for snoozing or stopping").font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("alarm-added")
            }
            if debugMode, let ms = challenge.firstCardMs {
                Text("first card \(ms) ms").font(.caption2.monospaced())
                    .accessibilityIdentifier("timings")
                    .accessibilityValue("firstCard=\(ms)")
            }
            switch challenge.session.state {
            case .asking:
                if let card = challenge.session.card {
                    CardScreen(session: challenge.session, answers: CardAnswers(challenge), card: card, services: services)
                        .controlSize(.extraLarge)
                        .id(card.id)
                        .task(id: card.id) { await alarms.coordinator.cardShown() }
                } else if let part = challenge.session.partCard {
                    PartCardScreen(session: challenge.session, answers: CardAnswers(challenge), part: part)
                        .controlSize(.extraLarge).id(part.part)
                }
            default:
                ProgressView().frame(maxHeight: .infinity)
            }
            Button("Snooze 9 minutes, 5 more cards", systemImage: "zzz") {
                Task { await alarms.coordinator.snooze() }
            }
            .buttonStyle(.bordered).controlSize(.large).lineLimit(nil).fixedSize(horizontal: false, vertical: true).padding()
            .accessibilityIdentifier("alarm-snooze")
        }
    }
}
