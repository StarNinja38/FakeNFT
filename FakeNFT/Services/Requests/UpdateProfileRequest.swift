import Foundation

struct LikesDto: Dto {
    let likes: [String]

    // пустой список сервер понимает только как null
    func asDictionary() -> [String: String] {
        ["likes": likes.isEmpty ? "null" : likes.joined(separator: ",")]
    }
}

struct UpdateProfileRequest: NetworkRequest {
    let dto: Dto?

    var endpoint: URL? {
        URL(string: "\(RequestConstants.baseURL)/api/v1/profile/1")
    }
    var httpMethod: HttpMethod { .put }
}
