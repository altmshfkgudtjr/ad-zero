import Foundation

public enum RemovalState: Equatable {
    case missing, ready, applied, unsupported, recoverable, unreadable
}

public struct AppSnapshot: Equatable {
    public let state: RemovalState
    public let version: String

    public init(state: RemovalState, version: String) {
        self.state = state
        self.version = version
    }
}

public protocol AdModule {
    var id: String { get }
    var name: String { get }
    var appURL: URL { get }

    func inspect() -> AppSnapshot
    func setEnabled(_ enabled: Bool) throws
}
