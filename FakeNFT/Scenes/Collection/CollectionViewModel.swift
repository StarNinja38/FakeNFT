import Foundation

struct CollectionHeaderModel {
    let title: String
    let author: String
    let description: String
    let coverURL: URL?
}

final class CollectionViewModel {
    var onContentChange: (() -> Void)?
    var onLoadingChange: ((Bool) -> Void)?
    var onError: (() -> Void)?
    var onNftChange: ((Int) -> Void)?
    // ошибка лайка или корзины, в замыкание передаю повтор
    var onActionError: ((@escaping () -> Void) -> Void)?
    // пока идёт запись лайков или корзины, с экрана уходить нельзя,
    // иначе другая коллекция загрузит старый список и затрёт изменение
    var onUpdatingChange: ((Bool) -> Void)?

    var isUpdating: Bool { isUpdatingLikes || isUpdatingCart }

    private(set) var header: CollectionHeaderModel?
    private(set) var nfts: [Nft] = []
    private(set) var hasPendingError = false
    private(set) var authorURL: URL?

    private let collectionId: String
    private let collectionsService: CollectionsService
    private let nftService: NftService
    private let profileService: ProfileService
    private let orderService: OrderService
    private let usersService: UsersService

    private var likes: [String] = []
    private var cartIds: [String] = []
    // сервер принимает весь список целиком, поэтому второй запрос не шлю, пока не пришёл первый
    private var isUpdatingLikes = false
    private var isUpdatingCart = false

    init(
        collectionId: String,
        collectionsService: CollectionsService,
        nftService: NftService,
        profileService: ProfileService,
        orderService: OrderService,
        usersService: UsersService
    ) {
        self.collectionId = collectionId
        self.collectionsService = collectionsService
        self.nftService = nftService
        self.profileService = profileService
        self.orderService = orderService
        self.usersService = usersService
    }

    func load() {
        hasPendingError = false
        onLoadingChange?(true)

        // все ответы приходят на main, поэтому общие переменные трогаю только оттуда
        let group = DispatchGroup()
        let nftService = nftService
        let usersService = usersService
        var collection: NftCollection?
        var author: User?
        var loadedNfts: [Nft] = []
        var profile: Profile?
        var order: Order?
        var failed = false

        group.enter()
        collectionsService.loadCollection(id: collectionId) { result in
            switch result {
            case .success(let loaded):
                collection = loaded
                group.enter()
                nftService.loadNfts(ids: loaded.nfts) { result in
                    switch result {
                    case .success(let nfts):
                        loadedNfts = nfts
                    case .failure:
                        failed = true
                    }
                    group.leave()
                }
                // в author приходит id пользователя, имя беру из его профиля
                group.enter()
                usersService.loadUser(id: loaded.author) { result in
                    author = try? result.get()
                    group.leave()
                }
            case .failure:
                failed = true
            }
            group.leave()
        }

        group.enter()
        profileService.loadProfile { result in
            profile = try? result.get()
            group.leave()
        }

        group.enter()
        orderService.loadOrder { result in
            order = try? result.get()
            group.leave()
        }

        group.notify(queue: .main) { [weak self] in
            guard let self else { return }
            self.onLoadingChange?(false)
            guard !failed, let collection, let profile, let order else {
                self.hasPendingError = true
                self.onError?()
                return
            }
            // если пользователь не нашёлся, значит в author уже имя, показываю его как есть
            self.header = CollectionHeaderModel(
                title: collection.name,
                author: author?.name ?? collection.author,
                description: collection.description,
                coverURL: collection.coverURL
            )
            // ссылку из профиля беру, только если она рабочая, иначе остаётся ссылка коллекции
            self.authorURL = self.webURL(from: author?.website) ?? self.webURL(from: collection.website)
            self.nfts = loadedNfts
            self.likes = profile.likes
            self.cartIds = order.nfts
            self.onContentChange?()
        }
    }

    func errorDidShow() {
        hasPendingError = false
    }

    func cellModel(at index: Int) -> NftCellModel {
        let nft = nfts[index]
        return NftCellModel(
            id: nft.id,
            name: nft.name,
            imageURL: nft.images.first,
            rating: nft.rating,
            price: PriceFormatter.eth(nft.price),
            isLiked: likes.contains(nft.id),
            isInCart: cartIds.contains(nft.id)
        )
    }

    func toggleLike(id: String) {
        guard !isUpdatingLikes else { return }
        isUpdatingLikes = true
        onLoadingChange?(true)
        onUpdatingChange?(isUpdating)

        profileService.updateLikes(toggled(id, in: likes)) { [weak self] result in
            guard let self else { return }
            self.isUpdatingLikes = false
            self.onLoadingChange?(false)
            self.onUpdatingChange?(self.isUpdating)
            switch result {
            case .success(let profile):
                self.likes = profile.likes
                self.notifyChange(of: id)
            case .failure:
                self.onActionError? { [weak self] in
                    self?.toggleLike(id: id)
                }
            }
        }
    }

    func toggleCart(id: String) {
        guard !isUpdatingCart else { return }
        isUpdatingCart = true
        onLoadingChange?(true)
        onUpdatingChange?(isUpdating)

        orderService.updateOrder(nfts: toggled(id, in: cartIds)) { [weak self] result in
            guard let self else { return }
            self.isUpdatingCart = false
            self.onLoadingChange?(false)
            self.onUpdatingChange?(self.isUpdating)
            switch result {
            case .success(let order):
                self.cartIds = order.nfts
                self.notifyChange(of: id)
            case .failure:
                self.onActionError? { [weak self] in
                    self?.toggleCart(id: id)
                }
            }
        }
    }

    private func toggled(_ id: String, in ids: [String]) -> [String] {
        ids.contains(id) ? ids.filter { $0 != id } : ids + [id]
    }

    private func webURL(from string: String?) -> URL? {
        guard
            let string,
            let url = URL(string: string.trimmingCharacters(in: .whitespaces)),
            let scheme = url.scheme?.lowercased(),
            ["http", "https"].contains(scheme),
            url.host?.isEmpty == false
        else { return nil }
        return url
    }

    private func notifyChange(of id: String) {
        guard let index = nfts.firstIndex(where: { $0.id == id }) else { return }
        onNftChange?(index)
    }
}
