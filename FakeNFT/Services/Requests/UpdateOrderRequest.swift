import Foundation

struct OrderDto: Dto {
    let nfts: [String]

    func asDictionary() -> [String: String] {
        ["nfts": nfts.isEmpty ? "null" : nfts.joined(separator: ",")]
    }
}

struct UpdateOrderRequest: NetworkRequest {
    let dto: Dto?

    var endpoint: URL? {
        URL(string: "\(RequestConstants.baseURL)/api/v1/orders/1")
    }
    var httpMethod: HttpMethod { .put }
}
