import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import UndoUI
import SGSimpleSettings

private enum AyuBankCardSection: Int32 {
    case main
    case balance
    case custom
    case tgStyles
    case effects
    case sync
    case catalog
    case danger
}

private enum AyuBankCardEntry: ItemListNodeEntry {
    case mainHeader(Int, String)
    case enabledToggle(Int, String, Bool)

    case balanceHeader(Int, String)
    case customBalanceToggle(Int, String, Bool)
    case customBalanceValue(Int, String, String)

    case customHeader(Int, String)
    case createCustomStyle(Int, String)
    case importCustomStyle(Int, String)
    case customStyleItem(Int, AyuCustomCardStyle, Bool)

    case tgHeader(Int, String)
    case tgStyleItem(Int, AyuBankCardItem, Bool, Bool)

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

    case dangerResetAll(Int, String)

    var section: ItemListSectionId {
        switch self {
        case .mainHeader, .enabledToggle:
            return AyuBankCardSection.main.rawValue
        case .balanceHeader, .customBalanceToggle, .customBalanceValue:
            return AyuBankCardSection.balance.rawValue
        case .customHeader, .createCustomStyle, .importCustomStyle, .customStyleItem:
            return AyuBankCardSection.custom.rawValue
        case .tgHeader, .tgStyleItem:
            return AyuBankCardSection.tgStyles.rawValue
        case .effectsHeader, .paymentLogoToggle, .sparklesToggle, .sheenToggle:
            return AyuBankCardSection.effects.rawValue
        case .syncHeader, .syncToggle, .syncAction, .syncNote:
            return AyuBankCardSection.sync.rawValue
        case .regionHeader, .bankItem:
            return AyuBankCardSection.catalog.rawValue
        case .dangerResetAll:
            return AyuBankCardSection.danger.rawValue
        }
    }

    var stableId: Int {
        switch self {
        case let .mainHeader(id, _),
             let .enabledToggle(id, _, _),
             let .balanceHeader(id, _),
             let .customBalanceToggle(id, _, _),
             let .customBalanceValue(id, _, _),
             let .customHeader(id, _),
             let .createCustomStyle(id, _),
             let .importCustomStyle(id, _),
             let .customStyleItem(id, _, _),
             let .tgHeader(id, _),
             let .tgStyleItem(id, _, _, _),
             let .effectsHeader(id, _),
             let .paymentLogoToggle(id, _, _),
             let .sparklesToggle(id, _, _),
             let .sheenToggle(id, _, _),
             let .syncHeader(id, _),
             let .syncToggle(id, _, _),
             let .syncAction(id, _),
             let .syncNote(id, _),
             let .regionHeader(id, _),
             let .bankItem(id, _, _, _),
             let .dangerResetAll(id, _):
            return id
        }
    }

    static func < (lhs: AyuBankCardEntry, rhs: AyuBankCardEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    private static func makeColorSwatch(hex: String?, light: Bool) -> UIImage? {
        let colorHex = AyuBankCardCatalogStore.parseHexRGB(hex) ?? 0x088FEE
        return generateImage(CGSize(width: 28.0, height: 20.0), contextGenerator: { size, ctx in
            ctx.clear(CGRect(origin: .zero, size: size))
            let path = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 5.0)
            ctx.setFillColor(UIColor(rgb: colorHex).cgColor)
            ctx.addPath(path.cgPath)
            ctx.fillPath()
            if light {
                ctx.setStrokeColor(UIColor(rgb: 0x000000, alpha: 0.15).cgColor)
                ctx.setLineWidth(1.0)
                ctx.addPath(path.cgPath)
                ctx.strokePath()
            }
        })
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! AyuBankCardArguments
        switch self {
        case let .mainHeader(_, text),
             let .balanceHeader(_, text),
             let .customHeader(_, text),
             let .tgHeader(_, text),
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
        case let .customBalanceToggle(_, title, value):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                value: value,
                sectionId: self.section,
                style: .blocks,
                updated: { args.setCustomBalanceEnabled($0) }
            )
        case let .customBalanceValue(_, title, label):
            return ItemListDisclosureItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                label: label,
                sectionId: self.section,
                style: .blocks,
                action: { args.editCustomBalance() }
            )
        case let .createCustomStyle(_, title):
            return ItemListActionItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                kind: .generic,
                alignment: .natural,
                sectionId: self.section,
                style: .blocks,
                action: { args.createCustomStyle() }
            )
        case let .importCustomStyle(_, title):
            return ItemListActionItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                kind: .generic,
                alignment: .natural,
                sectionId: self.section,
                style: .blocks,
                action: { args.importCustomStyle() }
            )
        case let .customStyleItem(_, style, selected):
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                icon: Self.makeColorSwatch(hex: style.innerColor, light: style.light),
                title: style.name,
                style: .right,
                checked: selected,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: { args.openCustomStyleMenu(style) }
            )
        case let .tgStyleItem(_, card, selected, isRussian):
            let title = card.localizedTitle(isRussian: isRussian)
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                icon: Self.makeColorSwatch(hex: card.colors.bg.first, light: card.light),
                title: title,
                style: .right,
                checked: selected,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: { args.selectPreset(card) }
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
            return ItemListCheckboxItem(
                presentationData: presentationData,
                systemStyle: .glass,
                icon: Self.makeColorSwatch(hex: card.colors.bg.first, light: card.light),
                title: displayTitle,
                style: .right,
                checked: selected,
                zeroSeparatorInsets: false,
                sectionId: self.section,
                action: { args.selectPreset(card) }
            )
        case let .dangerResetAll(_, title):
            return ItemListActionItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: title,
                kind: .destructive,
                alignment: .natural,
                sectionId: self.section,
                style: .blocks,
                action: { args.resetAll() }
            )
        }
    }
}

