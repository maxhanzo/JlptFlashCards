import SwiftUI
import JLPTDomain

struct PracticePreparationView: View {
    @StateObject private var viewModel: PracticePreparationViewModel
    let onStart: () -> Void

    init(viewModel: PracticePreparationViewModel, onStart: @escaping () -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onStart = onStart
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle, .loading:
                ProgressView("Preparing round…")
            case .failed(let message):
                ContentUnavailableView("Round unavailable", systemImage: "exclamationmark.triangle", description: Text(message))
            case .loaded(let presentation):
                VStack(spacing: 24) {
                    Text("Ready")
                        .font(.title)
                    if let word = presentation.word {
                        Text(word.englishMeaning)
                            .font(.largeTitle)
                            .multilineTextAlignment(.center)
                            .padding()
                            .frame(maxWidth: .infinity, minHeight: 240)
                            .background(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 24))
                            .shadow(radius: 2)
                    }
                    Text("Microphone ready")
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
        }
        .navigationTitle("Practice")
        .task { viewModel.prepare() }
        .onChange(of: viewModel.preparedRound) { _, round in
            if round != nil { onStart() }
        }
    }
}
