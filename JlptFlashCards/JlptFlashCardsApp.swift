import SwiftUI
import Combine
import JLPTData
import JLPTDomain

@main
struct JlptFlashCardsApp: App {
    private let viewModel: DeckSelectionViewModel
    private let prepareUseCase: PreparePracticeRoundUseCase
    private let practiceRepository: SwiftDataPracticeRepository
    @StateObject private var coordinator = Coordinator()

    init() {
        let freshInstall = ProcessInfo.processInfo.arguments.contains("-uiTestFreshInstall")
        let store = freshInstall
            ? DeckFileStore(directoryURL: FileManager.default.temporaryDirectory.appendingPathComponent("JLPTFreshInstall-\(UUID().uuidString)"))
            : DeckFileStore()
        let local = LocalDeckRepository(store: store)
        let unavailable = ProcessInfo.processInfo.environment["JLPT_UNAVAILABLE_TRANSPORT"] == "1"
        let transport: URLSessionAPIClient.Transport? = unavailable ? { _ in
            Fail(error: URLError(.notConnectedToInternet)).eraseToAnyPublisher()
        } : nil
        let client = URLSessionAPIClient(transport: transport)
        let remoteLevels = RemoteLevelRepository(client: client)
        let remoteDecks = RemoteDeckRepository(client: client)
        let open = OpenSavedDeckUseCase(repository: local)
        let write = local as DeckWriteRepository
        viewModel = DeckSelectionViewModel(
            levelsUseCase: FetchLevelsUseCase(repository: remoteLevels),
            downloadUseCase: DownloadDeckUseCase(remote: remoteDecks, writer: write),
            refreshUseCase: RefreshDeckUseCase(remote: remoteDecks, writer: write),
            openUseCase: open,
            selectionStore: UserDefaultsLastSelectedLevelStore()
        )
        let container = try! SwiftDataPracticeRepository.makeContainer()
        let practiceRepository = SwiftDataPracticeRepository(container: container)
        self.practiceRepository = practiceRepository
        prepareUseCase = PreparePracticeRoundUseCase(
            deckRepository: local,
            historyRepository: practiceRepository,
            progressionRepository: practiceRepository
        )
    }

    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.arguments.contains("-uiTestPractice") || ProcessInfo.processInfo.environment["JLPT_UI_TEST_PRACTICE"] == "1" {
                PracticeFlowView(preparationPublisher: Just(PreparedRound(
                    deck: .n1,
                    tier: 1,
                    configuredTarget: 1,
                    words: [VocabularyWord(sourceID: "ui-test-word", writtenForm: "楽器", reading: "がっき", englishMeaning: "instrument")]
                )).setFailureType(to: RepositoryError.self).eraseToAnyPublisher())
            } else {
                DeckSelectionView(
                    viewModel: viewModel,
                    coordinator: coordinator,
                    prepare: { [prepareUseCase] level in prepareUseCase.execute(level: level) },
                    prepareRound: { [prepareUseCase] level, preferred, excluded, tier in
                        prepareUseCase.execute(level: level, preferredSourceIDs: preferred, excludedSourceIDs: excluded, tierOverride: tier)
                    },
                    save: { [practiceRepository] result, selectedIDs, attempts, progression in
                        practiceRepository.finalize(result, selectedSourceIDs: selectedIDs, attempts: attempts, progression: progression)
                    }
                )
            }
        }
    }
}
