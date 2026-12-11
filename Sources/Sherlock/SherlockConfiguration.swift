import Foundation

public enum SherlockSubmitBehavior: Sendable, Equatable {
    case showStatus
    case dismiss
}

struct SherlockConfiguration: Sendable, Equatable {
    let formID: String
    let userID: String
    let submitBehavior: SherlockSubmitBehavior

    init(
        formID: String,
        userID: String,
        submitBehavior: SherlockSubmitBehavior = .showStatus
    ) {
        self.formID = formID
        self.userID = userID
        self.submitBehavior = submitBehavior
    }

    var submitURL: URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "portal.gotsherlock.com"
        components.path = "/submit"
        components.queryItems = [
            URLQueryItem(name: "form_id", value: formID),
            URLQueryItem(name: "user_id", value: userID)
        ]
        return components.url!
    }
}
