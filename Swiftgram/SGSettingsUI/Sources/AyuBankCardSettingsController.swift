import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import UndoUI
import SGSimpleSettings

private enum AyuBankCardSection: Int32 {
    case main
    case effects
    case sync
    case catalog
}

private enum AyuBankCardEntry: ItemListNodeEntry {
    case mainHeader(Int, String)
    case enabledToggle(Int, String, Bool)
    case changeButtonToggle(Int, String, Bool)

    case effectsHeader(Int, String)
    case paymentLogoToggle(Int, String, Bool)
    case sparklesToggle(Int, String, Bool)
    case sheenToggle(Int, String, Bool)

    case syncHeader(Int, String)
    case syncToggle(Int, String, Bool)
    case syncAction(Int, String)
    case syncNote(Int, String)

    case regionHeader(Int, String)
    case bankItem(Int, AyuBankCardItem, Bool, Bool)

    var section: ItemListSectionId {
        switch self {
        case .mainHeader, .enabledToggle, .changeButtonToggle:
            return AyuBankCardSection.main.rawValue
        case .effectsHeader, .paymentLogoToggle, .sparklesToggle, .sheenToggle:
            return AyuBankCardSection.effects.rawValue
        case .syncHeader, .syncToggle, .syncAction, .syncNote:
            return AyuBankCardSection.sync.rawValue
        case .regionHeader, .bankItem:
            return AyuBankCardSection.catalog.rawValue
        }
    }

    var stableId: Int {
        switch self {
        case let .mainHeader(id, _),
             let .enabledToggle(id, _, _),
             let .changeButtonToggle(id, _, _),
             let .effectsHeader(id, _),
             let .paymentLogoToggle(id, _, _),
             let .sparklesToggle(id, _, _),
             let .sheenToggle(id, _, _),
             let .syncHeader(id, _),
             let .syncToggle(id, _, _),
             let .syncAction(id, _),
             let .syncNote(id, _),
             let .regionHeader(id, _),
             let .bankItem(id, _, _, _):
            return id
        }
    }

    static func < (lhs: AyuBankCardEntry, rhs: AyuBankCardEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! AyuBankCardArguments
        switch self {
        case let .mainHeader(_, text),
             let .effectsHeader(_, text),
             let .syncHeader(_, text),
             let .regionHeader(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .enabledToggle(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { args.setEnabled($0) }
            )
        case let .changeButtonToggle(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { args.setShowChangeButton($0) }
            )
        case let .paymentLogoToggle(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { args.setShowPaymentLogo($0) }
            )
        case let .sparklesToggle(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { args.setShowSparkles($0) }
            )
        case let .sheenToggle(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { args.setShowSheen($0) }
            )
        case let .syncToggle(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { args.setSyncEnabled($0) }
            )
        case let .syncAction(_, title):
            return ItemListActionItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                kind: .generic,
                alignment: .natural,
                sectionId: self.section,
                style: .blocks,
                action: { args.syncNow() }
            )
        case let .syncNote(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .bankItem(_, card, selected, isRussian):
            let title = card.localizedTitle(isRussian: isRussian)
            let subtitle = card.localizedSubtitle(isRussian: isRussian)
            let displayTitle = subtitle.isEmpty ? title : "\(title) (\(subtitle))"
            let colorHex = AyuBankCardCatalogStore.parseHexRGB(card.colors.bg.first) ?? 0x088FEE
            let icon = generateImage(CGSize(width: 28.0, height: 20.0), contextGenerator: { size, ctx in
                ctx.clear(CGRect(origin: .zero, size: size))
                let path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 5.0)
                ctx.setFillColor(UIColor(rgb: colorHex).cgColor)
                ctx.addPath(path.cgPath)
                ctx.fillPath()
                if card.light {
                    ctx.setStrokeColor(UIColor(rgb: 0x000000, alpha: 0.15).cgColor)
                    ctx.setLineWidth(1.0)
                    ctx.addPath(path.cgPath)
                    ctx.strokePath()
                }
            })
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                icon: icon,
                title: displayTitle,
                style: .right,
                checked: selected,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: { args.selectBank(card) }
            )
        }
    }
}

private final class AyuBankCardArguments {
    let setEnabled: (Bool) -> Void
    let setShowChangeButton: (Bool) -> Void
    let setShowPaymentLogo: (Bool) -> Void
    let setShowSparkles: (Bool) -> Void
    let setShowSheen: (Bool) -> Void
    let setSyncEnabled: (Bool) -> Void
    let syncNow: () -> Void
    let selectBank: (AyuBankCardItem) -> Void

    init(
        setEnabled: @escaping (Bool) -> Void,
        setShowChangeButton: @escaping (Bool) -> Void,
        setShowPaymentLogo: @escaping (Bool) -> Void,
        setShowSparkles: @escaping (Bool) -> Void,
        setShowSheen: @escaping (Bool) -> Void,
        setSyncEnabled: @escaping (Bool) -> Void,
        syncNow: @escaping () -> Void,
        selectBank: @escaping (AyuBankCardItem) -> Void
    ) {
        self.setEnabled = setEnabled
        self.setShowChangeButton = setShowChangeButton
        self.setShowPaymentLogo = setShowPaymentLogo
        self.setShowSparkles = setShowSparkles
        self.setShowSheen = setShowSheen
        self.setSyncEnabled = setSyncEnabled
        self.syncNow = syncNow
        self.selectBank = selectBank
    }
}