private final class AyuBankCardArguments {
    let setEnabled: (Bool) -> Void
    let setCustomBalanceEnabled: (Bool) -> Void
    let editCustomBalance: () -> Void
    let createCustomStyle: () -> Void
    let importCustomStyle: () -> Void
    let openCustomStyleMenu: (AyuCustomCardStyle) -> Void
    let setShowPaymentLogo: (Bool) -> Void
    let setShowSparkles: (Bool) -> Void
    let setShowSheen: (Bool) -> Void
    let setSyncEnabled: (Bool) -> Void
    let syncNow: () -> Void
    let selectPreset: (AyuBankCardItem) -> Void
    let resetAll: () -> Void

    init(
        setEnabled: @escaping (Bool) -> Void,
        setCustomBalanceEnabled: @escaping (Bool) -> Void,
        editCustomBalance: @escaping () -> Void,
        createCustomStyle: @escaping () -> Void,
        importCustomStyle: @escaping () -> Void,
        openCustomStyleMenu: @escaping (AyuCustomCardStyle) -> Void,
        setShowPaymentLogo: @escaping (Bool) -> Void,
        setShowSparkles: @escaping (Bool) -> Void,
        setShowSheen: @escaping (Bool) -> Void,
        setSyncEnabled: @escaping (Bool) -> Void,
        syncNow: @escaping () -> Void,
        selectPreset: @escaping (AyuBankCardItem) -> Void,
        resetAll: @escaping () -> Void
    ) {
        self.setEnabled = setEnabled
        self.setCustomBalanceEnabled = setCustomBalanceEnabled
        self.editCustomBalance = editCustomBalance
        self.createCustomStyle = createCustomStyle
        self.importCustomStyle = importCustomStyle
        self.openCustomStyleMenu = openCustomStyleMenu
        self.setShowPaymentLogo = setShowPaymentLogo
        self.setShowSparkles = setShowSparkles
        self.setShowSheen = setShowSheen
        self.setSyncEnabled = setSyncEnabled
        self.syncNow = syncNow
        self.selectPreset = selectPreset
        self.resetAll = resetAll
    }
}

private final class AyuCardStyleMediaHelper: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIDocumentPickerDelegate, UIColorPickerViewControllerDelegate {
    var onImagePicked: ((Data) -> Void)?
    var onFilePicked: ((String) -> Void)?
    var onColorPicked: ((String) -> Void)?

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        guard let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage else { return }
        if let jpeg = image.jpegData(compressionQuality: 0.85) {
            self.onImagePicked?(jpeg)
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            self.onFilePicked?(text)
        }
    }

    @available(iOS 14.0, *)
    func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) {
        self.onColorPicked?(Self.hexString(from: viewController.selectedColor))
    }

    @available(iOS 14.0, *)
    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        self.onColorPicked?(Self.hexString(from: viewController.selectedColor))
    }

    private static func hexString(from color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(round(min(max(r, 0), 1) * 255)), Int(round(min(max(g, 0), 1) * 255)), Int(round(min(max(b, 0), 1) * 255)))
    }
}

