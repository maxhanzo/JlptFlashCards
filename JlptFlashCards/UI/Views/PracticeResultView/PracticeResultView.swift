import SwiftUI
import JLPTDomain

struct PracticeResultView: View {
    let result: SessionResult
    var saveMessage: String? = nil
    var onRetry: (() -> Void)? = nil
    var onExit: (() -> Void)? = nil
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Text(title).font(.largeTitle)
            HStack {
                metric("Total cards", value: "\(result.totalCards)")
                metric("Number of right answers", value: "\(result.numberOfRightAnswers)")
                metric("Elapsed Time", value: time(result.elapsedActiveDuration))
            }
            Button("Close", action: onClose)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("practice-result-close")
            if let saveMessage {
                Text(saveMessage).foregroundStyle(.red)
                Button("Retry save", action: { onRetry?() })
                Button("Exit", role: .cancel, action: { onExit?() })
            }
        }
        .padding()
        .navigationTitle("Result")
    }

    private var title: String {
        switch result.outcome { case .perfect: return "Perfect round"; case .passed: return "Round passed"; case .timedOut: return "Time’s up"; case .stoppedEarly: return "Round stopped"; case .completedNotPassed: return "Practice complete" }
    }

    private func metric(_ title: String, value: String) -> some View {
        VStack { Text(title).font(.caption); Text(value).font(.title2) }
            .frame(maxWidth: .infinity)
    }

    private func time(_ value: TimeInterval) -> String {
        let seconds = max(0, Int(value.rounded(.down)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
