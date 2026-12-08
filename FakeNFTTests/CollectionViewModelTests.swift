@testable import FakeNFT
import XCTest

final class CollectionViewModelTests: XCTestCase {

    private let collection = NftCollection(
        id: "c1",
        name: "Peach",
        cover: "",
        nfts: ["1", "2", "3"],
        description: "about",
        author: "John",
        website: "https://practicum.yandex.ru"
    )

    func testMarksLikesAndCart() {
        let viewModel = makeViewModel(likes: ["2"], cart: ["3"])

        loadAndWait(viewModel)

        XCTAssertEqual(viewModel.nfts.map(\.id), ["1", "2", "3"])
        XCTAssertEqual(viewModel.header?.title, "Peach")
        XCTAssertEqual(viewModel.header?.author, "John")
        XCTAssertEqual(viewModel.authorURL?.absoluteString, "https://practicum.yandex.ru")
        XCTAssertFalse(viewModel.cellModel(at: 0).isLiked)
        XCTAssertTrue(viewModel.cellModel(at: 1).isLiked)
        XCTAssertFalse(viewModel.cellModel(at: 1).isInCart)
        XCTAssertTrue(viewModel.cellModel(at: 2).isInCart)
    }

    func testErrorWhenCollectionFails() {
        let viewModel = makeViewModel(likes: [], cart: [], collectionFails: true)

        let failed = expectation(description: "error")
        viewModel.onContentChange = { XCTFail("content should not load") }
        viewModel.onError = { failed.fulfill() }
        viewModel.load()
        wait(for: [failed], timeout: 1)

        XCTAssertTrue(viewModel.hasPendingError)
        XCTAssertTrue(viewModel.nfts.isEmpty)
    }

    func testLikeAddsAndRemoves() {
        let profile = ProfileServiceStub(likes: ["2"])
        let viewModel = makeViewModel(profile: profile)
        loadAndWait(viewModel)

        toggleAndWait(viewModel, index: 0) { viewModel.toggleLike(id: "1") }
        XCTAssertEqual(profile.sentLikes, ["2", "1"])
        XCTAssertTrue(viewModel.cellModel(at: 0).isLiked)

        toggleAndWait(viewModel, index: 1) { viewModel.toggleLike(id: "2") }
        XCTAssertEqual(profile.sentLikes, ["1"])
        XCTAssertFalse(viewModel.cellModel(at: 1).isLiked)
    }

    func testCartAddsAndRemoves() {
        let order = OrderServiceStub(nfts: [])
        let viewModel = makeViewModel(order: order)
        loadAndWait(viewModel)

        toggleAndWait(viewModel, index: 2) { viewModel.toggleCart(id: "3") }
        XCTAssertEqual(order.sentNfts, ["3"])
        XCTAssertTrue(viewModel.cellModel(at: 2).isInCart)

        toggleAndWait(viewModel, index: 2) { viewModel.toggleCart(id: "3") }
        XCTAssertEqual(order.sentNfts, [])
        XCTAssertFalse(viewModel.cellModel(at: 2).isInCart)
    }

    func testLikeErrorKeepsStateAndGivesRetry() {
        let profile = ProfileServiceStub(likes: [])
        let viewModel = makeViewModel(profile: profile)
        loadAndWait(viewModel)
        profile.updateFails = true

        let failed = expectation(description: "action error")
        var retry: (() -> Void)?
        viewModel.onNftChange = { _ in XCTFail("like should not change") }
        viewModel.onActionError = { action in
            retry = action
            failed.fulfill()
        }
        viewModel.toggleLike(id: "1")
        wait(for: [failed], timeout: 1)

        XCTAssertFalse(viewModel.cellModel(at: 0).isLiked)
        XCTAssertNotNil(retry)
    }

    func testAuthorNameLoadedById() {
        let author = User(
            id: "John",
            name: "John Doe",
            avatar: nil,
            description: nil,
            website: "https://john.example",
            nfts: []
        )
        let viewModel = makeViewModel(users: UsersServiceStub(users: [author]))

        loadAndWait(viewModel)

        XCTAssertEqual(viewModel.header?.author, "John Doe")
        XCTAssertEqual(viewModel.authorURL?.absoluteString, "https://john.example")
    }

    func testUpdatingBlocksExitUntilSaved() {
        let viewModel = makeViewModel()
        loadAndWait(viewModel)

        var states: [Bool] = []
        viewModel.onUpdatingChange = { states.append($0) }
        toggleAndWait(viewModel, index: 0) { viewModel.toggleCart(id: "1") }

        XCTAssertEqual(states, [true, false])
        XCTAssertFalse(viewModel.isUpdating)
    }

    func testUpdatingErrorUnblocksExitAndGivesRetry() {
        let order = OrderServiceStub(nfts: [])
        order.holdsUpdate = true
        let viewModel = makeViewModel(order: order)
        loadAndWait(viewModel)

        var states: [Bool] = []
        var retry: (() -> Void)?
        viewModel.onUpdatingChange = { states.append($0) }
        viewModel.onNftChange = { _ in XCTFail("cart should not change") }
        viewModel.onActionError = { retry = $0 }
        viewModel.toggleCart(id: "1")

        // ответа ещё нет, выход закрыт
        XCTAssertEqual(states, [true])
        XCTAssertTrue(viewModel.isUpdating)

        order.heldCompletion?(.failure(URLError(.notConnectedToInternet)))

        XCTAssertEqual(states, [true, false])
        XCTAssertFalse(viewModel.isUpdating)
        XCTAssertFalse(viewModel.cellModel(at: 0).isInCart)
        XCTAssertNotNil(retry)
    }

