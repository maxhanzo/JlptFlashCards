import Combine
import Foundation
import JLPTDomain

struct DeckRow: Identifiable, Hashable {
    let id: JLPTLevelIdentifier
    var wordCount: Int?
    var availability: DeckAvailability
}

@MainActor
final class DeckSelectionViewModel: ObservableObject {
    @Published private(set) var state: ViewState<[DeckRow]> = .idle
    @Published private(set) var selectedLevel: JLPTLevelIdentifier?
    @Published private(set) var errorMessage: String?

    private let levelsUseCase: FetchLevelsUseCase
    private let downloadUseCase: DownloadDeckUseCase
    private let refreshUseCase: RefreshDeckUseCase
    private let openUseCase: OpenSavedDeckUseCase
    private let selectionStore: LastSelectedLevelStore
    private var cancellables = Set<AnyCancellable>()

    init(
        levelsUseCase: FetchLevelsUseCase,
        downloadUseCase: DownloadDeckUseCase,
        refreshUseCase: RefreshDeckUseCase,
        openUseCase: OpenSavedDeckUseCase,
        selectionStore: LastSelectedLevelStore
    ) {
        self.levelsUseCase = levelsUseCase
        self.downloadUseCase = downloadUseCase
        self.refreshUseCase = refreshUseCase
        self.openUseCase = openUseCase
        self.selectionStore = selectionStore
        self.selectedLevel = selectionStore.read()
    }

    func load() {
        state = .loading
        let initialRows = JLPTLevelIdentifier.allCases.map { DeckRow(id: $0, wordCount: nil, availability: .notDownloaded) }
        state = .loaded(initialRows)
        for level in JLPTLevelIdentifier.allCases {
            openUseCase.execute(level: level)
                .receive(on: DispatchQueue.main)
                .sink(receiveCompletion: { _ in }, receiveValue: { [weak self] deck in
                    self?.update(level, wordCount: deck.wordCount, availability: .ready)
                })
                .store(in: &cancellables)
        }
        levelsUseCase.execute()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                guard case .failure(let error) = completion else { return }
                guard let self, case .loaded(let rows) = self.state else { return }
                self.state = .loaded(rows)
                self.errorMessage = UserFacingError.message(for: error)
            } receiveValue: { [weak self] levels in
                guard let self else { return }
                let counts = Dictionary(uniqueKeysWithValues: levels.map { ($0.identifier, $0.wordCount) })
                let rows = initialRows.map { row in
                    DeckRow(id: row.id, wordCount: counts[row.id] ?? row.wordCount, availability: row.availability)
                }
                self.state = .loaded(rows)
            }
            .store(in: &cancellables)
    }

    func select(_ level: JLPTLevelIdentifier) {
        selectedLevel = level
        selectionStore.write(level)
        openUseCase.execute(level: level)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { _ in }, receiveValue: { [weak self] _ in
                self?.updateAvailability(level, to: .ready)
            })
            .store(in: &cancellables)
    }

    func download(_ level: JLPTLevelIdentifier) {
        updateAvailability(level, to: .downloading)
        downloadUseCase.execute(level: level)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.updateAvailability(level, to: .failed)
                    self?.errorMessage = UserFacingError.message(for: error)
                }
            } receiveValue: { [weak self] deck in
                self?.update(level, wordCount: deck.wordCount, availability: .ready)
            }
            .store(in: &cancellables)
    }

    func refresh(_ level: JLPTLevelIdentifier) {
        updateAvailability(level, to: .refreshing)
        refreshUseCase.execute(level: level)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.updateAvailability(level, to: .ready)
                    self?.errorMessage = UserFacingError.message(for: error)
                }
            } receiveValue: { [weak self] deck in
                self?.update(level, wordCount: deck.wordCount, availability: .ready)
            }
            .store(in: &cancellables)
    }

    func dismissError() {
        errorMessage = nil
    }

    private func updateAvailability(_ level: JLPTLevelIdentifier, to availability: DeckAvailability) {
        guard case .loaded(let rows) = state else { return }
        state = .loaded(rows.map { $0.id == level ? DeckRow(id: $0.id, wordCount: $0.wordCount, availability: availability) : $0 })
    }

    private func update(_ level: JLPTLevelIdentifier, wordCount: Int, availability: DeckAvailability) {
        guard case .loaded(let rows) = state else { return }
        state = .loaded(rows.map { $0.id == level ? DeckRow(id: $0.id, wordCount: wordCount, availability: availability) : $0 })
    }
}
