import Foundation

public struct AyuBankCardColors: Codable, Equatable {
    public var bg: [String]
    public var glow: String?
    public var edge: [String]?
    public var rim: [String]?
    public var tint: String?
    public var ink: [String]?
    public var star: String?
    public var diamond: [Double]?

    public init(
        bg: [String],
        glow: String? = nil,
        edge: [String]? = nil,
        rim: [String]? = nil,
        tint: String? = nil,
        ink: [String]? = nil,
        star: String? = nil,
        diamond: [Double]? = nil
    ) {
        self.bg = bg
        self.glow = glow
        self.edge = edge
        self.rim = rim
        self.tint = tint
        self.ink = ink
        self.star = star
        self.diamond = diamond
    }
}

public struct AyuBankCardItem: Codable, Equatable, Identifiable {
    public var id: String
    public var region: String
    public var titleRu: String
    public var titleEn: String
    public var subRu: String
    public var subEn: String
    public var net: String
    public var adminOnly: Bool
    public var hasLogo: Bool
    public var texture: String
    public var light: Bool
    public var finish: String
    public var colors: AyuBankCardColors

    enum CodingKeys: String, CodingKey {
        case id, region, net, texture, light, finish, colors
        case titleRu = "title_ru"
        case titleEn = "title_en"
        case subRu = "sub_ru"
        case subEn = "sub_en"
        case adminOnly = "admin_only"
        case hasLogo = "has_logo"
    }

    public init(
        id: String,
        region: String,
        titleRu: String,
        titleEn: String,
        subRu: String,
        subEn: String,
        net: String,
        adminOnly: Bool = false,
        hasLogo: Bool = false,
        texture: String = "",
        light: Bool = false,
        finish: String = "gloss",
        colors: AyuBankCardColors
    ) {
        self.id = id
        self.region = region
        self.titleRu = titleRu
        self.titleEn = titleEn
        self.subRu = subRu
        self.subEn = subEn
        self.net = net
        self.adminOnly = adminOnly
        self.hasLogo = hasLogo
        self.texture = texture
        self.light = light
        self.finish = finish
        self.colors = colors
    }

    public func localizedTitle(isRussian: Bool) -> String {
        let primary = isRussian ? self.titleRu : self.titleEn
        return primary.isEmpty ? (self.titleEn.isEmpty ? self.id : self.titleEn) : primary
    }

    public func localizedSubtitle(isRussian: Bool) -> String {
        let primary = isRussian ? self.subRu : self.subEn
        return primary.isEmpty ? self.subEn : primary
    }
}

private struct AyuBankCardCatalogPayload: Codable {
    var v: Int?
    var base_url: String?
    var cards: [AyuBankCardItem]
}

public struct AyuCustomCardStyle: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var innerColor: String
    public var outerColor: String
    public var patternColor: String
    public var light: Bool
    public var net: String
    public var backgroundImageBase64: String?
    public var backgroundOpacity: Double

    public init(
        id: String = UUID().uuidString.lowercased(),
        name: String,
        innerColor: String = "#16ABF9",
        outerColor: String = "#006EDB",
        patternColor: String = "#54ACFF",
        light: Bool = false,
        net: String = "none",
        backgroundImageBase64: String? = nil,
        backgroundOpacity: Double = 0.78
    ) {
        self.id = id
        self.name = name
        self.innerColor = innerColor
        self.outerColor = outerColor
        self.patternColor = patternColor
        self.light = light
        self.net = net
        self.backgroundImageBase64 = backgroundImageBase64
        self.backgroundOpacity = backgroundOpacity
    }

    public func asCardItem() -> AyuBankCardItem {
        return AyuBankCardItem(
            id: "custom_\(self.id)",
            region: "custom",
            titleRu: self.name,
            titleEn: self.name,
            subRu: "Кастомный стиль",
            subEn: "Custom style",
            net: self.net,
            adminOnly: false,
            hasLogo: false,
            texture: "",
            light: self.light,
            finish: "gloss",
            colors: AyuBankCardColors(
                bg: [self.innerColor, self.outerColor, self.outerColor],
                tint: self.patternColor
            )
        )
    }
}

public struct AyuBankCardSettings: Codable, Equatable {
    public static let didChangeNotification = Notification.Name("AyuBankCardSettingsDidChange")
    private static let defaultsKey = "ayu_bank_card_settings_v1"

    public var enabled: Bool = true
    public var bankId: String = "stock"
    public var showChangeButton: Bool = false
    public var showPaymentLogo: Bool = true
    public var showSparkles: Bool = true
    public var showSheen: Bool = true
    public var syncEnabled: Bool = true
    public var customBalanceEnabled: Bool = false
    public var customBalanceAmount: Double = 0.0
    public var customStyles: [AyuCustomCardStyle] = []
    public var selectedCustomStyleId: String? = nil

    public init(
        enabled: Bool = true,
        bankId: String = "stock",
        showChangeButton: Bool = false,
        showPaymentLogo: Bool = true,
        showSparkles: Bool = true,
        showSheen: Bool = true,
        syncEnabled: Bool = true,
        customBalanceEnabled: Bool = false,
        customBalanceAmount: Double = 0.0,
        customStyles: [AyuCustomCardStyle] = [],
        selectedCustomStyleId: String? = nil
    ) {
        self.enabled = enabled
        self.bankId = bankId
        self.showChangeButton = showChangeButton
        self.showPaymentLogo = showPaymentLogo
        self.showSparkles = showSparkles
        self.showSheen = showSheen
        self.syncEnabled = syncEnabled
        self.customBalanceEnabled = customBalanceEnabled
        self.customBalanceAmount = customBalanceAmount
        self.customStyles = customStyles
        self.selectedCustomStyleId = selectedCustomStyleId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.bankId = try c.decodeIfPresent(String.self, forKey: .bankId) ?? "stock"
        self.showChangeButton = try c.decodeIfPresent(Bool.self, forKey: .showChangeButton) ?? false
        self.showPaymentLogo = try c.decodeIfPresent(Bool.self, forKey: .showPaymentLogo) ?? true
        self.showSparkles = try c.decodeIfPresent(Bool.self, forKey: .showSparkles) ?? true
        self.showSheen = try c.decodeIfPresent(Bool.self, forKey: .showSheen) ?? true
        self.syncEnabled = try c.decodeIfPresent(Bool.self, forKey: .syncEnabled) ?? true
        self.customBalanceEnabled = try c.decodeIfPresent(Bool.self, forKey: .customBalanceEnabled) ?? false
        self.customBalanceAmount = try c.decodeIfPresent(Double.self, forKey: .customBalanceAmount) ?? 0.0
        self.customStyles = try c.decodeIfPresent([AyuCustomCardStyle].self, forKey: .customStyles) ?? []
        self.selectedCustomStyleId = try c.decodeIfPresent(String.self, forKey: .selectedCustomStyleId)
    }

