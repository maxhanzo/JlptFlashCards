import SwiftUI
import JLPTDomain

struct PracticeView: View {
    @ObservedObject private var viewModel: PracticeViewModel
    let collectionTitle: String
    let onStop: () -> Void
    let onReport: () -> Void
    let onResult: (SessionResult) -> Void

    init(viewModel: PracticeViewModel, collectionTitle: String, onStop: @escaping () -> Void, onReport: @escaping () -> Void, onResult: @escaping (SessionResult) -> Void) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        self.collectionTitle = collectionTitle
        self.onStop = onStop; self.onReport = onReport; self.onResult = onResult
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading:
                ProgressView()
            case .failed(let message):
                ContentUnavailableView("Practice unavailable", systemImage: "mic.slash", description: Text(message))
            case .loaded(let presentation):
                VStack(spacing: 16) {
                    HStack {
                        Text("\(presentation.progress)/\(presentation.actualTarget)")
                        Spacer()
                        Text(time(presentation.roundRemaining))
                    }
                    .font(.headline)
                    ProgressView(value: Double(presentation.progress), total: Double(max(1, presentation.actualTarget)))
                    if let word = presentation.word {
                        VStack(spacing: 12) {
                            if let feedback = presentation.feedback {
                                Text(feedbackTitle(feedback))
                                    .font(.headline)
                                if let reading = word.reading { Text(reading).font(.title3) }
                                Text(word.writtenForm).font(.largeTitle)
                                Text(word.englishMeaning).font(.title3)
                                #if DEBUG
                                diagnosticFeedbackDetails
                                #endif
                            } else {
                                Text(word.englishMeaning).font(.largeTitle)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 280)
                        .padding()
                        .background(cardColor(presentation.feedback))
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                    }
                    if presentation.phase == .prepared {
                        Button(action: viewModel.start) {
                            Label("Start", systemImage: "mic.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("practice-microphone-start")
                    } else {
                        switch viewModel.captureState {
                        case .listening:
                            HStack(spacing: 6) {
                                ForEach(0..<3, id: \.self) { index in
                                    Circle()
                                        .fill(.blue)
                                        .frame(width: 8, height: 8)
                                        .scaleEffect(1 + CGFloat(viewModel.inputLevel) * CGFloat(index + 1) * 0.7)
                                }
                                Text("Listening…")
                            }
                            .accessibilityLabel("Listening, microphone level \(Int(viewModel.inputLevel * 100)) percent")
                            #if DEBUG
                            diagnosticHeardLabel
                            #endif
                        case .starting:
                            Text("Starting microphone…")
                                .foregroundStyle(.secondary)
                            #if DEBUG
                            diagnosticHeardLabel
                            #endif
                        case .interrupted:
                            Text("Microphone interrupted")
                                .foregroundStyle(.red)
                        case .unavailable:
                            Text("Microphone unavailable")
                                .foregroundStyle(.red)
                        case .ready:
                            Text("Microphone ready")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let captureMessage = viewModel.captureMessage {
                        Text(captureMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button("Retry microphone") { viewModel.retryCapture() }
                    }
                    HStack {
                        Button("Stop", role: .destructive) { viewModel.stop(); onStop() }
                        Button("Report") { viewModel.pauseForReport(); onReport() }
                    }
                    if presentation.feedback != nil {
                        if presentation.feedback == .firstMiss || presentation.feedback == .secondMiss {
                            Button(viewModel.feedbackReplayLabel) { viewModel.replayFeedback() }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("practice-replay-reading")
                            if viewModel.feedbackRecording != nil {
                                Button("Hear my attempt") { viewModel.hearAttempt() }
                                    .buttonStyle(.bordered)
                                    .accessibilityIdentifier("practice-hear-attempt")
                            } else {
                                Button("No attempt recorded") {}
                                    .buttonStyle(.bordered)
                                    .disabled(true)
                                    .accessibilityIdentifier("practice-hear-attempt-unavailable")
                            }
                            Button("I said this") { viewModel.saidThis() }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("practice-said-this")
                            Button("Next") { viewModel.nextFeedback() }
                                .buttonStyle(.borderedProminent)
                                .accessibilityIdentifier("practice-feedback-next")
                        } else {
                            Button("I said this") { viewModel.saidThis() }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("practice-said-this")
                        }
                    }
                }
                .padding()
                .onChange(of: presentation.result) { _, result in
                    if let result { onResult(result) }
                }
            }
        }
        .navigationTitle(collectionTitle)
    }

    private func time(_ value: TimeInterval) -> String {
        let seconds = max(0, Int(value.rounded(.down)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func feedbackTitle(_ feedback: PracticePresentation.Feedback) -> String {
        switch feedback { case .correct: return "Correct"; case .firstMiss: return "Review"; case .secondMiss: return "More practice" }
    }

    private func cardColor(_ feedback: PracticePresentation.Feedback?) -> Color {
        switch feedback { case .correct?: return .green.opacity(0.2); case .firstMiss?: return .yellow.opacity(0.25); case .secondMiss?: return .red.opacity(0.2); default: return .white }
    }

    #if DEBUG
    private var diagnosticHeardLabel: some View {
        Text("Heard: \(viewModel.speechDiagnostic.heard)")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    private var diagnosticFeedbackDetails: some View {
        let evaluated = viewModel.speechDiagnostic.evaluated ?? "—"
        let expected = viewModel.speechDiagnostic.expected ?? "—"
        let decision = viewModel.speechDiagnostic.decision ?? "—"
        return VStack(alignment: .leading, spacing: 4) {
            Text("Heard: \(viewModel.speechDiagnostic.heard)")
            Text("Evaluated: \(evaluated)")
            Text("Expected: \(expected)")
            Text("Decision: \(decision)")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    #endif
}
