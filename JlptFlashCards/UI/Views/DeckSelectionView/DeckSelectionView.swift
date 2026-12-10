import SwiftUI
import Combine
import JLPTDomain

struct DeckSelectionView: View {
    @StateObject private var viewModel: DeckSelectionViewModel
    @ObservedObject private var coordinator: Coordinator
    let prepare: (JLPTLevelIdentifier) -> AnyPublisher<PreparedRound, RepositoryError>
    let prepareRound: (JLPTLevelIdentifier, [String], Set<String>, Int?) -> AnyPublisher<PreparedRound, RepositoryError>
    let save: (SessionResult, [String], [PracticeAttempt], PracticeTierProgress) -> AnyPublisher<Void, RepositoryError>

    init(viewModel: DeckSelectionViewModel, coordinator: Coordinator, prepare: @escaping (JLPTLevelIdentifier) -> AnyPublisher<PreparedRound, RepositoryError>, prepareRound: @escaping (JLPTLevelIdentifier, [String], Set<String>, Int?) -> AnyPublisher<PreparedRound, RepositoryError>, save: @escaping (SessionResult, [String], [PracticeAttempt], PracticeTierProgress) -> AnyPublisher<Void, RepositoryError>) {
        _viewModel = StateObject(wrappedValue: viewModel)
        _coordinator = ObservedObject(wrappedValue: coordinator)
        self.prepare = prepare
        self.prepareRound = prepareRound
        self.save = save
    }

    var body: some View {
        NavigationStack(path: Binding(get: { coordinator.path }, set: { coordinator.setPath($0) })) {
            content
                .navigationTitle("JLPT Decks")
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .deck(let level):
                        Text(level.rawValue)
                    case .prepare(let level):
                        PracticeFlowView(preparationPublisher: prepare(level), deck: level, prepare: prepareRound, save: save, onClose: { coordinator.pop() })
                    }
                }
        }
        .task { viewModel.load() }
        .alert("Deck update", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.dismissError() } }
        )) {
            Button("OK", role: .cancel) { viewModel.dismissError() }
        } message: {
            Text(viewModel.errorMessage ?? "Please try again.")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading decks…")
        case .failed(let message):
            ContentUnavailableView("Decks unavailable", systemImage: "wifi.exclamationmark", description: Text(message))
        case .loaded(let rows):
            List(rows) { row in
                HStack {
                    VStack(alignment: .leading) {
                        Text(row.id.rawValue).font(.headline)
                        Text(row.statusText).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(row.wordCount.map(String.init) ?? "—").foregroundStyle(.secondary)
                    Button(row.availability == .ready ? "Refresh" : "Download") {
                        if row.availability == .ready { viewModel.refresh(row.id) }
                        else { viewModel.download(row.id) }
                    }
                    .buttonStyle(.bordered)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    viewModel.select(row.id)
                    if row.availability == .ready { coordinator.showPreparation(for: row.id) }
                }
            }
        }
    }
}

private extension DeckRow {
    var statusText: String {
        switch availability {
        case .notDownloaded: return "Not downloaded"
        case .downloading: return "Downloading…"
        case .ready: return "Ready"
        case .refreshing: return "Refreshing…"
        case .unavailable: return "Unavailable"
        case .failed: return "Download failed"
        }
    }
}
