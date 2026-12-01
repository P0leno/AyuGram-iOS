import Foundation
import SwiftSignalKit
import TelegramCore
import SGSimpleSettings

public enum AyuBankCardBotSync {
    public static let botUsername = "exterawalletcardsbot"
    public static var presentSettingsHandler: ((AccountContext) -> Void)?

    private static let lock = NSLock()
    private static var cachedBotId: EnginePeer.Id?
    private static var inflightFetches: Set<Int64> = []

    public static func bareUserId(from peerId: EnginePeer.Id) -> Int64 {
        return peerId.id._internalGetInt64Value()
    }

    public static func presentSettings(context: AccountContext) {
        DispatchQueue.main.async {
            self.presentSettingsHandler?(context)
        }
    }

    private static func resolveBotId(context: AccountContext, completion: @escaping (EnginePeer.Id?) -> Void) {
        self.lock.lock()
        let cached = self.cachedBotId
        self.lock.unlock()
        if let cached {
            completion(cached)
            return
        }
        let _ = (context.engine.peers.resolvePeerByName(name: self.botUsername, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer.Id?, NoError> in
            switch result {
            case .progress:
                return .complete()
            case let .result(peer):
                return .single(peer?.id)
            }
        }
        |> take(1)
        |> deliverOnMainQueue).start(next: { botId in
            if let botId {
                self.lock.lock()
                self.cachedBotId = botId
                self.lock.unlock()
            }
            completion(botId)
        })
    }

    private static func extractRecord(from results: [ChatContextResult]) -> AyuBankCardSyncRecord? {
        for item in results {
            var candidates: [String] = []
            switch item {
            case let .externalReference(ref):
                if let title = ref.title { candidates.append(title) }
                if let desc = ref.description { candidates.append(desc) }
                candidates.append(contentsOf: self.messageTexts(ref.message))
            case let .internalReference(ref):
                if let title = ref.title { candidates.append(title) }
                if let desc = ref.description { candidates.append(desc) }
                candidates.append(contentsOf: self.messageTexts(ref.message))
            }
            for text in candidates {
                if let record = AyuBankCardSyncCache.parseWirePayload(text) {
                    return record
                }
            }
        }
        return nil
    }

    private static func messageTexts(_ message: ChatContextResultMessage) -> [String] {
        switch message {
        case let .auto(caption, _, _):
            return [caption]
        case let .text(text, _, _, _, _, _):
            return [text]
        case let .webpage(text, _, _, _, _):
            return [text]
        case let .widget(_, caption, _, _):
            return [caption]
        default:
            return []
        }
    }

    public static func fetchDesign(context: AccountContext, userId: Int64, completion: ((AyuBankCardSyncRecord?) -> Void)? = nil) {
        guard AyuBankCardSettings.current.syncEnabled, userId > 0 else {
            completion?(AyuBankCardSyncCache.shared.record(for: userId))
            return
        }
        self.lock.lock()
        if self.inflightFetches.contains(userId) {
            self.lock.unlock()
            return
        }
        self.inflightFetches.insert(userId)
        self.lock.unlock()

        self.resolveBotId(context: context) { botId in
            guard let botId else {
                self.lock.lock()
                self.inflightFetches.remove(userId)
                self.lock.unlock()
                completion?(AyuBankCardSyncCache.shared.record(for: userId))
                return
            }
            let nonce = UInt32.random(in: 1000...999999)
            let query = "get:\(userId)#\(nonce)"
            let _ = (context.engine.messages.requestChatContextResults(
                botId: botId,
                peerId: context.account.peerId,
                query: query,
                offset: ""
            )
            |> `catch` { _ -> Signal<RequestChatContextResultsResult?, NoError> in
                return .single(nil)
            }
            |> take(1)
            |> deliverOnMainQueue).start(next: { result in
                self.lock.lock()
                self.inflightFetches.remove(userId)
                self.lock.unlock()

                if let result, let record = self.extractRecord(from: result.results.results) {
                    let fixed = AyuBankCardSyncRecord(
                        u: record.u > 0 ? record.u : userId,
                        b: record.b,
                        l: record.l,
                        s: record.s,
                        h: record.h,
                        t: record.t
                    )
                    AyuBankCardSyncCache.shared.store(fixed)
                    completion?(fixed)
                } else {
                    completion?(AyuBankCardSyncCache.shared.record(for: userId))
                }
            })
        }
    }

    public static func publishDesign(context: AccountContext, settings: AyuBankCardSettings, completion: ((Bool) -> Void)? = nil) {
        let userId = self.bareUserId(from: context.account.peerId)
        let bankId = settings.enabled ? AyuBankCardSyncCache.sanitizeBankId(settings.bankId) : "stock"
        let record = AyuBankCardSyncRecord(
            u: userId,
            b: bankId,
            l: settings.showPaymentLogo,
            s: settings.showSparkles,
            h: settings.showSheen,
            t: Int64(Date().timeIntervalSince1970)
        )
        AyuBankCardSyncCache.shared.store(record)

        guard settings.syncEnabled, userId > 0 else {
            completion?(false)
            return
        }
        self.resolveBotId(context: context) { botId in
            guard let botId else {
                completion?(false)
                return
            }
            let flags = "\(settings.showPaymentLogo ? 1 : 0)\(settings.showSparkles ? 1 : 0)\(settings.showSheen ? 1 : 0)"
            let nonce = UInt32.random(in: 1000...999999)
            let query = "set:\(userId):\(bankId):\(flags)#\(nonce)"
            let _ = (context.engine.messages.requestChatContextResults(
                botId: botId,
                peerId: context.account.peerId,
                query: query,
                offset: ""
            )
            |> `catch` { _ -> Signal<RequestChatContextResultsResult?, NoError> in
                return .single(nil)
            }
            |> take(1)
            |> deliverOnMainQueue).start(next: { result in
                completion?(result != nil)
            })
        }
    }
}