    func testBrokenAuthorSiteKeepsCollectionLink() {
        let author = User(
            id: "John",
            name: "John Doe",
            avatar: nil,
            description: nil,
            website: "example.com",
            nfts: []
        )
        let viewModel = makeViewModel(users: UsersServiceStub(users: [author]))

        loadAndWait(viewModel)

        XCTAssertEqual(viewModel.header?.author, "John Doe")
        XCTAssertEqual(viewModel.authorURL?.absoluteString, "https://practicum.yandex.ru")
    }

    // MARK: - helpers

    private func makeViewModel(
        likes: [String] = [],
        cart: [String] = [],
        collectionFails: Bool = false,
        profile: ProfileServiceStub? = nil,
        order: OrderServiceStub? = nil,
        users: UsersServiceStub = UsersServiceStub(users: [])
    ) -> CollectionViewModel {
        CollectionViewModel(
            collectionId: collection.id,
            collectionsService: CollectionServiceStub(collection: collection, fails: collectionFails),
            nftService: NftServiceStub(),
            profileService: profile ?? ProfileServiceStub(likes: likes),
            orderService: order ?? OrderServiceStub(nfts: cart),
            usersService: users
        )
    }

    private func loadAndWait(_ viewModel: CollectionViewModel) {
        let loaded = expectation(description: "loaded")
        viewModel.onContentChange = { loaded.fulfill() }
        viewModel.onError = { XCTFail("load should not fail") }
        viewModel.load()
        wait(for: [loaded], timeout: 1)
    }

    private func toggleAndWait(_ viewModel: CollectionViewModel, index: Int, action: () -> Void) {
        let changed = expectation(description: "nft changed")
        viewModel.onNftChange = { changedIndex in
            XCTAssertEqual(changedIndex, index)
            changed.fulfill()
        }
        viewModel.onActionError = { _ in XCTFail("update should not fail") }
        action()
        wait(for: [changed], timeout: 1)
    }
}

private final class CollectionServiceStub: CollectionsService {
    private let collection: NftCollection
    private let fails: Bool

    init(collection: NftCollection, fails: Bool) {
        self.collection = collection
        self.fails = fails
    }

    func loadCollections(completion: @escaping (Result<[NftCollection], Error>) -> Void) {}

    func loadCollection(id: String, completion: @escaping (Result<NftCollection, Error>) -> Void) {
        let result: Result<NftCollection, Error> = fails ? .failure(URLError(.badServerResponse)) : .success(collection)
        DispatchQueue.main.async { completion(result) }
    }
}

private final class NftServiceStub: NftService {
    func loadNft(id: String, completion: @escaping NftCompletion) {}

    func loadNfts(ids: [String], completion: @escaping NftsCompletion) {
        let nfts = ids.map { Nft(id: $0, name: "nft \($0)", images: [], rating: 3, price: 1.5, author: "") }
        DispatchQueue.main.async { completion(.success(nfts)) }
    }
}

private final class ProfileServiceStub: ProfileService {
    private let likes: [String]
    var updateFails = false
    private(set) var sentLikes: [String]?

    init(likes: [String]) {
        self.likes = likes
    }

    func loadProfile(completion: @escaping (Result<Profile, Error>) -> Void) {
        let profile = makeProfile(likes: likes)
        DispatchQueue.main.async { completion(.success(profile)) }
    }

    func updateLikes(_ likes: [String], completion: @escaping (Result<Profile, Error>) -> Void) {
        sentLikes = likes
        let result: Result<Profile, Error> = updateFails
            ? .failure(URLError(.notConnectedToInternet))
            : .success(makeProfile(likes: likes))
        DispatchQueue.main.async { completion(result) }
    }

    private func makeProfile(likes: [String]) -> Profile {
        Profile(id: "1", name: "", avatar: nil, description: nil, website: nil, nfts: [], likes: likes)
    }
}

private final class OrderServiceStub: OrderService {
    private let nfts: [String]
    private(set) var sentNfts: [String]?

    init(nfts: [String]) {
        self.nfts = nfts
    }

    func loadOrder(completion: @escaping (Result<Order, Error>) -> Void) {
        DispatchQueue.main.async { completion(.success(Order(id: "1", nfts: self.nfts))) }
    }

    // если задано, ответ не приходит, пока тест сам не вызовет замыкание
    var holdsUpdate = false
    private(set) var heldCompletion: ((Result<Order, Error>) -> Void)?

    func updateOrder(nfts: [String], completion: @escaping (Result<Order, Error>) -> Void) {
        sentNfts = nfts
        if holdsUpdate {
            heldCompletion = completion
            return
        }
        DispatchQueue.main.async { completion(.success(Order(id: "1", nfts: nfts))) }
    }
}

private final class UsersServiceStub: UsersService {
    private let users: [User]

    init(users: [User]) {
        self.users = users
    }

    func loadUsers(completion: @escaping (Result<[User], Error>) -> Void) {}

    func loadUser(id: String, completion: @escaping (Result<User, Error>) -> Void) {
        let result: Result<User, Error> = users.first { $0.id == id }
            .map { .success($0) } ?? .failure(URLError(.badServerResponse))
        DispatchQueue.main.async { completion(result) }
    }
}
