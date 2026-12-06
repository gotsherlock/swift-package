import Foundation

public enum SherlockSubmissionStatus: String, Sendable, Equatable, Decodable {
    case pending
    case done
    case error
}

public enum SherlockEvent: Sendable, Equatable {
    case submitted(url: URL?)
    case loaded(SherlockSubmissionStatus)
    case dismissed
}

public enum SherlockError: Error, LocalizedError, Sendable, Equatable {
    case httpError(statusCode: Int)
    case loadFailed(description: String)

    public var errorDescription: String? {
        switch self {
        case .httpError(let statusCode):
            if statusCode == 404 {
                return "This submission form could not be found."
            }
            return "Sherlock returned an error (\(statusCode))."
        case .loadFailed(let description):
            return description
        }
    }
}