    private static let cacheLock = NSLock()
    private static var cachedCurrent: AyuBankCardSettings?

    public static var current: AyuBankCardSettings {
        get {
            Self.cacheLock.lock()
            if let cached = Self.cachedCurrent {
                Self.cacheLock.unlock()
                return cached
            }
            Self.cacheLock.unlock()
            let decoded: AyuBankCardSettings
            if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
               let parsed = try? JSONDecoder().decode(AyuBankCardSettings.self, from: data) {
                decoded = parsed
            } else {
                decoded = AyuBankCardSettings()
            }
            Self.cacheLock.lock()
            Self.cachedCurrent = decoded
            Self.cacheLock.unlock()
            return decoded
        }
        set {
            Self.cacheLock.lock()
            Self.cachedCurrent = newValue
            Self.cacheLock.unlock()
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: Self.defaultsKey)
            }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
            }
        }
    }

    public static func update(_ mutate: (inout AyuBankCardSettings) -> Void) {
        var copy = Self.current
        mutate(&copy)
        Self.current = copy
    }
}

public struct AyuBankCardSyncRecord: Codable, Equatable {
    public var u: Int64
    public var b: String
    public var l: Bool
    public var s: Bool
    public var h: Bool
    public var t: Int64

    public init(u: Int64, b: String, l: Bool = true, s: Bool = true, h: Bool = true, t: Int64 = 0) {
        self.u = u
        self.b = b
        self.l = l
        self.s = s
        self.h = h
        self.t = t
    }
}

public final class AyuBankCardSyncCache {
    public static let shared = AyuBankCardSyncCache()
    public static let didUpdateNotification = Notification.Name("AyuBankCardSyncCacheDidUpdate")

    private let lock = NSLock()
    private var records: [Int64: AyuBankCardSyncRecord] = [:]
    private let fileURL: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("AyuGramBankCards", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("sync_cache_v1.json")
        self.load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: self.fileURL),
              let dict = try? JSONDecoder().decode([String: AyuBankCardSyncRecord].self, from: data) else {
            return
        }
        var mapped: [Int64: AyuBankCardSyncRecord] = [:]
        for (k, v) in dict {
            if let id = Int64(k) {
                mapped[id] = v
            }
        }
        self.lock.lock()
        self.records = mapped
        self.lock.unlock()
    }

    private func saveLocked() {
        var encoded: [String: AyuBankCardSyncRecord] = [:]
        for (k, v) in self.records {
            encoded[String(k)] = v
        }
        if let data = try? JSONEncoder().encode(encoded) {
            try? data.write(to: self.fileURL, options: .atomic)
        }
    }

    public func record(for userId: Int64) -> AyuBankCardSyncRecord? {
        self.lock.lock()
        let r = self.records[userId]
        self.lock.unlock()
        return r
    }

    public var cachedCount: Int {
        self.lock.lock()
        let count = self.records.count
        self.lock.unlock()
        return count
    }

    public func store(_ record: AyuBankCardSyncRecord) {
        self.lock.lock()
        self.records[record.u] = record
        self.saveLocked()
        self.lock.unlock()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.didUpdateNotification, object: record.u)
        }
    }

    public static func parseWirePayload(_ raw: String) -> AyuBankCardSyncRecord? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let range = text.range(of: "WBC:V1:") else {
            return nil
        }
        let after = String(text[range.upperBound...])
        guard let start = after.firstIndex(of: "{"),
              let end = after.lastIndex(of: "}") else {
            return nil
        }
        let jsonStr = String(after[start...end])
        guard let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let okVal = obj["ok"]
        if let okBool = okVal as? Bool, !okBool {
            return nil
        }
        if let okInt = okVal as? Int, okInt == 0 {
            return nil
        }
        func boolField(_ key: String, defaultVal: Bool) -> Bool {
            if let b = obj[key] as? Bool { return b }
            if let i = obj[key] as? Int { return i != 0 }
            if let s = obj[key] as? String { return s == "1" || s.lowercased() == "true" }
            return defaultVal
        }
        let userId = (obj["u"] as? NSNumber)?.int64Value ?? 0
        let bankId = sanitizeBankId((obj["b"] as? String) ?? (obj["bank_id"] as? String) ?? "stock")
        let updatedAt = (obj["t"] as? NSNumber)?.int64Value ?? (obj["updated_at"] as? NSNumber)?.int64Value ?? 0
        return AyuBankCardSyncRecord(
            u: userId,
            b: bankId,
            l: boolField("l", defaultVal: true),
            s: boolField("s", defaultVal: true),
            h: boolField("h", defaultVal: true),
            t: updatedAt
        )
    }

    public static func sanitizeBankId(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleaned.isEmpty, cleaned.count <= 48 else {
            return "stock"
        }
        for scalar in cleaned.unicodeScalars {
            let valid = (scalar >= "a" && scalar <= "z") || (scalar >= "0" && scalar <= "9") || scalar == "_" || scalar == "-"
            if !valid {
                return "stock"
            }
        }
        return cleaned
    }
}

public final class AyuBankCardCatalogStore {
    public static let shared = AyuBankCardCatalogStore()
    public static let catalogDidUpdateNotification = Notification.Name("AyuBankCardCatalogDidUpdate")
    public static let textureDidLoadNotification = Notification.Name("AyuBankCardTextureDidLoad")

