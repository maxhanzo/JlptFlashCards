import Combine
import Foundation
import JLPTDomain

@MainActor
final class PracticeResultViewModel: ObservableObject {
    @Published private(set) var state: ViewState<SessionResult> = .idle
    let result: SessionResult

    init(result: SessionResult) {
        self.result = result
        state = .loaded(result)
    }
}