public func ayuBankCardSettingsController(context: AccountContext) -> ViewController {
    let statePromise = ValuePromise<Int>(0, ignoreRepeated: false)
    let stateValue = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        let next = stateValue.modify { $0 + 1 }
        statePromise.set(next)
    }

    AyuBankCardCatalogStore.shared.refreshCatalog { _ in
        bump()
    }

    var presentToast: ((String) -> Void)?

    let args = AyuBankCardArguments(
        setEnabled: { value in
            AyuBankCardSettings.update { $0.enabled = value }
            AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current)
            bump()
        },
        setShowChangeButton: { value in
            AyuBankCardSettings.update { $0.showChangeButton = value }
            bump()
        },
        setShowPaymentLogo: { value in
            AyuBankCardSettings.update { $0.showPaymentLogo = value }
            AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current)
            bump()
        },
        setShowSparkles: { value in
            AyuBankCardSettings.update { $0.showSparkles = value }
            AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current)
            bump()
        },
        setShowSheen: { value in
            AyuBankCardSettings.update { $0.showSheen = value }
            AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current)
            bump()
        },
        setSyncEnabled: { value in
            AyuBankCardSettings.update { $0.syncEnabled = value }
            if value {
                AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current)
            }
            bump()
        },
        syncNow: {
            AyuBankCardCatalogStore.shared.refreshCatalog { _ in
                bump()
            }
            AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current) { ok in
                let lang = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
                let isRu = lang.hasPrefix("ru") || lang.hasPrefix("uk") || lang.hasPrefix("be")
                let text = ok
                    ? (isRu ? "Каталог обновлён, карта сохранена в боте" : "Catalog refreshed and card synced")
                    : (isRu ? "Каталог обновлён локально" : "Catalog refreshed locally")
                presentToast?(text)
                bump()
            }
        },
        selectBank: { card in
            AyuBankCardCatalogStore.shared.ensureTexture(for: card)
            AyuBankCardSettings.update {
                $0.bankId = card.id
                if card.id != "stock" {
                    $0.enabled = true
                }
            }
            AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current)
            bump()
        }
    )

    let signal = combineLatest(context.sharedContext.presentationData, statePromise.get())
    |> map { presentationData, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let isRu = lang.hasPrefix("ru") || lang.hasPrefix("uk") || lang.hasPrefix("be")
        let settings = AyuBankCardSettings.current
        let cards = AyuBankCardCatalogStore.shared.cards.filter { !$0.adminOnly }

        var entries: [AyuBankCardEntry] = []
        entries.append(.mainHeader(0, isRu ? "ОСНОВНЫЕ НАСТРОЙКИ" : "GENERAL"))
        entries.append(.enabledToggle(1, isRu ? "Включить дизайн банковских карт" : "Enable bank card designs", settings.enabled))
        entries.append(.changeButtonToggle(2, isRu ? "Кнопка «Изменить вид» под картой" : "Show \"Change Design\" button", settings.showChangeButton))

        entries.append(.effectsHeader(10, isRu ? "ЭЛЕМЕНТЫ И ЭФФЕКТЫ КАРТЫ" : "CARD EFFECTS"))
        entries.append(.paymentLogoToggle(11, isRu ? "Логотип платёжной системы" : "Payment system logo", settings.showPaymentLogo))
        entries.append(.sparklesToggle(12, isRu ? "Искры и блёстки на карте" : "Sparkles & glints", settings.showSparkles))
        entries.append(.sheenToggle(13, isRu ? "Металлические блики и фактура" : "Metallic sheen & finish", settings.showSheen))

        entries.append(.syncHeader(20, isRu ? "СИНХРОНИЗАЦИЯ ЧЕРЕЗ БОТА" : "BOT SYNC"))
        entries.append(.syncToggle(21, isRu ? "Сохранять карту в @exterawalletcardsbot" : "Sync via @exterawalletcardsbot", settings.syncEnabled))
        entries.append(.syncAction(22, isRu ? "Обновить каталог и синхронизировать" : "Refresh catalog & sync now"))
        let cachedPeers = AyuBankCardSyncCache.shared.cachedCount
        let syncDesc = isRu
            ? "Карт в каталоге: \(cards.count) • Кэш пользователей: \(cachedPeers)"
            : "Catalog cards: \(cards.count) • Cached peers: \(cachedPeers)"
        entries.append(.syncNote(23, syncDesc))

        let regionOrder: [(String, String)] = isRu
            ? [("stock", "СТАНДАРТНАЯ"), ("ru", "РОССИЯ"), ("ua", "УКРАИНА"), ("by", "БЕЛАРУСЬ"), ("lv", "ЛАТВИЯ"), ("global", "МИР")]
            : [("stock", "STOCK"), ("ru", "RUSSIA"), ("ua", "UKRAINE"), ("by", "BELARUS"), ("lv", "LATVIA"), ("global", "GLOBAL")]

        var nextId = 100
        for (regionKey, regionTitle) in regionOrder {
            let group = cards.filter { $0.region == regionKey }
            guard !group.isEmpty else { continue }
            entries.append(.regionHeader(nextId, regionTitle))
            nextId += 1
            for card in group {
                entries.append(.bankItem(nextId, card, settings.bankId == card.id, isRu))
                nextId += 1
            }
        }

        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text(isRu ? "Дизайн 3D-карты" : "Wallet Bank Cards"),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: entries,
            style: .blocks,
            animateChanges: false
        )
        return (controllerState, (listState, args))
    }

    let controller = ItemListController(context: context, state: signal)
    presentToast = { [weak controller] text in
        guard let controller else { return }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        controller.present(
            UndoOverlayController(
                presentationData: presentationData,
                content: .succeed(text: text, timeout: 2.5, customUndoText: nil),
                elevatedLayout: false,
                action: { _ in false }
            ),
            in: .current
        )
    }
    return controller
}
