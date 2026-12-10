import Foundation
import JLPTDomain

public final class UserDefaultsLastSelectedLevelStore: LastSelectedLevelStore {
    private let defaults: UserDefaults
    private let key = "lastSelectedJLPTLevel"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func read() -> JLPTLevelIdentifier? {
        guard let value = defaults.string(forKey: key) else { return nil }
        return JLPTLevelIdentifier(rawValue: value)
    }

    public func write(_ level: JLPTLevelIdentifier) { defaults.set(level.rawValue, forKey: key) }
}
