import Combine
import Foundation
import JLPTDomain

@MainActor
final class Coordinator: ObservableObject {
    @Published private(set) var path: [Route] = []
    private var cancellables = Set<AnyCancellable>()

    func show(deck: JLPTLevelIdentifier) {
        path.append(.deck(deck))
    }

    func showPreparation(for deck: JLPTLevelIdentifier) {
        path.append(.prepare(deck))
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func setPath(_ path: [Route]) {
        self.path = path
    }

    func bind(_ requests: AnyPublisher<Route, Never>) {
        requests
            .receive(on: DispatchQueue.main)
            .sink { [weak self] route in self?.path.append(route) }
            .store(in: &cancellables)
    }
}
