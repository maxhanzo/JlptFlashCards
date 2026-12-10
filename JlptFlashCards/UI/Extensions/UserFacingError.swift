import JLPTDomain

enum UserFacingError {
    static func message(for error: RepositoryError) -> String {
        switch error {
        case .cancelled:
            return "The download was cancelled. You can try again."
        case .unavailable, .network:
            return "Vocabulary service is unavailable. Saved decks remain available offline."
        case .invalidData, .decoding, .persistence:
            return "The deck could not be saved. Please try again."
        }
    }
}