    public static let defaultBaseURL = "https://app9190061074.tgcloud.ai"
    public static let catalogURL = URL(string: "https://app9190061074.tgcloud.ai/catalog.json")!

    private let lock = NSLock()
    private var baseURLString: String = AyuBankCardCatalogStore.defaultBaseURL
    private var items: [AyuBankCardItem] = AyuBankCardCatalogStore.builtInCards
    private var itemsById: [String: AyuBankCardItem] = Dictionary(uniqueKeysWithValues: AyuBankCardCatalogStore.builtInCards.map { ($0.id, $0) })
    private var loadingTextures: Set<String> = []
    private var isFetchingCatalog = false
    private let rootDirectory: URL
    private let texturesDirectory: URL
    private let textureDataCache = NSCache<NSString, NSData>()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let root = base.appendingPathComponent("AyuGramBankCards", isDirectory: true)
        let textures = root.appendingPathComponent("textures", isDirectory: true)
        try? FileManager.default.createDirectory(at: textures, withIntermediateDirectories: true)
        self.rootDirectory = root
        self.texturesDirectory = textures
        self.loadCachedCatalog()
    }

    private var catalogFileURL: URL {
        return self.rootDirectory.appendingPathComponent("catalog_v1.json")
    }

    public var cards: [AyuBankCardItem] {
        self.lock.lock()
        let copy = self.items
        self.lock.unlock()
        return copy
    }

    public func card(withId id: String) -> AyuBankCardItem? {
        let target = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.lock.lock()
        let match = self.itemsById[target]
        self.lock.unlock()
        return match
    }

    private func loadCachedCatalog() {
        guard let data = try? Data(contentsOf: self.catalogFileURL),
              let payload = try? JSONDecoder().decode(AyuBankCardCatalogPayload.self, from: data),
              !payload.cards.isEmpty else {
            return
        }
        let indexed = Dictionary(uniqueKeysWithValues: payload.cards.map { ($0.id, $0) })
        self.lock.lock()
        self.items = payload.cards
        self.itemsById = indexed
        if let base = payload.base_url, !base.isEmpty {
            self.baseURLString = base
        }
        self.lock.unlock()
    }

    public func refreshCatalog(completion: ((Bool) -> Void)? = nil) {
        self.lock.lock()
        if self.isFetchingCatalog {
            self.lock.unlock()
            return
        }
        self.isFetchingCatalog = true
        self.lock.unlock()

        var request = URLRequest(url: Self.catalogURL)
        request.timeoutInterval = 15.0
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let self else { return }
            defer {
                self.lock.lock()
                self.isFetchingCatalog = false
                self.lock.unlock()
            }
            guard let data,
                  let payload = try? JSONDecoder().decode(AyuBankCardCatalogPayload.self, from: data),
                  !payload.cards.isEmpty else {
                DispatchQueue.main.async { completion?(false) }
                return
            }
            try? data.write(to: self.catalogFileURL, options: .atomic)
            let indexed = Dictionary(uniqueKeysWithValues: payload.cards.map { ($0.id, $0) })
            self.lock.lock()
            self.items = payload.cards
            self.itemsById = indexed
            if let base = payload.base_url, !base.isEmpty {
                self.baseURLString = base
            }
            self.lock.unlock()
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: Self.catalogDidUpdateNotification, object: nil)
                completion?(true)
            }
        }.resume()
    }

    public func textureFileURL(for cardId: String) -> URL {
        return self.texturesDirectory.appendingPathComponent("\(AyuBankCardSyncCache.sanitizeBankId(cardId)).png")
    }

    public func cachedTextureData(for card: AyuBankCardItem) -> Data? {
        guard !card.texture.isEmpty else {
            return nil
        }
        let key = card.id as NSString
        if let cached = self.textureDataCache.object(forKey: key) {
            return cached as Data
        }
        guard let data = try? Data(contentsOf: self.textureFileURL(for: card.id)) else {
            return nil
        }
        self.textureDataCache.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }

    public func ensureTexture(for card: AyuBankCardItem) {
        guard !card.texture.isEmpty else {
            return
        }
        let dest = self.textureFileURL(for: card.id)
        if FileManager.default.fileExists(atPath: dest.path) {
            return
        }
        self.lock.lock()
        if self.loadingTextures.contains(card.id) {
            self.lock.unlock()
            return
        }
        self.loadingTextures.insert(card.id)
        let base = self.baseURLString
        self.lock.unlock()

        let fullString = card.texture.hasPrefix("http") ? card.texture : (base + card.texture)
        guard let url = URL(string: fullString) else {
            self.lock.lock()
            self.loadingTextures.remove(card.id)
            self.lock.unlock()
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self else { return }
            defer {
                self.lock.lock()
                self.loadingTextures.remove(card.id)
                self.lock.unlock()
            }
            guard let data, data.count > 100 else {
                return
            }
            try? data.write(to: dest, options: .atomic)
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: Self.textureDidLoadNotification, object: card.id)
            }
        }.resume()
    }

    public static func parseHexRGB(_ hex: String?) -> UInt32? {
        guard var s = hex?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            return nil
        }
        if s.hasPrefix("#") {
            s.removeFirst()
        }
        if s.count == 8 {
            s = String(s.dropFirst(2))
        }
        guard s.count == 6, let val = UInt32(s, radix: 16) else {
            return nil
        }
        return val
    }

    private var customBackgroundsDirectory: URL {
        let dir = self.rootDirectory.appendingPathComponent("custom_bg", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public func customBackgroundFileURL(for styleId: String) -> URL {
        return self.customBackgroundsDirectory.appendingPathComponent("\(AyuBankCardSyncCache.sanitizeBankId(styleId)).jpg")
    }

    public func saveCustomBackground(_ data: Data, for styleId: String) {
        let key = "custom_\(styleId)" as NSString
        self.textureDataCache.setObject(data as NSData, forKey: key, cost: data.count)
        try? data.write(to: self.customBackgroundFileURL(for: styleId), options: .atomic)
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.textureDidLoadNotification, object: "custom_\(styleId)")
        }
    }

    public func loadCustomBackground(for styleId: String) -> Data? {
        let key = "custom_\(styleId)" as NSString
        if let cached = self.textureDataCache.object(forKey: key) {
            return cached as Data
        }
        guard let data = try? Data(contentsOf: self.customBackgroundFileURL(for: styleId)) else {
            return nil
        }
        self.textureDataCache.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }

    public func removeCustomBackground(for styleId: String) {
        self.textureDataCache.removeObject(forKey: "custom_\(styleId)" as NSString)
        try? FileManager.default.removeItem(at: self.customBackgroundFileURL(for: styleId))
    }

    public func activeCard(for settings: AyuBankCardSettings) -> (item: AyuBankCardItem?, textureData: Data?, textureOpacity: Double) {
        guard settings.enabled else {
            return (nil, nil, 0.0)
        }
        if let customId = settings.selectedCustomStyleId,
           let custom = settings.customStyles.first(where: { $0.id == customId }) {
            let bgData = self.loadCustomBackground(for: custom.id)
                ?? custom.backgroundImageBase64.flatMap { Data(base64Encoded: $0) }
            return (custom.asCardItem(), bgData, custom.backgroundOpacity)
        }
        if let preset = Self.tgGiftPresets.first(where: { $0.id == settings.bankId }) {
            return (preset, nil, 0.0)
        }
        if let card = self.card(withId: settings.bankId), card.id != "stock" {
            self.ensureTexture(for: card)
            return (card, self.cachedTextureData(for: card), 1.0)
        }
        return (nil, nil, 0.0)
    }

    public func exportCustomStyleJSON(_ style: AyuCustomCardStyle) -> String? {
        var copy = style
        if copy.backgroundImageBase64 == nil, let data = self.loadCustomBackground(for: style.id) {
            copy.backgroundImageBase64 = data.base64EncodedString()
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(copy) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public func importCustomStyle(from rawText: String) -> AyuCustomCardStyle? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              var decoded = try? JSONDecoder().decode(AyuCustomCardStyle.self, from: data),
              !decoded.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        decoded.id = UUID().uuidString.lowercased()
        if let b64 = decoded.backgroundImageBase64, let imgData = Data(base64Encoded: b64) {
            self.saveCustomBackground(imgData, for: decoded.id)
            decoded.backgroundImageBase64 = nil
        }
        AyuBankCardSettings.update {
            $0.enabled = true
            $0.customStyles.append(decoded)
            $0.selectedCustomStyleId = decoded.id
        }
        return decoded
    }

    public func resetAll() {
        self.textureDataCache.removeAllObjects()
        try? FileManager.default.removeItem(at: self.rootDirectory)
        try? FileManager.default.createDirectory(at: self.texturesDirectory, withIntermediateDirectories: true)
        AyuBankCardSettings.current = AyuBankCardSettings(
            enabled: false,
            bankId: "stock",
            showChangeButton: false,
            showPaymentLogo: true,
            showSparkles: true,
            showSheen: true,
            syncEnabled: false,
            customBalanceEnabled: false,
            customBalanceAmount: 0.0,
            customStyles: [],
            selectedCustomStyleId: nil
        )
    }

    public static let tgGiftPresets: [AyuBankCardItem] = [
        AyuBankCardItem(id: "tg_pepe", region: "tg", titleRu: "Plush Pepe", titleEn: "Plush Pepe", subRu: "Стиль подарка • 3D Metal", subEn: "Gift Style • 3D Metal", net: "none", adminOnly: false, hasLogo: true, texture: "", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#48D878", "#209E4E", "#0E6B32"], tint: "#9CFFBE")),
        AyuBankCardItem(id: "tg_redo", region: "tg", titleRu: "Redo Crimson", titleEn: "Redo Crimson", subRu: "Стиль подарка • 3D Metal", subEn: "Gift Style • 3D Metal", net: "none", adminOnly: false, hasLogo: true, texture: "", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#FF5E57", "#CC2222", "#7D1014"], tint: "#FFABA6")),
        AyuBankCardItem(id: "tg_gold", region: "tg", titleRu: "Midnight Gold", titleEn: "Midnight Gold", subRu: "Стиль подарка • 3D Metal", subEn: "Gift Style • 3D Metal", net: "none", adminOnly: false, hasLogo: true, texture: "", light: false, finish: "metal", colors: AyuBankCardColors(bg: ["#F7C948", "#B67E16", "#2A2110"], tint: "#FFE48A")),
        AyuBankCardItem(id: "tg_cyber", region: "tg", titleRu: "Neon Cyber", titleEn: "Neon Cyber", subRu: "Стиль подарка • 3D Metal", subEn: "Gift Style • 3D Metal", net: "none", adminOnly: false, hasLogo: true, texture: "", light: false, finish: "iridescent", colors: AyuBankCardColors(bg: ["#EC4899", "#8B5CF6", "#3B0764"], tint: "#F9A8D4")),
        AyuBankCardItem(id: "tg_frost", region: "tg", titleRu: "Frost Diamond", titleEn: "Frost Diamond", subRu: "Стиль подарка • 3D Metal", subEn: "Gift Style • 3D Metal", net: "none", adminOnly: false, hasLogo: true, texture: "", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#67E8F9", "#0284C7", "#0C4A6E"], tint: "#BAE6FD")),
        AyuBankCardItem(id: "tg_obsidian", region: "tg", titleRu: "Obsidian Matte", titleEn: "Obsidian Matte", subRu: "Стиль подарка • 3D Metal", subEn: "Gift Style • 3D Metal", net: "none", adminOnly: false, hasLogo: true, texture: "", light: false, finish: "matte", colors: AyuBankCardColors(bg: ["#3F3F46", "#18181B", "#09090B"], tint: "#D4D4D8"))
    ]

    public static let builtInCards: [AyuBankCardItem] = [
        AyuBankCardItem(id: "sber", region: "ru", titleRu: "Сбер", titleEn: "SberCard", subRu: "СберКарта • МИР", subEn: "SberCard • MIR", net: "mir", adminOnly: false, hasLogo: false, texture: "/textures/sber.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#21B842", "#16A035", "#0E822A"], glow: "#7CF586", edge: ["#0D7524", "#2AD650"], rim: ["#108529", "#4BE86D"], tint: "#94FFA5", ink: ["#FFFFFF", "#E6FFFFFF", "#E8F3FFF5", "#F2FFFFFF", "#0A5E1D"], star: "#D8FFFFFF", diamond: [0.78, 1.0, 0.84])),
        AyuBankCardItem(id: "tbank", region: "ru", titleRu: "Т-Банк Black", titleEn: "T-Bank Black", subRu: "Матовый чёрный • МИР", subEn: "Matte Black • MIR", net: "mir", adminOnly: false, hasLogo: false, texture: "/textures/tbank.png?v4", light: false, finish: "matte", colors: AyuBankCardColors(bg: ["#1F2126", "#131418", "#090A0C"], glow: "#FFDD2D", edge: ["#14161B", "#3A3E48"], rim: ["#1A1D22", "#4A4F5B"], tint: "#D4DAE4", ink: ["#FFFFFF", "#FFB8C0CC", "#FFD9DEE7", "#F0FFFFFF", "#FF5D6470"], star: "#88FFFFFF", diamond: [0.96, 0.9, 0.62])),
        AyuBankCardItem(id: "alfa", region: "ru", titleRu: "Альфа-Банк", titleEn: "Alfa-Bank", subRu: "Альфа-Карта • МИР", subEn: "Alfa-Card • MIR", net: "mir", adminOnly: false, hasLogo: false, texture: "/textures/alfa.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#EF3124", "#D92017", "#B3140B"], glow: "#FF7668", edge: ["#91110A", "#F24638"], rim: ["#A3150C", "#FF6658"], tint: "#FF9B91", ink: ["#FFFFFF", "#E8FFE0DC", "#ECFFF0EE", "#F2FFFFFF", "#FF700D08"], star: "#C8FFFFFF", diamond: [1.0, 0.82, 0.8])),
        AyuBankCardItem(id: "vtb", region: "ru", titleRu: "ВТБ", titleEn: "VTB", subRu: "Карта для жизни • МИР", subEn: "Card for Life • MIR", net: "mir", adminOnly: false, hasLogo: false, texture: "/textures/vtb.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#0A2896", "#0652C5", "#0084E8"], glow: "#33BFFF", edge: ["#082D82", "#1D8EF2"], rim: ["#0939A3", "#4CC1FF"], tint: "#8CD5FF", ink: ["#FFFFFF", "#FFC8E9FF", "#E6DCF3FF", "#F2FFFFFF", "#FF072B73"], star: "#CCFFFFFF", diamond: [0.7, 0.9, 1.0])),
        AyuBankCardItem(id: "ozon", region: "ru", titleRu: "Озон Банк", titleEn: "Ozon Bank", subRu: "Ozon Карта • МИР", subEn: "Ozon Card • MIR", net: "mir", adminOnly: false, hasLogo: false, texture: "/textures/ozon.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#005BFF", "#0045D8", "#082490"], glow: "#F91155", edge: ["#082E96", "#3B7BFF"], rim: ["#0C3BB5", "#FF4D86"], tint: "#A1BFFF", ink: ["#FFFFFF", "#FFD4E4FF", "#E8E4EEFF", "#F2FFFFFF", "#FF08206E"], star: "#CCFFFFFF", diamond: [0.78, 0.84, 1.0])),
        AyuBankCardItem(id: "yandex_pay", region: "ru", titleRu: "Яндекс Пэй", titleEn: "Yandex Pay", subRu: "Карта Пэй • МИР", subEn: "Pay Card • MIR", net: "mir", adminOnly: false, hasLogo: false, texture: "/textures/yandex_pay.png?v4", light: false, finish: "iridescent", colors: AyuBankCardColors(bg: ["#151221", "#21163A", "#100D1A"], glow: "#B95BFF", edge: ["#18112E", "#7B4DFF"], rim: ["#26194A", "#E07AFF"], tint: "#E4B8FF", ink: ["#FFFFFF", "#FFDCC9FF", "#EBEADFFF", "#F2FFFFFF", "#FF6B5399"], star: "#CCFFFFFF", diamond: [0.92, 0.78, 1.0])),
        AyuBankCardItem(id: "gazprombank", region: "ru", titleRu: "Газпромбанк", titleEn: "Gazprombank", subRu: "Умная карта • МИР", subEn: "Smart Card • MIR", net: "mir", adminOnly: false, hasLogo: false, texture: "/textures/gazprombank.png?v4", light: false, finish: "metal", colors: AyuBankCardColors(bg: ["#0C204A", "#163878", "#091736"], glow: "#476BF0", edge: ["#0B1F45", "#2D62B8"], rim: ["#102C61", "#5E96EB"], tint: "#A8C9FF", ink: ["#FFFFFF", "#FFBED6FA", "#E6DCEAFF", "#F0FFFFFF", "#FF4C72AD"], star: "#99FFFFFF", diamond: [0.76, 0.88, 1.0])),
        AyuBankCardItem(id: "raiffeisen", region: "ru", titleRu: "Райффайзен", titleEn: "Raiffeisen", subRu: "Кэшбэк-карта • МИР", subEn: "Cashback Card • MIR", net: "mir", adminOnly: false, hasLogo: false, texture: "/textures/raiffeisen.png?v4", light: true, finish: "matte", colors: AyuBankCardColors(bg: ["#FEE600", "#FAD700", "#EBC300"], glow: "#FFF58A", edge: ["#B89200", "#FFE53B"], rim: ["#C9A000", "#FFF275"], tint: "#FFF7B8", ink: ["#FF141518", "#FF3E3B20", "#FF2B2810", "#FF181A1D", "#FF8C7200"], star: "#553B3000", diamond: [0.35, 0.3, 0.12])),
        AyuBankCardItem(id: "monobank", region: "ua", titleRu: "monobank Black", titleEn: "monobank Black", subRu: "Чёрная карта • Mastercard", subEn: "Black Card • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/monobank.png?v4", light: false, finish: "matte", colors: AyuBankCardColors(bg: ["#1D1E22", "#141518", "#0C0D0F"], glow: "#3C404A", edge: ["#141519", "#2E3138"], rim: ["#1A1C21", "#424650"], tint: "#B8BEC8", ink: ["#FFF2F4F8", "#FF9EA4B0", "#FFDCE1EB", "#E8FFFFFF", "#FF565C68"], star: "#44FFFFFF", diamond: [0.86, 0.88, 0.92])),
        AyuBankCardItem(id: "privatbank", region: "ua", titleRu: "ПриватБанк", titleEn: "PrivatBank", subRu: "Універсальна • VISA", subEn: "Universal • VISA", net: "visa", adminOnly: false, hasLogo: false, texture: "/textures/privatbank.png?v4", light: false, finish: "matte", colors: AyuBankCardColors(bg: ["#184673", "#12375C", "#0B2540"], glow: "#2D6CA6", edge: ["#091E36", "#245D94"], rim: ["#0D2A4A", "#3B7EBD"], tint: "#8EC2F0", ink: ["#FFFFFF", "#D8D4E6F7", "#ECEAF4FF", "#F2FFFFFF", "#FF4F7CA8"], star: "#99FFFFFF", diamond: [0.68, 0.86, 1.0])),
        AyuBankCardItem(id: "oschadbank", region: "ua", titleRu: "Ощадбанк", titleEn: "Oschadbank", subRu: "Моя картка • Mastercard", subEn: "My Card • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/oschadbank.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#009B72", "#007860", "#004F45"], glow: "#CBE028", edge: ["#004037", "#0FB388"], rim: ["#005246", "#5EE0B4"], tint: "#B0FFE2", ink: ["#FFFFFF", "#FFD9F7EC", "#E8EBFFF7", "#F2FFFFFF", "#FF003B32"], star: "#AAFFE880", diamond: [0.68, 0.96, 0.84])),
        AyuBankCardItem(id: "pumb", region: "ua", titleRu: "ПУМБ", titleEn: "PUMB", subRu: "всеКАРТА • Mastercard", subEn: "vseKARTA • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/pumb.png?v4", light: false, finish: "matte", colors: AyuBankCardColors(bg: ["#E31E24", "#C7141C", "#8C0B12"], glow: "#FF525A", edge: ["#70090F", "#F03038"], rim: ["#8A0C14", "#FF666E"], tint: "#FFA8AD", ink: ["#FFFFFF", "#FFF2D4D6", "#F0FFF0F0", "#F2FFFFFF", "#FF6B0B12"], star: "#AAFFFFFF", diamond: [1.0, 0.76, 0.78])),
        AyuBankCardItem(id: "swedbank_lv", region: "lv", titleRu: "Swedbank", titleEn: "Swedbank", subRu: "Латвия • Mastercard", subEn: "Latvia • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/swedbank_lv.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#FF6E00", "#F35900", "#DC4500"], glow: "#FFB732", edge: ["#B33600", "#FF881A"], rim: ["#C73D00", "#FFAE42"], tint: "#FFD89E", ink: ["#FFFFFF", "#E8FFF0DC", "#F0FFF6EB", "#F4FFFFFF", "#FF872900"], star: "#CCFFFFFF", diamond: [1.0, 0.86, 0.68])),
        AyuBankCardItem(id: "seb_lv", region: "lv", titleRu: "SEB Banka", titleEn: "SEB Banka", subRu: "Латвия • Mastercard", subEn: "Latvia • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/seb_lv.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#0E4D6E", "#14678A", "#09344E"], glow: "#47B8D6", edge: ["#07293D", "#1E83AB"], rim: ["#0B3852", "#4EC1E0"], tint: "#A3E7FA", ink: ["#FFFFFF", "#E0D4F2FC", "#ECE8FAFF", "#F4FFFFFF", "#FF082E42"], star: "#BBFFFFFF", diamond: [0.68, 0.92, 1.0])),
        AyuBankCardItem(id: "citadele", region: "lv", titleRu: "Citadele C", titleEn: "Citadele C", subRu: "C Prime • VISA", subEn: "C Prime • VISA", net: "visa", adminOnly: false, hasLogo: false, texture: "/textures/citadele.png?v4", light: true, finish: "iridescent", colors: AyuBankCardColors(bg: ["#82878C", "#6B7076", "#52565C"], glow: "#D492A8", edge: ["#3E4247", "#9EA4AB"], rim: ["#4C5057", "#C8CED4"], tint: "#EAEFF5", ink: ["#FF121417", "#FF2B2E33", "#FF1F2226", "#FF141619", "#FF363A40"], star: "#66FFFFFF", diamond: [0.78, 0.84, 0.86])),
        AyuBankCardItem(id: "luminor", region: "lv", titleRu: "Luminor Black", titleEn: "Luminor Black", subRu: "Латвия • VISA", subEn: "Latvia • VISA", net: "visa", adminOnly: false, hasLogo: false, texture: "/textures/luminor.png?v4", light: false, finish: "matte", colors: AyuBankCardColors(bg: ["#18191C", "#111214", "#0A0B0D"], glow: "#363940", edge: ["#0E0F11", "#2C2E33"], rim: ["#141518", "#3C3F47"], tint: "#B2B7C2", ink: ["#FFE8ECF2", "#FF9CA3AE", "#FFD4DAE3", "#E8FFFFFF", "#FF565C66"], star: "#55FFFFFF", diamond: [0.84, 0.86, 0.9])),
        AyuBankCardItem(id: "belarusbank", region: "by", titleRu: "Беларусбанк", titleEn: "Belarusbank", subRu: "Шчодрая • Mastercard", subEn: "Belarus • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/belarusbank.png?v5", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#00995C", "#007A48", "#004F2E"], glow: "#4DFFAC", edge: ["#004528", "#00B86E"], rim: ["#005934", "#4CE69A"], tint: "#9EFFCF", ink: ["#FFFFFF", "#E6D9FFEC", "#E8ECFFF5", "#F2FFFFFF", "#FF003B22"], star: "#CCFFFFFF", diamond: [0.66, 0.98, 0.82])),
        AyuBankCardItem(id: "priorbank", region: "by", titleRu: "Приорбанк", titleEn: "Priorbank", subRu: "Яркая карта • VISA", subEn: "Bright Card • VISA", net: "visa", adminOnly: false, hasLogo: false, texture: "/textures/priorbank.png?v5", light: true, finish: "matte", colors: AyuBankCardColors(bg: ["#FFE20A", "#F7CC00", "#E5B200"], glow: "#FFF68F", edge: ["#B88F00", "#FFE638"], rim: ["#C99E00", "#FFF275"], tint: "#FFF8BD", ink: ["#FF141518", "#FF3E3B20", "#FF2B2810", "#FF181A1D", "#FF8A6E00"], star: "#553B3000", diamond: [0.35, 0.3, 0.12])),
        AyuBankCardItem(id: "mtbank_halva", region: "by", titleRu: "МТБанк Халва", titleEn: "MTBank Halva", subRu: "Халва MIX • Mastercard", subEn: "Halva MIX • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/mtbank_halva.png?v5", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#1045A8", "#0A2D78", "#071E52"], glow: "#FF5E1A", edge: ["#072059", "#FF6D2E"], rim: ["#0B2E7A", "#FF884D"], tint: "#FFB38A", ink: ["#FFFFFF", "#FFD9E6FF", "#E8EBF2FF", "#F2FFFFFF", "#FF061945"], star: "#CCFFFFFF", diamond: [0.95, 0.74, 0.62])),
        AyuBankCardItem(id: "bnb_123", region: "by", titleRu: "БНБ-Банк 1-2-3", titleEn: "BNB-Bank 1-2-3", subRu: "Карта 1-2-3 • Mastercard", subEn: "1-2-3 Card • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/bnb_123.png?v5", light: false, finish: "matte", colors: AyuBankCardColors(bg: ["#1E2230", "#131620", "#0B0D14"], glow: "#FF6B00", edge: ["#10131C", "#B34B00"], rim: ["#1A1F2E", "#FF8C3B"], tint: "#FFBE8C", ink: ["#FFFFFF", "#FFC2C8D6", "#FFE0E5F0", "#F2FFFFFF", "#FF5C6375"], star: "#88FFFFFF", diamond: [1.0, 0.76, 0.52])),
        AyuBankCardItem(id: "belagroprombank", region: "by", titleRu: "Белагропромбанк", titleEn: "Belagroprombank", subRu: "О-GO! • Mastercard", subEn: "O-GO! • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/belagroprombank.png?v5", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#F5651D", "#DD3E12", "#B0230A"], glow: "#FFB347", edge: ["#8C1B07", "#FA7A34"], rim: ["#A32109", "#FF9866"], tint: "#FFC4A3", ink: ["#FFFFFF", "#FFE8D8", "#F0FFF2EB", "#F2FFFFFF", "#FF7A1706"], star: "#CCFFFFFF", diamond: [1.0, 0.8, 0.66])),
        AyuBankCardItem(id: "belgazprombank", region: "by", titleRu: "Белгазпромбанк", titleEn: "Belgazprombank", subRu: "Cashalot • VISA", subEn: "Cashalot • VISA", net: "visa", adminOnly: false, hasLogo: false, texture: "/textures/belgazprombank.png?v5", light: false, finish: "metal", colors: AyuBankCardColors(bg: ["#0E4DA4", "#093373", "#051B42"], glow: "#2E9BFF", edge: ["#062152", "#247AE0"], rim: ["#0A3478", "#5EB2FF"], tint: "#A8D6FF", ink: ["#FFFFFF", "#FFC2E0FF", "#E6DCEEFF", "#F2FFFFFF", "#FF3E6BA3"], star: "#AAFFFFFF", diamond: [0.7, 0.88, 1.0])),
        AyuBankCardItem(id: "apple_card", region: "global", titleRu: "Apple Card", titleEn: "Apple Card", subRu: "Белый титан • Mastercard", subEn: "White Titanium • Mastercard", net: "mastercard_mono", adminOnly: false, hasLogo: false, texture: "/textures/apple_card.png?v4", light: true, finish: "titanium", colors: AyuBankCardColors(bg: ["#F4F5F7", "#E9ECF0", "#DBE0E6"], glow: "#FFFFFF", edge: ["#B0B6C0", "#F2F4F7"], rim: ["#C2C8D1", "#FFFFFF"], tint: "#FFFFFF", ink: ["#FF1C1E22", "#FF59606B", "#FF474D57", "#FF24282E", "#FF88909C"], star: "#00000000", diamond: [0.55, 0.58, 0.63])),
        AyuBankCardItem(id: "amex_centurion", region: "global", titleRu: "Amex Centurion", titleEn: "Amex Centurion", subRu: "Чёрный титан • AMEX", subEn: "Black Titanium • AMEX", net: "amex", adminOnly: false, hasLogo: false, texture: "/textures/amex_centurion.png?v4", light: false, finish: "metal", colors: AyuBankCardColors(bg: ["#1B1C20", "#0E0F12", "#18191E"], glow: "#D4BC8A", edge: ["#141518", "#403C34"], rim: ["#21201D", "#706552"], tint: "#E3D5B8", ink: ["#FFF5F2EA", "#FFC5BCAE", "#FFE0D8C8", "#FFEBE6DC", "#FF6B6559"], star: "#50E8D8B5", diamond: [0.95, 0.9, 0.78])),
        AyuBankCardItem(id: "chase_sapphire", region: "global", titleRu: "Chase Sapphire", titleEn: "Chase Sapphire", subRu: "Сапфировый металл • VISA Infinite", subEn: "Sapphire Metal • VISA Infinite", net: "visa_infinite", adminOnly: false, hasLogo: false, texture: "/textures/chase_sapphire.png?v4", light: false, finish: "metal", colors: AyuBankCardColors(bg: ["#0A1D42", "#163B7A", "#0B224D"], glow: "#4A8BFF", edge: ["#081736", "#2559B0"], rim: ["#0E295E", "#528CE8"], tint: "#9AC2FF", ink: ["#FFFFFF", "#FFB8D4FA", "#E6D8E8FF", "#F2FFFFFF", "#FF486FA8"], star: "#88FFFFFF", diamond: [0.72, 0.88, 1.0])),
        AyuBankCardItem(id: "revolut_metal", region: "global", titleRu: "Revolut Metal", titleEn: "Revolut Metal", subRu: "Шлифованная сталь • VISA", subEn: "Space Grey Steel • VISA", net: "visa", adminOnly: false, hasLogo: false, texture: "/textures/revolut_metal.png?v4", light: false, finish: "metal", colors: AyuBankCardColors(bg: ["#353942", "#20232A", "#121418"], glow: "#A8B4C4", edge: ["#181A1F", "#555C69"], rim: ["#262A32", "#7E8796"], tint: "#DCE3EE", ink: ["#FFFFFF", "#FFBEC6D4", "#E8DDE3ED", "#F2FFFFFF", "#FF697180"], star: "#70FFFFFF", diamond: [0.86, 0.9, 0.96])),
        AyuBankCardItem(id: "monzo", region: "global", titleRu: "Monzo Hot Coral", titleEn: "Monzo Hot Coral", subRu: "Флуоресцентный коралл • Mastercard", subEn: "Hot Coral • Mastercard", net: "mastercard", adminOnly: false, hasLogo: false, texture: "/textures/monzo.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#FF5647", "#FF4336", "#E83326"], glow: "#FF9688", edge: ["#B5241B", "#FF7263"], rim: ["#C92C20", "#FF8C7F"], tint: "#FFBDB5", ink: ["#FFFFFF", "#E8FFE3DF", "#ECFFF0EE", "#F2FFFFFF", "#FF8C1D14"], star: "#B0FFFFFF", diamond: [1.0, 0.85, 0.82])),
        AyuBankCardItem(id: "wise", region: "global", titleRu: "Wise", titleEn: "Wise", subRu: "Яркий лайм • VISA", subEn: "Bright Green • VISA", net: "visa", adminOnly: false, hasLogo: false, texture: "/textures/wise.png?v4", light: true, finish: "matte", colors: AyuBankCardColors(bg: ["#9FE870", "#8CE058", "#75D03E"], glow: "#D2FFB3", edge: ["#49961D", "#A6F277"], rim: ["#55AB24", "#C5FF9E"], tint: "#E3FFD1", ink: ["#FF163300", "#FF2A5409", "#FF224706", "#FF163300", "#FF3B6E14"], star: "#44163300", diamond: [0.22, 0.45, 0.12])),
        AyuBankCardItem(id: "bofa", region: "global", titleRu: "Bank of America", titleEn: "Bank of America", subRu: "Красная классика • VISA", subEn: "Customized Cash • VISA", net: "visa", adminOnly: false, hasLogo: false, texture: "/textures/bofa.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#D3112B", "#B80E25", "#8F091B"], glow: "#FF526B", edge: ["#6B0715", "#E3243E"], rim: ["#820B1B", "#FF5C73"], tint: "#FF9EAD", ink: ["#FFFFFF", "#FFF2D4D9", "#F0FFF0F2", "#F2FFFFFF", "#FF6E0A18"], star: "#AAFFFFFF", diamond: [1.0, 0.8, 0.84])),
        AyuBankCardItem(id: "mono_azov", region: "admin", titleRu: "monobank × АЗОВ.ONE", titleEn: "monobank × AZOV.ONE", subRu: "Эксклюзив • VISA", subEn: "Exclusive • VISA", net: "visa", adminOnly: true, hasLogo: true, texture: "/textures/mono_azov.png?v4", light: false, finish: "matte", colors: AyuBankCardColors(bg: ["#121316", "#0B0C0E", "#07080A"], glow: "#E52B34", edge: ["#141012", "#D9262E"], rim: ["#241C1E", "#FF424B"], tint: "#FF8088", ink: ["#FFFFFF", "#E6E8EE", "#F0F2F6", "#F5FFFFFF", "#9CA4B2"], star: "#55FF6B70", diamond: [1.0, 0.34, 0.38])),
        AyuBankCardItem(id: "mono_bridge", region: "admin", titleRu: "monobank × Кримський міст", titleEn: "monobank × Crimean Bridge", subRu: "Эксклюзив • VISA", subEn: "Exclusive • VISA", net: "visa", adminOnly: true, hasLogo: true, texture: "/textures/mono_bridge.png?v4", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#2B3642", "#1D2630", "#111820"], glow: "#FF9A3C", edge: ["#1A2634", "#E68232"], rim: ["#243547", "#FFA94D"], tint: "#FFD094", ink: ["#FFFFFF", "#F0F4FA", "#F5F8FC", "#FFFFFF", "#B8C6D6"], star: "#66FFD280", diamond: [1.0, 0.78, 0.45])),
        AyuBankCardItem(id: "stock", region: "stock", titleRu: "Стандартная (Telegram)", titleEn: "Default (Telegram)", subRu: "Оригинальный дизайн Gram", subEn: "Original Gram design", net: "none", adminOnly: false, hasLogo: true, texture: "", light: false, finish: "gloss", colors: AyuBankCardColors(bg: ["#16ABF9", "#088FEE", "#006EDB"], glow: "#6DDCFF", edge: ["#2368D5", "#278FF7"], rim: ["#2368D5", "#278FF7"], tint: "#54ACFF", ink: ["#FFFFFF", "#FF87EFFF", "#FF6DDCFF", "#FFFFFF", "#FF025A9C"], star: "#D8FFFFFF", diamond: [0.0, 0.48, 1.0])),
    ]
}
