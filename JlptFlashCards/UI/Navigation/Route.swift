import JLPTDomain

enum Route: Hashable {
    case deck(JLPTLevelIdentifier)
    case prepare(JLPTLevelIdentifier)
}
