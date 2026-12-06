import Foundation

protocol ProfileService {
    func loadProfile(completion: @escaping (Result<Profile, Error>) -> Void)
    func updateLikes(_ likes: [String], completion: @escaping (Result<Profile, Error>) -> Void)
}

final class ProfileServiceImpl: ProfileService {
    private let networkClient: NetworkClient

    init(networkClient: NetworkClient) {
        self.networkClient = networkClient
    }

    func loadProfile(completion: @escaping (Result<Profile, Error>) -> Void) {
        networkClient.send(request: ProfileRequest(), type: Profile.self, onResponse: completion)
    }

    func updateLikes(_ likes: [String], completion: @escaping (Result<Profile, Error>) -> Void) {
        let request = UpdateProfileRequest(dto: LikesDto(likes: likes))
        networkClient.send(request: request, type: Profile.self, onResponse: completion)
    }
}