public func ayuBankCardSettingsController(context: AccountContext) -> ViewController {
    let statePromise = ValuePromise<Int>(0, ignoreRepeated: false)
    let stateValue = Atomic<Int>(value: 0)
    let bump: () -> Void = {
        let next = stateValue.modify { $0 + 1 }
        statePromise.set(next)
    }

    let mediaHelper = AyuCardStyleMediaHelper()

    AyuBankCardCatalogStore.shared.refreshCatalog { _ in
        bump()
    }

    weak var controllerRef: ItemListController?
    let presentToast: (String) -> Void = { text in
        guard let controller = controllerRef else { return }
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

    let isRussianUI: () -> Bool = {
        let lang = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        return lang.hasPrefix("ru") || lang.hasPrefix("uk") || lang.hasPrefix("be")
    }

    let pickPhotoForStyle: (String) -> Void = { styleId in
        mediaHelper.onImagePicked = { jpegData in
            AyuBankCardCatalogStore.shared.saveCustomBackground(jpegData, for: styleId)
            AyuBankCardSettings.update {
                $0.enabled = true
                $0.selectedCustomStyleId = styleId
            }
            bump()
            presentToast(isRussianUI() ? "Фон карты обновлён" : "Card background updated")
        }
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.allowsEditing = true
        picker.delegate = mediaHelper
        controllerRef?.view.window?.rootViewController?.present(picker, animated: true)
    }

    let pickColorForStyle: (String, Int, String) -> Void = { styleId, slot, initialHex in
        let startColor = AyuBankCardCatalogStore.parseHexRGB(initialHex).map { UIColor(rgb: $0) } ?? UIColor(rgb: 0x2ECC71)
        mediaHelper.onColorPicked = { hex in
            AyuBankCardSettings.update {
                if let idx = $0.customStyles.firstIndex(where: { $0.id == styleId }) {
                    if slot == 0 {
                        $0.customStyles[idx].innerColor = hex
                    } else if slot == 1 {
                        $0.customStyles[idx].outerColor = hex
                    } else {
                        $0.customStyles[idx].patternColor = hex
                    }
                    $0.enabled = true
                    $0.selectedCustomStyleId = styleId
                }
            }
            bump()
        }
        if #available(iOS 14.0, *) {
            let picker = UIColorPickerViewController()
            picker.selectedColor = startColor
            picker.supportsAlpha = false
            picker.delegate = mediaHelper
            controllerRef?.view.window?.rootViewController?.present(picker, animated: true)
        }
    }

    let args = AyuBankCardArguments(
        setEnabled: { value in
            AyuBankCardSettings.update { $0.enabled = value }
            AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current)
            bump()
        },
        setCustomBalanceEnabled: { value in
            AyuBankCardSettings.update { $0.customBalanceEnabled = value }
            bump()
        },
        editCustomBalance: {
            let isRu = isRussianUI()
            let alert = UIAlertController(
                title: isRu ? "Кастомный баланс (GRAM)" : "Custom Balance (GRAM)",
                message: isRu ? "Введите сумму для отображения на 3D-карте" : "Enter amount to display on the 3D card",
                preferredStyle: .alert
            )
            alert.addTextField { tf in
                tf.keyboardType = .decimalPad
                let cur = AyuBankCardSettings.current.customBalanceAmount
                tf.text = cur > 0 ? String(format: "%g", cur) : ""
                tf.placeholder = "1000"
            }
            alert.addAction(UIAlertAction(title: isRu ? "Отмена" : "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: isRu ? "Сохранить" : "Save", style: .default) { _ in
                let raw = alert.textFields?.first?.text?.replacingOccurrences(of: ",", with: ".") ?? "0"
                let val = max(0.0, Double(raw) ?? 0.0)
                AyuBankCardSettings.update {
                    $0.customBalanceEnabled = true
                    $0.customBalanceAmount = val
                }
                bump()
            })
            controllerRef?.view.window?.rootViewController?.present(alert, animated: true)
        },
        createCustomStyle: {
            let isRu = isRussianUI()
            let presets: [(String, String, String, Bool)] = [
                ("Neon Lime & Cyan", "#00F5A0", "#00D9F5", true),
                ("Sunset Coral", "#FF512F", "#DD2476", false),
                ("Pastel Lavender", "#E0C3FC", "#8EC5FC", true),
                ("Royal Violet", "#7F00FF", "#E100FF", false),
                ("Titanium White", "#F8FAFC", "#CBD5E1", true),
                ("Carbon Stealth", "#232526", "#0F1012", false),
                ("Rose Gold", "#F6D365", "#FDA085", true),
                ("Deep Emerald", "#11998E", "#0B4F3A", false),
            ]
            let sheet = UIAlertController(
                title: isRu ? "Создать кастомный стиль" : "Create Custom Style",
                message: isRu ? "Выберите способ или готовую палитру. После создания цвета можно точно подкрутить через палитру iOS." : "Pick a creation method or quick palette.",
                preferredStyle: .actionSheet
            )
            sheet.addAction(UIAlertAction(title: isRu ? "Выбрать цвета на палитре iOS" : "Full iOS Color Picker", style: .default) { _ in
                let style = AyuCustomCardStyle(
                    name: isRu ? "Мой стиль" : "My Style",
                    innerColor: "#2ECC71",
                    outerColor: "#0E6B32",
                    patternColor: "#FFFFFF"
                )
                AyuBankCardSettings.update {
                    $0.enabled = true
                    $0.customStyles.append(style)
                    $0.selectedCustomStyleId = style.id
                }
                bump()
                pickColorForStyle(style.id, 0, style.innerColor)
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Создать с фото из галереи" : "Create with Photo Background", style: .default) { _ in
                let style = AyuCustomCardStyle(
                    name: isRu ? "Фото-стиль" : "Photo Style",
                    innerColor: "#1E293B",
                    outerColor: "#0F172A",
                    patternColor: "#FFFFFF"
                )
                AyuBankCardSettings.update {
                    $0.enabled = true
                    $0.customStyles.append(style)
                    $0.selectedCustomStyleId = style.id
                }
                bump()
                pickPhotoForStyle(style.id)
            })
            for (title, c1, c2, light) in presets {
                sheet.addAction(UIAlertAction(title: title, style: .default) { _ in
                    let style = AyuCustomCardStyle(
                        name: title,
                        innerColor: c1,
                        outerColor: c2,
                        patternColor: light ? "#1A1D24" : "#FFFFFF",
                        light: light
                    )
                    AyuBankCardSettings.update {
                        $0.enabled = true
                        $0.customStyles.append(style)
                        $0.selectedCustomStyleId = style.id
                    }
                    bump()
                })
            }
            sheet.addAction(UIAlertAction(title: isRu ? "Отмена" : "Cancel", style: .cancel))
            controllerRef?.view.window?.rootViewController?.present(sheet, animated: true)
        },
        importCustomStyle: {
            let isRu = isRussianUI()
            let sheet = UIAlertController(
                title: isRu ? "Импорт стиля" : "Import Style",
                message: nil,
                preferredStyle: .actionSheet
            )
            sheet.addAction(UIAlertAction(title: isRu ? "Из буфера обмена" : "From Clipboard", style: .default) { _ in
                if let clip = UIPasteboard.general.string,
                   let imported = AyuBankCardCatalogStore.shared.importCustomStyle(from: clip) {
                    bump()
                    presentToast((isRu ? "Импортировано: " : "Imported: ") + imported.name)
                } else {
                    presentToast(isRu ? "Некорректный JSON стиля в буфере" : "Invalid style JSON in clipboard")
                }
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Выбрать файл (.ayustyle / .json)" : "Choose File", style: .default) { _ in
                mediaHelper.onFilePicked = { text in
                    if let imported = AyuBankCardCatalogStore.shared.importCustomStyle(from: text) {
                        bump()
                        presentToast((isRu ? "Импортировано: " : "Imported: ") + imported.name)
                    } else {
                        presentToast(isRu ? "Некорректный файл стиля" : "Invalid style file")
                    }
                }
                let picker = UIDocumentPickerViewController(documentTypes: ["public.json", "public.text", "public.data"], in: .import)
                picker.delegate = mediaHelper
                controllerRef?.view.window?.rootViewController?.present(picker, animated: true)
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Отмена" : "Cancel", style: .cancel))
            controllerRef?.view.window?.rootViewController?.present(sheet, animated: true)
        },
        openCustomStyleMenu: { style in
            let isRu = isRussianUI()
            let sheet = UIAlertController(title: style.name, message: "\(style.innerColor) → \(style.outerColor)", preferredStyle: .actionSheet)
            sheet.addAction(UIAlertAction(title: isRu ? "Применить стиль" : "Apply Style", style: .default) { _ in
                AyuBankCardSettings.update {
                    $0.enabled = true
                    $0.selectedCustomStyleId = style.id
                }
                bump()
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Изменить цвет 1 (внутренний)" : "Pick Color 1 (Inner)", style: .default) { _ in
                pickColorForStyle(style.id, 0, style.innerColor)
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Изменить цвет 2 (внешний)" : "Pick Color 2 (Outer)", style: .default) { _ in
                pickColorForStyle(style.id, 1, style.outerColor)
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Изменить цвет узора" : "Pick Pattern Color", style: .default) { _ in
                pickColorForStyle(style.id, 2, style.patternColor)
            })
            sheet.addAction(UIAlertAction(title: style.light ? (isRu ? "Текст: тёмный → светлый" : "Text: Dark → Light") : (isRu ? "Текст: светлый → тёмный" : "Text: Light → Dark"), style: .default) { _ in
                AyuBankCardSettings.update {
                    if let idx = $0.customStyles.firstIndex(where: { $0.id == style.id }) {
                        $0.customStyles[idx].light.toggle()
                        $0.enabled = true
                        $0.selectedCustomStyleId = style.id
                    }
                }
                bump()
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Платёжная система (\(style.net))" : "Network (\(style.net))", style: .default) { _ in
                let nets = ["none", "mir", "visa", "visa_infinite", "mastercard", "mastercard_mono", "amex"]
                let curIdx = nets.firstIndex(of: style.net) ?? 0
                let nextNet = nets[(curIdx + 1) % nets.count]
                AyuBankCardSettings.update {
                    if let idx = $0.customStyles.firstIndex(where: { $0.id == style.id }) {
                        $0.customStyles[idx].net = nextNet
                        $0.enabled = true
                        $0.selectedCustomStyleId = style.id
                    }
                }
                bump()
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Выбрать фото-фон" : "Set Photo Background", style: .default) { _ in
                pickPhotoForStyle(style.id)
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Убрать фото-фон" : "Remove Photo Background", style: .default) { _ in
                AyuBankCardCatalogStore.shared.removeCustomBackground(for: style.id)
                AyuBankCardSettings.update {
                    if let idx = $0.customStyles.firstIndex(where: { $0.id == style.id }) {
                        $0.customStyles[idx].backgroundImageBase64 = nil
                    }
                }
                bump()
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Экспорт в буфер (JSON)" : "Copy Style JSON", style: .default) { _ in
                if let json = AyuBankCardCatalogStore.shared.exportCustomStyleJSON(style) {
                    UIPasteboard.general.string = json
                    presentToast(isRu ? "Стиль скопирован в буфер" : "Style copied to clipboard")
                }
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Удалить стиль" : "Delete Style", style: .destructive) { _ in
                AyuBankCardCatalogStore.shared.removeCustomBackground(for: style.id)
                AyuBankCardSettings.update {
                    $0.customStyles.removeAll { $0.id == style.id }
                    if $0.selectedCustomStyleId == style.id {
                        $0.selectedCustomStyleId = nil
                    }
                }
                bump()
            })
            sheet.addAction(UIAlertAction(title: isRu ? "Отмена" : "Cancel", style: .cancel))
            controllerRef?.view.window?.rootViewController?.present(sheet, animated: true)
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
                let isRu = isRussianUI()
                let text = ok
                    ? (isRu ? "Каталог обновлён, карта сохранена в боте" : "Catalog refreshed and card synced")
                    : (isRu ? "Каталог обновлён локально" : "Catalog refreshed locally")
                presentToast(text)
                bump()
            }
        },
        selectPreset: { card in
            AyuBankCardCatalogStore.shared.ensureTexture(for: card)
            AyuBankCardSettings.update {
                $0.selectedCustomStyleId = nil
                $0.bankId = card.id
                if card.id != "stock" {
                    $0.enabled = true
                }
            }
            AyuBankCardBotSync.publishDesign(context: context, settings: AyuBankCardSettings.current)
            bump()
        },
        resetAll: {
            let isRu = isRussianUI()
            let alert = UIAlertController(
                title: isRu ? "Удалить все стили?" : "Delete All Styles?",
                message: isRu ? "Сбросит все кастомные стили, фото-фоны, текстуры банков и кастомный баланс к стандартному виду Telegram." : "Deletes all custom styles, photo backgrounds, bank textures, and custom balance.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: isRu ? "Отмена" : "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: isRu ? "Удалить всё" : "Delete All", style: .destructive) { _ in
                AyuBankCardCatalogStore.shared.resetAll()
                bump()
                presentToast(isRu ? "Всё сброшено к стандарту" : "Reset to default")
            })
            controllerRef?.view.window?.rootViewController?.present(alert, animated: true)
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
        entries.append(.enabledToggle(1, isRu ? "Включить кастомный вид карты" : "Enable custom card style", settings.enabled))

        entries.append(.balanceHeader(10, isRu ? "КАСТОМНЫЙ БАЛАНС" : "CUSTOM BALANCE"))
        entries.append(.customBalanceToggle(11, isRu ? "Показывать свой баланс на карте" : "Override card balance", settings.customBalanceEnabled))
        let balanceStr = String(format: "%g GRAM", settings.customBalanceAmount)
        entries.append(.customBalanceValue(12, isRu ? "Сумма баланса" : "Balance amount", balanceStr))

        entries.append(.customHeader(20, isRu ? "КАСТОМНЫЕ СТИЛИ И ФОНЫ" : "CUSTOM STYLES & BACKGROUNDS"))
        entries.append(.createCustomStyle(21, isRu ? "Создать стиль (цвета / фото)" : "Create style (colors / photo)"))
        entries.append(.importCustomStyle(22, isRu ? "Импортировать стиль (.ayustyle)" : "Import style (.ayustyle)"))
        for (idx, style) in settings.customStyles.enumerated() {
            entries.append(.customStyleItem(30 + idx, style, settings.selectedCustomStyleId == style.id))
        }

        entries.append(.tgHeader(100, isRu ? "СТИЛИ ПОДАРКОВ TG (PEPE / REDO)" : "TG GIFT STYLES (PEPE / REDO)"))
        for (idx, preset) in AyuBankCardCatalogStore.tgGiftPresets.enumerated() {
            let isSelected = settings.selectedCustomStyleId == nil && settings.bankId == preset.id
            entries.append(.tgStyleItem(101 + idx, preset, isSelected, isRu))
        }

        entries.append(.effectsHeader(200, isRu ? "ЭФФЕКТЫ КАРТЫ" : "CARD EFFECTS"))
        entries.append(.paymentLogoToggle(201, isRu ? "Логотип платёжной системы" : "Payment system logo", settings.showPaymentLogo))
        entries.append(.sparklesToggle(202, isRu ? "Искры и блёстки на карте" : "Sparkles & glints", settings.showSparkles))
        entries.append(.sheenToggle(203, isRu ? "Металлические блики и фактура" : "Metallic sheen & finish", settings.showSheen))

        entries.append(.syncHeader(300, isRu ? "СИНХРОНИЗАЦИЯ ЧЕРЕЗ БОТА" : "BOT SYNC"))
        entries.append(.syncToggle(301, isRu ? "Сохранять карту в @exterawalletcardsbot" : "Sync via @exterawalletcardsbot", settings.syncEnabled))
        entries.append(.syncAction(302, isRu ? "Обновить каталог и синхронизировать" : "Refresh catalog & sync now"))
        let cachedPeers = AyuBankCardSyncCache.shared.cachedCount
        let syncDesc = isRu
            ? "Карт в каталоге: \(cards.count) • Кэш пользователей: \(cachedPeers)"
            : "Catalog cards: \(cards.count) • Cached peers: \(cachedPeers)"
        entries.append(.syncNote(303, syncDesc))

        let regionOrder: [(String, String)] = isRu
            ? [("stock", "СТАНДАРТНАЯ"), ("ru", "РОССИЯ"), ("ua", "УКРАИНА"), ("by", "БЕЛАРУСЬ"), ("lv", "ЛАТВИЯ"), ("global", "МИР")]
            : [("stock", "STOCK"), ("ru", "RUSSIA"), ("ua", "UKRAINE"), ("by", "BELARUS"), ("lv", "LATVIA"), ("global", "GLOBAL")]

        var nextId = 400
        for (regionKey, regionTitle) in regionOrder {
            let group = cards.filter { $0.region == regionKey }
            guard !group.isEmpty else { continue }
            entries.append(.regionHeader(nextId, regionTitle))
            nextId += 1
            for card in group {
                let isSelected = settings.selectedCustomStyleId == nil && settings.bankId == card.id
                entries.append(.bankItem(nextId, card, isSelected, isRu))
                nextId += 1
            }
        }

        entries.append(.dangerResetAll(9000, isRu ? "Удалить все стили и сбросить всё" : "Delete all styles & reset"))

        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text(isRu ? "Настройка 3D-карты" : "Card Customization"),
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
    controllerRef = controller
    return controller
}
