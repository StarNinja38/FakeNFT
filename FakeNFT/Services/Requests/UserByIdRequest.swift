import Foundation

struct UserByIdRequest: NetworkRequest {
    let id: String

    var endpoint: URL? {
        let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        return URL(string: "\(RequestConstants.baseURL)/api/v1/users/\(encoded)")
    }
    var dto: Dto? { nil }
}
