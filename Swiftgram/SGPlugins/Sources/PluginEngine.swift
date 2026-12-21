import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import UndoUI
import SGStrings
import SGPluginBridge
import CPluginPython

public struct AyuPluginRecord: Codable, Equatable {
    public var id: String
    public var fileName: String
    public var name: String
    public var author: String
    public var version: String
    public var descriptionText: String
    public var enabled: Bool
    public var incompatibleReason: String?
    public var lastError: String?
    public var warnings: [String]
    public var installedAt: TimeInterval

    public init(
        id: String,
        fileName: String,
        name: String,
        author: String,
        version: String,
        descriptionText: String,
        enabled: Bool,
        incompatibleReason: String? = nil,
        lastError: String? = nil,
        warnings: [String] = [],
        installedAt: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.id = id
        self.fileName = fileName
        self.name = name
        self.author = author
        self.version = version
        self.descriptionText = descriptionText
        self.enabled = enabled
        self.incompatibleReason = incompatibleReason
        self.lastError = lastError
        self.warnings = warnings
        self.installedAt = installedAt
    }
}

public struct AyuPluginSettingItemModel: Equatable {
    public var type: String
    public var key: String
    public var text: String
    public var subtext: String
    public var boolValue: Bool
    public var stringValue: String
    public var intValue: Int
    public var doubleValue: Double
    public var minValue: Double
    public var maxValue: Double
    public var stepValue: Double
    public var items: [String]
    public var accent: Bool
    public var red: Bool
    public var actionId: String
}

public struct AyuPluginLogEntry: Equatable, Codable {
    public var timestamp: Date
    public var level: String
    public var pluginId: String
    public var message: String
    public var repeatCount: Int = 1

    public var displayMessage: String {
        return self.repeatCount > 1 ? "\(self.message) (x\(self.repeatCount))" : self.message
    }
}

public final class SGPluginEngine: NSObject, AyuPluginHost, AyuPythonNativeDelegate {
    public static let shared = SGPluginEngine()
    public static let stateDidChangeNotification = Notification.Name("AyuPluginEngineStateDidChange")

    private static let safeModeDefaultsKey = "ayu_plugins_safe_mode_v1"

    private let stateLock = NSLock()
    private let pythonQueue = DispatchQueue(label: "io.ayugram.plugins.python", qos: .userInitiated)
    private let runtime = AyuPythonRuntime.shared()

    private weak var activeContext: AccountContext?
    private var records: [AyuPluginRecord] = []
    private var loadedIds: Set<String> = []
    private var cachedMenuItems: [AyuPluginMenuItem] = []
    private var activeChatPeerId: Int64 = 0
    private var settingsCache: [String: [String: Any]] = [:]
    private var cachedAccountJSON: String?
    private var cachedAccountJSONTimestamp: TimeInterval = 0
    private var logs: [AyuPluginLogEntry] = []
    private static let maxLogEntries = 3000
    private let logFileQueue = DispatchQueue(label: "io.ayugram.plugins.logfile", qos: .utility)
    private let settingsIOQueue = DispatchQueue(label: "io.ayugram.plugins.settingsio", qos: .utility)
    private var pendingLogFlushWorkItem: DispatchWorkItem?
    private var pendingStatePost = false
    private var started = false
    private var runtimeErrorText: String?
    private var safeModeCached: Bool = UserDefaults.standard.bool(forKey: SGPluginEngine.safeModeDefaultsKey)

    public static func registerWithBridge() {
        AyuPluginBridge.shared.registerHost(SGPluginEngine.shared)
    }

    private override init() {
        super.init()
        self.runtime.delegate = self
        self.ensureDirectories()
        self.loadManifest()
        self.loadPersistedLogs()
    }

    private var logFileURL: URL {
        return self.rootDirectory.appendingPathComponent("plugin-logs.jsonl")
    }

    private func loadPersistedLogs() {
        guard let data = try? Data(contentsOf: self.logFileURL), !data.isEmpty else {
            return
        }
        let decoder = JSONDecoder()
        var restored: [AyuPluginLogEntry] = []
        for line in data.split(separator: UInt8(ascii: "\n")) {
            if let entry = try? decoder.decode(AyuPluginLogEntry.self, from: Data(line)) {
                restored.append(entry)
            }
        }
        if restored.count > Self.maxLogEntries {
            restored.removeFirst(restored.count - Self.maxLogEntries)
        }
        self.logs = restored
    }

    private func persistLogEntry(_ entry: AyuPluginLogEntry, replacingLast: Bool, snapshot: [AyuPluginLogEntry]) {
        let url = self.logFileURL
        self.logFileQueue.async {
            let encoder = JSONEncoder()
            if replacingLast || !FileManager.default.fileExists(atPath: url.path) {
                let lines = snapshot.compactMap { try? encoder.encode($0) }
                var out = Data()
                for line in lines {
                    out.append(line)
                    out.append(0x0A)
                }
                try? out.write(to: url, options: .atomic)
                return
            }
            guard var line = try? encoder.encode(entry) else {
                return
            }
            line.append(0x0A)
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line)
                try? handle.close()
            }
        }
    }

    // MARK: - Paths & Manifest

    private var rootDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport.appendingPathComponent("AyuGramPlugins", isDirectory: true)
    }

    private var scriptsDirectory: URL {
        return self.rootDirectory.appendingPathComponent("scripts", isDirectory: true)
    }

    private var settingsDirectory: URL {
        return self.rootDirectory.appendingPathComponent("settings", isDirectory: true)
    }

    private var modulesDirectory: URL {
        return self.rootDirectory.appendingPathComponent("modules", isDirectory: true)
    }

    private var manifestURL: URL {
        return self.rootDirectory.appendingPathComponent("manifest.json")
    }

    private func ensureDirectories() {
        let fm = FileManager.default
        for url in [self.rootDirectory, self.scriptsDirectory, self.settingsDirectory, self.modulesDirectory] {
            if !fm.fileExists(atPath: url.path) {
                try? fm.createDirectory(at: url, withIntermediateDirectories: true)
            }
        }
    }

    private func loadManifest() {
        guard let data = try? Data(contentsOf: self.manifestURL),
              let decoded = try? JSONDecoder().decode([AyuPluginRecord].self, from: data) else {
            return
        }
        self.stateLock.lock()
        self.records = decoded
        self.stateLock.unlock()
    }

    private func saveManifestLocked() {
        guard let data = try? JSONEncoder().encode(self.records) else {
            return
        }
        try? data.write(to: self.manifestURL, options: .atomic)
    }

    private func postStateChanged() {
        self.stateLock.lock()
        if self.pendingStatePost {
            self.stateLock.unlock()
            return
        }
        self.pendingStatePost = true
        self.stateLock.unlock()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            self.pendingStatePost = false
            self.stateLock.unlock()
            NotificationCenter.default.post(name: SGPluginEngine.stateDidChangeNotification, object: self)
        }
    }

    // MARK: - AyuPluginHost

    public var hasActivePlugins: Bool {
        self.stateLock.lock()
        let active = !self.loadedIds.isEmpty
        self.stateLock.unlock()
        return active
    }

    public var activePluginCount: Int {
        self.stateLock.lock()
        let count = self.loadedIds.count
        self.stateLock.unlock()
        return count
    }

    public var isSafeModeEnabled: Bool {
        get {
            self.stateLock.lock()
            let val = self.safeModeCached
            self.stateLock.unlock()
            return val
        }
        set {
            self.stateLock.lock()
            self.safeModeCached = newValue
            self.stateLock.unlock()
            UserDefaults.standard.set(newValue, forKey: Self.safeModeDefaultsKey)
            if newValue {
                self.unloadAllActivePlugins()
            } else {
                self.loadEnabledPluginsAsync()
            }
            self.postStateChanged()
        }
    }

    public func allPlugins() -> [AyuPluginRecord] {
        self.stateLock.lock()
        let copy = self.records
        self.stateLock.unlock()
        return copy
    }

    public func plugin(id: String) -> AyuPluginRecord? {
        self.stateLock.lock()
        let match = self.records.first(where: { $0.id == id })
        self.stateLock.unlock()
        return match
    }

    public func recentLogs() -> [AyuPluginLogEntry] {
        self.stateLock.lock()
        let copy = self.logs
        self.stateLock.unlock()
        return copy
    }

    public func clearLogs() {
        self.stateLock.lock()
        self.logs.removeAll()
        self.stateLock.unlock()
        let url = self.logFileURL
        self.logFileQueue.async {
            try? FileManager.default.removeItem(at: url)
        }
        self.postStateChanged()
    }

    public func startIfNeeded() {
        self.stateLock.lock()
        if self.started {
            self.stateLock.unlock()
            return
        }
        self.started = true
        self.stateLock.unlock()

        if !self.isSafeModeEnabled {
            self.loadEnabledPluginsAsync()
        }
    }

    public func bindAccountContext(_ context: AnyObject) {
        if let accountContext = context as? AccountContext {
            let changed = self.activeContext?.account.peerId != accountContext.account.peerId
            self.activeContext = accountContext
            if changed {
                self.stateLock.lock()
                self.cachedAccountJSON = nil
                self.cachedAccountJSONTimestamp = 0
                self.stateLock.unlock()
            }
        }
        self.startIfNeeded()
    }

    public func setActiveChat(peerId: Int64?) {
        self.stateLock.lock()
        self.activeChatPeerId = peerId ?? 0
        self.stateLock.unlock()
    }

    public func menuItems(for menuType: String) -> [AyuPluginMenuItem] {
        let target = menuType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.stateLock.lock()
        let result = self.cachedMenuItems.filter { target.isEmpty || $0.menuType == target }
        self.stateLock.unlock()
        return result
    }

    public func triggerMenuItem(pluginId: String, itemId: String, context: AyuPluginMenuContext) {
        guard !self.isSafeModeEnabled, self.hasActivePlugins, self.runtime.isInitialized else {
            return
        }
        self.pythonQueue.async { [weak self] in
            guard let self else {
                return
            }
            var ctxPayload: [String: Any] = [
                "account": context.account,
                "peer_id": context.peerId,
                "message_id": context.messageId,
                "sender_id": context.senderId ?? 0,
                "text": context.text,
                "message": context.text,
                "out": context.isOutgoing,
                "date": context.date,
            ]
            if context.messageId != 0 {
                ctxPayload["id"] = context.messageId
            }
            let _ = self.dispatchPython(
                command: "trigger_menu_item",
                payload: [
                    "plugin_id": pluginId,
                    "item_id": itemId,
                    "context": ctxPayload,
                ]
            )
        }
    }

    private func refreshMenuItemsSync() {
        let response = self.dispatchPython(command: "list_menu_items", payload: [:])
        let rawItems = response["items"] as? [[String: Any]] ?? []
        let parsed: [AyuPluginMenuItem] = rawItems.compactMap { row in
            guard let pluginId = row["plugin_id"] as? String,
                  let itemId = row["item_id"] as? String,
                  let menuType = row["menu_type"] as? String,
                  let text = row["text"] as? String,
                  !text.isEmpty else {
                return nil
            }
            return AyuPluginMenuItem(
                pluginId: pluginId,
                itemId: itemId,
                menuType: menuType.lowercased(),
                text: text,
                subtext: row["subtext"] as? String ?? "",
                icon: row["icon"] as? String ?? ""
            )
        }
        self.stateLock.lock()
        self.cachedMenuItems = parsed
        self.stateLock.unlock()
    }

    private func ensureRuntimeInitializedLocked() -> Bool {
        if self.runtime.isInitialized {
            return true
        }
        let bundlePath = Bundle.main.bundlePath
        do {
            try self.runtime.initialize(withBundlePath: bundlePath, extraSearchPath: self.modulesDirectory.path)
            self.runtimeErrorText = nil
            return true
        } catch {
            let text = "Python runtime failed to start: " + error.localizedDescription
            self.runtimeErrorText = text
            self.appendLog(level: "error", pluginId: "runtime", message: text)
            return false
        }
    }

    private func markRuntimeFailureOnEnabledPlugins() {
        guard let text = self.runtimeErrorText else {
            return
        }
        self.stateLock.lock()
        for idx in self.records.indices where self.records[idx].enabled {
            self.records[idx].lastError = text
        }
        self.saveManifestLocked()
        self.stateLock.unlock()
        self.postStateChanged()
    }

    private func loadEnabledPluginsAsync() {
        self.pythonQueue.async { [weak self] in
            guard let self = self, !self.isSafeModeEnabled else {
                return
            }
            let enabledRecords = self.allPlugins().filter { $0.enabled }
            // Skip booting embedded CPython completely when no plugins are enabled.
            guard !enabledRecords.isEmpty else {
                return
            }
            guard self.ensureRuntimeInitializedLocked() else {
                self.markRuntimeFailureOnEnabledPlugins()
                return
            }
            for record in enabledRecords {
                let _ = self.loadSinglePluginSync(record: record)
            }
            self.postStateChanged()
        }
    }

    private func unloadAllActivePlugins() {
        self.pythonQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            self.stateLock.lock()
            let currentIds = Array(self.loadedIds)
            self.stateLock.unlock()
            for pid in currentIds {
                let _ = self.dispatchPython(command: "unload_plugin", payload: ["plugin_id": pid])
            }
            self.stateLock.lock()
            self.loadedIds.removeAll()
            self.cachedMenuItems.removeAll()
            self.stateLock.unlock()
            self.postStateChanged()
        }
    }

    private func loadSinglePluginSync(record: AyuPluginRecord) -> AyuPluginRecord {
        let scriptURL = self.scriptsDirectory.appendingPathComponent(record.fileName)
        let response = self.dispatchPython(
            command: "load_plugin",
            payload: [
                "plugin_id": record.id,
                "file_path": scriptURL.path,
            ]
        )

        var updated = record
        let ok = (response["ok"] as? Bool) ?? false
        let incompatible = (response["incompatible"] as? Bool) ?? false
        let errorText = response["error"] as? String ?? ""
        let warnings = response["warnings"] as? [String] ?? []

        if let meta = response["metadata"] as? [String: Any] {
            if let name = meta["name"] as? String, !name.isEmpty {
                updated.name = name
            }
            if let author = meta["author"] as? String, !author.isEmpty {
                updated.author = author
            }
            if let version = meta["version"] as? String, !version.isEmpty {
                updated.version = version
            }
            if let desc = meta["description"] as? String {
                updated.descriptionText = desc
            }
        }
        updated.warnings = warnings

        self.stateLock.lock()
        if ok {
            updated.incompatibleReason = nil
            updated.lastError = nil
            self.loadedIds.insert(updated.id)
        } else {
            self.loadedIds.remove(updated.id)
            if incompatible {
                updated.enabled = false
                updated.incompatibleReason = errorText
                updated.lastError = nil
            } else {
                updated.lastError = errorText
            }
        }
        if let idx = self.records.firstIndex(where: { $0.id == updated.id }) {
            self.records[idx] = updated
        } else {
            self.records.append(updated)
        }
        self.saveManifestLocked()
        self.stateLock.unlock()
        self.refreshMenuItemsSync()
        return updated
    }

    public func setPluginEnabled(_ pluginId: String, enabled: Bool, completion: ((AyuPluginRecord?) -> Void)? = nil) {
        self.pythonQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            self.stateLock.lock()
            guard let idx = self.records.firstIndex(where: { $0.id == pluginId }) else {
                self.stateLock.unlock()
                DispatchQueue.main.async { completion?(nil) }
                return
            }
            var record = self.records[idx]
            record.enabled = enabled
            if !enabled {
                record.lastError = nil
            }
            self.records[idx] = record
            self.saveManifestLocked()
            self.stateLock.unlock()

            if enabled && !self.isSafeModeEnabled {
                if self.ensureRuntimeInitializedLocked() {
                    record = self.loadSinglePluginSync(record: record)
                }
            } else {
                let _ = self.dispatchPython(command: "unload_plugin", payload: ["plugin_id": pluginId])
                self.stateLock.lock()
                self.loadedIds.remove(pluginId)
                self.stateLock.unlock()
                self.refreshMenuItemsSync()
            }

            self.postStateChanged()
            DispatchQueue.main.async {
                completion?(record)
            }
        }
    }

    public func reloadPlugin(_ pluginId: String, completion: ((AyuPluginRecord?) -> Void)? = nil) {
        self.setPluginEnabled(pluginId, enabled: true, completion: completion)
    }

    public func removePlugin(_ pluginId: String) {
        self.pythonQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            let _ = self.dispatchPython(command: "unload_plugin", payload: ["plugin_id": pluginId])
            self.stateLock.lock()
            let removed = self.records.first(where: { $0.id == pluginId })
            self.records.removeAll(where: { $0.id == pluginId })
            self.loadedIds.remove(pluginId)
            self.settingsCache.removeValue(forKey: pluginId)
            self.saveManifestLocked()
            self.stateLock.unlock()

            if let removed = removed {
                try? FileManager.default.removeItem(at: self.scriptsDirectory.appendingPathComponent(removed.fileName))
                try? FileManager.default.removeItem(at: self.scriptsDirectory.appendingPathComponent("ElyxPlugins/\(pluginId)"))
            }
            try? FileManager.default.removeItem(at: self.settingsURL(for: pluginId))
            self.refreshMenuItemsSync()
            self.postStateChanged()
        }
    }

    public func readPluginSource(_ pluginId: String) -> String {
        guard let record = self.plugin(id: pluginId) else {
            return ""
        }
        let url = self.scriptsDirectory.appendingPathComponent(record.fileName)
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        let unpackedMain = self.scriptsDirectory.appendingPathComponent("ElyxPlugins/\(pluginId)/src/main.py")
        if let mainText = try? String(contentsOf: unpackedMain, encoding: .utf8) {
            return mainText
        }
        return ""
    }

    public func fetchSettingsSchema(for pluginId: String, completion: @escaping ([AyuPluginSettingItemModel]) -> Void) {
        self.pythonQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            let isLoaded: Bool = {
                self.stateLock.lock()
                defer { self.stateLock.unlock() }
                return self.loadedIds.contains(pluginId)
            }()
            guard isLoaded else {
                DispatchQueue.main.async { completion([]) }
                return
            }
            let resp = self.dispatchPython(command: "export_settings_schema", payload: ["plugin_id": pluginId])
            let rawItems = resp["items"] as? [[String: Any]] ?? []
            let models = rawItems.map(Self.decodeSettingItem)
            DispatchQueue.main.async {
                completion(models)
            }
        }
    }

    public func updatePluginSetting(pluginId: String, key: String, value: Any) {
        self.pythonQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            let _ = self.dispatchPython(
                command: "apply_setting_change",
                payload: [
                    "plugin_id": pluginId,
                    "key": key,
                    "value": value,
                ]
            )
            self.postStateChanged()
        }
    }

    public func triggerSettingAction(pluginId: String, actionId: String) {
        self.pythonQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            let _ = self.dispatchPython(
                command: "trigger_setting_action",
                payload: [
                    "plugin_id": pluginId,
                    "action_id": actionId,
                ]
            )
            self.postStateChanged()
        }
    }

    private static func decodeSettingItem(_ raw: [String: Any]) -> AyuPluginSettingItemModel {
        let type = raw["type"] as? String ?? "text"
        let key = raw["key"] as? String ?? ""
        let text = raw["text"] as? String ?? ""
        let subtext = raw["subtext"] as? String ?? ""
        let rawValue = raw["value"] ?? raw["default"]
        let boolVal = (rawValue as? NSNumber)?.boolValue ?? false
        let strVal = rawValue as? String ?? (rawValue.map { "\($0)" } ?? "")
        let intVal = (rawValue as? NSNumber)?.intValue ?? 0
        let doubleVal = (rawValue as? NSNumber)?.doubleValue ?? 0.0
        return AyuPluginSettingItemModel(
            type: type,
            key: key,
            text: text,
            subtext: subtext,
            boolValue: boolVal,
            stringValue: strVal,
            intValue: intVal,
            doubleValue: doubleVal,
            minValue: (raw["min"] as? NSNumber)?.doubleValue ?? 0.0,
            maxValue: (raw["max"] as? NSNumber)?.doubleValue ?? 100.0,
            stepValue: (raw["step"] as? NSNumber)?.doubleValue ?? 1.0,
            items: raw["items"] as? [String] ?? [],
            accent: (raw["accent"] as? Bool) ?? false,
            red: (raw["red"] as? Bool) ?? false,
            actionId: raw["action_id"] as? String ?? ""
        )
    }

    // MARK: - Install Flow

    public func installPlugin(fromFileURL url: URL, presentationContext: AnyObject?) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        guard let sourceData = try? Data(contentsOf: url), !sourceData.isEmpty else {
            self.presentSimpleAlert(title: nil, text: "Failed to read plugin file.")
            return
        }
        let ext = url.pathExtension.lowercased()
        let isZip = sourceData.starts(with: [0x50, 0x4B, 0x03, 0x04])
        let suggestedName = url.deletingPathExtension().lastPathComponent
        if ext == "elyx" || isZip {
            self.installPluginArchive(archiveData: sourceData, suggestedFileStem: suggestedName, presentationContext: presentationContext)
            return
        }
        guard let sourceText = String(data: sourceData, encoding: .utf8) else {
            self.presentSimpleAlert(title: nil, text: "Failed to read plugin file.")
            return
        }
        self.installPlugin(sourceText: sourceText, suggestedFileStem: suggestedName, presentationContext: presentationContext)
    }

    public func installPlugin(fromHTTPSURL url: URL, presentationContext: AnyObject?) {
        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            guard let self = self else {
                return
            }
            guard error == nil, let data = data, !data.isEmpty else {
                let message = error?.localizedDescription ?? "Download returned empty response"
                self.presentSimpleAlert(title: nil, text: message)
                return
            }
            let ext = url.pathExtension.lowercased()
            let isZip = data.starts(with: [0x50, 0x4B, 0x03, 0x04])
            let stem = url.deletingPathExtension().lastPathComponent
            let cleanStem = stem.isEmpty ? "plugin" : stem
            if ext == "elyx" || isZip {
                DispatchQueue.main.async {
                    self.installPluginArchive(archiveData: data, suggestedFileStem: cleanStem, presentationContext: presentationContext)
                }
                return
            }
            guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
                self.presentSimpleAlert(title: nil, text: "Download returned invalid text")
                return
            }
            DispatchQueue.main.async {
                self.installPlugin(sourceText: text, suggestedFileStem: cleanStem, presentationContext: presentationContext)
            }
        }.resume()
    }

    public func installPluginArchive(archiveData: Data, suggestedFileStem: String, presentationContext: AnyObject?) {
        self.ensureDirectories()
        let pid = self.sanitizedPluginId(from: suggestedFileStem)
        let fileName = "\(pid).elyx"
        let destURL = self.scriptsDirectory.appendingPathComponent(fileName)
        let context = (presentationContext as? AccountContext) ?? self.activeContext

        let commitInstall: () -> Void = { [weak self] in
            guard let self else {
                return
            }
            do {
                try archiveData.write(to: destURL, options: .atomic)
            } catch {
                self.presentSimpleAlert(title: nil, text: error.localizedDescription)
                return
            }
            let record = AyuPluginRecord(
                id: pid,
                fileName: fileName,
                name: suggestedFileStem,
                author: "Unknown",
                version: "1.0",
                descriptionText: ".elyx plugin package",
                enabled: !self.isSafeModeEnabled
            )
            self.pythonQueue.async {
                if !self.isSafeModeEnabled && self.ensureRuntimeInitializedLocked() {
                    let updated = self.loadSinglePluginSync(record: record)
                    self.postStateChanged()
                    DispatchQueue.main.async {
                        if let incompatible = updated.incompatibleReason {
                            self.presentSimpleAlert(title: updated.name, text: incompatible)
                        } else if let err = updated.lastError {
                            self.presentSimpleAlert(title: updated.name, text: err)
                        } else {
                            let lang = context?.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode ?? "en"
                            self.showBulletin(title: "", subtitle: "Ayu.Plugins.Installed".i18n(lang, args: updated.name), icon: "success")
                        }
                    }
                } else {
                    var failedRecord = record
                    if !self.isSafeModeEnabled, let runtimeError = self.runtimeErrorText {
                        failedRecord.lastError = runtimeError
                        DispatchQueue.main.async {
                            self.presentSimpleAlert(title: record.name, text: runtimeError)
                        }
                    }
                    self.stateLock.lock()
                    if let idx = self.records.firstIndex(where: { $0.id == record.id }) {
                        self.records[idx] = failedRecord
                    } else {
                        self.records.append(failedRecord)
                    }
                    self.saveManifestLocked()
                    self.stateLock.unlock()
                    self.postStateChanged()
                }
            }
        }

        guard let context else {
            commitInstall()
            return
        }
        DispatchQueue.main.async {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let lang = presentationData.strings.baseLanguageCode
            let title = "Ayu.Plugins.InstallConfirmTitle".i18n(lang)
            let body = "\(suggestedFileStem) (.elyx)\n\n" + "Ayu.Plugins.InstallConfirmText".i18n(lang)
            let alert = textAlertController(
                context: context,
                title: title,
                text: body,
                actions: [
                    TextAlertAction(type: .genericAction, title: "Ayu.Plugins.InstallAction".i18n(lang), action: {
                        commitInstall()
                    }),
                    TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_Cancel, action: {}),
                ]
            )
            context.sharedContext.mainWindow?.present(alert, on: .root)
        }
    }

    private func sanitizedPluginId(from stem: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let cleaned = stem.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let collapsed = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "_-"))
        return collapsed.isEmpty ? "plugin_\(Int(Date().timeIntervalSince1970))" : collapsed
    }

    public func installPlugin(sourceText: String, suggestedFileStem: String, presentationContext: AnyObject?) {
        self.ensureDirectories()
        let pid = self.sanitizedPluginId(from: suggestedFileStem)
        let fileName = "\(pid).plugin"
        let destURL = self.scriptsDirectory.appendingPathComponent(fileName)

        let context = (presentationContext as? AccountContext) ?? self.activeContext
        let previewMeta = Self.parseTopLevelMetadata(from: sourceText, fallbackId: pid)

        let commitInstall: () -> Void = { [weak self] in
            guard let self = self else {
                return
            }
            do {
                try sourceText.write(to: destURL, atomically: true, encoding: .utf8)
            } catch {
                self.presentSimpleAlert(title: nil, text: error.localizedDescription)
                return
            }

            let record = AyuPluginRecord(
                id: pid,
                fileName: fileName,
                name: previewMeta.name,
                author: previewMeta.author,
                version: previewMeta.version,
                descriptionText: previewMeta.description,
                enabled: !self.isSafeModeEnabled
            )

            self.pythonQueue.async {
                if !self.isSafeModeEnabled && self.ensureRuntimeInitializedLocked() {
                    let updated = self.loadSinglePluginSync(record: record)
                    self.postStateChanged()
                    DispatchQueue.main.async {
                        if let incompatible = updated.incompatibleReason {
                            self.presentSimpleAlert(title: updated.name, text: incompatible)
                        } else if let err = updated.lastError {
                            self.presentSimpleAlert(title: updated.name, text: err)
                        } else {
                            let lang = context?.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode ?? "en"
                            self.showBulletin(title: "", subtitle: "Ayu.Plugins.Installed".i18n(lang, args: updated.name), icon: "success")
                        }
                    }
                } else {
                    var failedRecord = record
                    if !self.isSafeModeEnabled, let runtimeError = self.runtimeErrorText {
                        failedRecord.lastError = runtimeError
                        DispatchQueue.main.async {
                            self.presentSimpleAlert(title: record.name, text: runtimeError)
                        }
                    }
                    self.stateLock.lock()
                    if let idx = self.records.firstIndex(where: { $0.id == record.id }) {
                        self.records[idx] = failedRecord
                    } else {
                        self.records.append(failedRecord)
                    }
                    self.saveManifestLocked()
                    self.stateLock.unlock()
                    self.postStateChanged()
                }
            }
        }

        guard let context = context else {
            commitInstall()
            return
        }

        DispatchQueue.main.async {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let lang = presentationData.strings.baseLanguageCode
            let title = "Ayu.Plugins.InstallConfirmTitle".i18n(lang)
            let body = "\(previewMeta.name) v\(previewMeta.version)\n\(previewMeta.author)\n\n" + "Ayu.Plugins.InstallConfirmText".i18n(lang)
            let alert = textAlertController(
                context: context,
                title: title,
                text: body,
                actions: [
                    TextAlertAction(type: .genericAction, title: "Ayu.Plugins.InstallAction".i18n(lang), action: {
                        commitInstall()
                    }),
                    TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_Cancel, action: {}),
                ]
            )
            context.sharedContext.mainWindow?.present(alert, on: .root)
        }
    }

    private static func parseTopLevelMetadata(from source: String, fallbackId: String) -> (name: String, author: String, version: String, description: String) {
        func extractVar(_ varName: String) -> String? {
            let pattern = "(?m)^\\s*\(NSRegularExpression.escapedPattern(for: varName))\\s*=\\s*[\"']([^\"'\\n]+)[\"']"
            guard let regex = try? NSRegularExpression(pattern: pattern) else {
                return nil
            }
            let range = NSRange(source.startIndex..., in: source)
            guard let match = regex.firstMatch(in: source, range: range),
                  match.numberOfRanges > 1,
                  let capture = Range(match.range(at: 1), in: source) else {
                return nil
            }
            return String(source[capture]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (
            name: extractVar("__name__") ?? fallbackId,
            author: extractVar("__author__") ?? "Unknown",
            version: extractVar("__version__") ?? "1.0",
            description: extractVar("__description__") ?? ""
        )
    }

    // MARK: - Message & Update Hooks

    public func processOutgoingMessage(_ params: AyuSendHookParams) -> AyuSendHookOutcome {
        guard !self.isSafeModeEnabled, self.hasActivePlugins, self.runtime.isInitialized else {
            return .passThrough
        }

        let entitiesPayload: [[String: Any]] = params.entities.map { entity in
            var dict: [String: Any] = [
                "type": entity.type,
                "offset": entity.offset,
                "length": entity.length,
            ]
            if let url = entity.url {
                dict["url"] = url
            }
            if let lang = entity.language {
                dict["language"] = lang
            }
            return dict
        }

        var rawParams: [String: Any] = [
            "peer": params.peerId,
            "peer_id": params.peerId,
            "message": params.message,
            "silent": params.silent,
            "no_webpage": params.noWebpage,
            "entities": entitiesPayload,
        ]
        if let reply = params.replyToMsgId {
            rawParams["replyToMsg"] = reply
            rawParams["reply_to_msg_id"] = reply
        }

        var outcome: AyuSendHookOutcome = .passThrough
        let semaphore = DispatchSemaphore(value: 0)

        self.pythonQueue.async { [weak self] in
            defer { semaphore.signal() }
            guard let self = self else {
                return
            }
            let result = self.dispatchPython(
                command: "dispatch_send_message_hook",
                payload: [
                    "account": params.account,
                    "params": rawParams,
                ]
            )
            let action = (result["action"] as? String ?? "default").lowercased()
            if action == "cancel" {
                outcome = .cancel
                return
            }
            if action == "modify", let outParams = result["params"] as? [String: Any] {
                var modified = params
                modified.message = outParams["message"] as? String ?? params.message
                modified.silent = (outParams["silent"] as? NSNumber)?.boolValue ?? params.silent
                modified.noWebpage = (outParams["no_webpage"] as? NSNumber)?.boolValue ?? params.noWebpage
                if let replyOut = (outParams["reply_to_msg_id"] as? NSNumber)?.int32Value ?? (outParams["replyToMsg"] as? NSNumber)?.int32Value {
                    modified.replyToMsgId = replyOut
                }
                if let rawOutEntities = outParams["entities"] as? [[String: Any]] {
                    modified.entities = rawOutEntities.compactMap { entry in
                        guard let type = entry["type"] as? String else { return nil }
                        let offset = (entry["offset"] as? NSNumber)?.intValue ?? 0
                        let length = (entry["length"] as? NSNumber)?.intValue ?? 0
                        return AyuPluginEntity(
                            type: type,
                            offset: offset,
                            length: length,
                            url: entry["url"] as? String,
                            language: entry["language"] as? String
                        )
                    }
                }
                outcome = .modify(modified)
            }
        }

        let waitResult = semaphore.wait(timeout: .now() + .seconds(3))
        if waitResult == .timedOut {
            self.appendLog(level: "warn", pluginId: "runtime", message: "Outgoing message hook timed out (>3s); passing message unmodified.")
            return .passThrough
        }
        return outcome
    }

    public func dispatchIncomingMessages(_ events: [AyuIncomingMessageEvent]) {
        guard !events.isEmpty, !self.isSafeModeEnabled, self.hasActivePlugins, self.runtime.isInitialized else {
            return
        }
        self.pythonQueue.async { [weak self] in
            guard let self = self else {
                return
            }
            let batchPayload: [[String: Any]] = events.map { event in
                return [
                    "update_name": "receive_message",
                    "account": event.account,
                    "update": [
                        "peer_id": event.peerId,
                        "message_id": event.messageId,
                        "sender_id": event.senderId ?? 0,
                        "text": event.text,
                        "message": event.text,
                        "out": event.isOutgoing,
                        "date": event.date,
                    ],
                ]
            }
            let _ = self.dispatchPython(command: "dispatch_update_hooks_batch", payload: ["events": batchPayload])
        }
    }

    public func makePluginsController(context: AnyObject) -> AnyObject? {
        guard let accountContext = context as? AccountContext else {
            return nil
        }
        self.bindAccountContext(accountContext)
        return ayuPluginsController(context: accountContext)
    }

    // MARK: - Python Dispatch Helper

    private func dispatchPython(command: String, payload: [String: Any]) -> [String: Any] {
        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload, options: []),
              let payloadString = String(data: data, encoding: .utf8) else {
            return ["ok": false, "error": "Failed to encode payload JSON"]
        }
        let responseString = self.runtime.dispatchCommand(command, payloadJSON: payloadString)
        guard let respData = responseString.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: respData) as? [String: Any] else {
            return ["ok": false, "error": "Invalid JSON returned by Python runtime"]
        }
        return parsed
    }

    private func settingsURL(for pluginId: String) -> URL {
        return self.settingsDirectory.appendingPathComponent("\(pluginId).json")
    }

    private func appendLog(level: String, pluginId: String, message: String) {
        self.stateLock.lock()
        var replacingLast = false
        let persisted: AyuPluginLogEntry
        if var last = self.logs.last, last.level == level, last.pluginId == pluginId, last.message == message {
            last.repeatCount += 1
            last.timestamp = Date()
            self.logs[self.logs.count - 1] = last
            persisted = last
            replacingLast = true
        } else {
            persisted = AyuPluginLogEntry(timestamp: Date(), level: level, pluginId: pluginId, message: message)
            self.logs.append(persisted)
            if self.logs.count > Self.maxLogEntries {
                self.logs.removeFirst(self.logs.count - Self.maxLogEntries)
                replacingLast = true
            }
        }
        let snapshot = replacingLast ? self.logs : []
        self.stateLock.unlock()
        // Rewriting the whole file for every duplicate would be wasteful; throttle repeat rewrites.
        if replacingLast, persisted.repeatCount > 1, persisted.repeatCount & (persisted.repeatCount - 1) != 0 {
            return
        }
        self.persistLogEntry(persisted, replacingLast: replacingLast, snapshot: snapshot)
    }

    private func showBulletin(title: String, subtitle: String, icon: String) {
        guard let context = self.activeContext else {
            return
        }
        DispatchQueue.main.async {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let combinedText = title.isEmpty ? subtitle : "\(title)\n\(subtitle)"
            let content: UndoOverlayContent
            switch icon.lowercased() {
            case "success":
                content = .succeed(text: combinedText, timeout: 2.5, customUndoText: nil)
            case "error":
                content = .banned(text: combinedText)
            default:
                content = .info(title: title.isEmpty ? nil : title, text: subtitle, timeout: 2.5, customUndoText: nil)
            }
            let controller = UndoOverlayController(
                presentationData: presentationData,
                content: content,
                elevatedLayout: false,
                action: { _ in return true }
            )
            context.sharedContext.mainWindow?.present(controller, on: .root)
        }
    }

    private func presentSimpleAlert(title: String?, text: String) {
        guard let context = self.activeContext else {
            return
        }
        DispatchQueue.main.async {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let alert = textAlertController(
                context: context,
                title: title,
                text: text,
                actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]
            )
            context.sharedContext.mainWindow?.present(alert, on: .root)
        }
    }

    // MARK: - AyuPythonNativeDelegate

    public func pythonLog(withLevel level: String, pluginId: String, message: String) {
        self.appendLog(level: level, pluginId: pluginId, message: message)
        self.postStateChanged()
    }

    public func pythonGetSetting(forPlugin pluginId: String, key: String, defaultJSON: String) -> String {
        self.stateLock.lock()
        var dict = self.settingsCache[pluginId]
        self.stateLock.unlock()

        if dict == nil {
            let url = self.settingsURL(for: pluginId)
            let loaded = (try? Data(contentsOf: url)).flatMap {
                try? JSONSerialization.jsonObject(with: $0) as? [String: Any]
            } ?? [:]
            self.stateLock.lock()
            if let existing = self.settingsCache[pluginId] {
                dict = existing
            } else {
                self.settingsCache[pluginId] = loaded
                dict = loaded
            }
            self.stateLock.unlock()
        }
        guard let value = dict?[key] else {
            return defaultJSON
        }
        guard let encoded = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]),
              let result = String(data: encoded, encoding: .utf8) else {
            return defaultJSON
        }
        return result
    }

    public func pythonSetSetting(forPlugin pluginId: String, key: String, valueJSON: String) {
        self.ensureDirectories()
        let url = self.settingsURL(for: pluginId)
        guard let valData = valueJSON.data(using: .utf8),
              let decoded = try? JSONSerialization.jsonObject(with: valData, options: [.fragmentsAllowed]) else {
            return
        }
        self.stateLock.lock()
        var dict = self.settingsCache[pluginId] ?? {
            if let existing = try? Data(contentsOf: url),
               let parsed = try? JSONSerialization.jsonObject(with: existing) as? [String: Any] {
                return parsed
            }
            return [:]
        }()
        dict[key] = decoded
        self.settingsCache[pluginId] = dict
        let snapshot = dict
        self.stateLock.unlock()

        self.settingsIOQueue.async {
            if JSONSerialization.isValidJSONObject(snapshot),
               let data = try? JSONSerialization.data(withJSONObject: snapshot, options: []) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    public func pythonShowBulletin(withTitle title: String, subtitle: String, icon: String) {
        self.showBulletin(title: title, subtitle: subtitle, icon: icon)
    }

    public func pythonShowAlert(withTitle title: String, message: String, buttonsJSON: String) {
        guard let context = self.activeContext else {
            return
        }
        let buttonsData = buttonsJSON.data(using: .utf8) ?? Data()
        let rawButtons = (try? JSONSerialization.jsonObject(with: buttonsData)) as? [[String: Any]] ?? []
        DispatchQueue.main.async {
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            var actions: [TextAlertAction] = rawButtons.map { btn in
                let btnTitle = btn["text"] as? String ?? presentationData.strings.Common_OK
                let style = btn["style"] as? String ?? "default"
                let callbackId = btn["id"] as? String ?? ""
                return TextAlertAction(type: style == "default" ? .defaultAction : .genericAction, title: btnTitle, action: { [weak self] in
                    guard let self = self, !callbackId.isEmpty else {
                        return
                    }
                    self.pythonQueue.async {
                        let _ = self.dispatchPython(command: "trigger_alert_callback", payload: ["callback_id": callbackId])
                    }
                })
            }
            if actions.isEmpty {
                actions = [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]
            }
            let controller = textAlertController(
                context: context,
                title: title.isEmpty ? nil : title,
                text: message,
                actions: actions
            )
            context.sharedContext.mainWindow?.present(controller, on: .root)
        }
    }

    public func pythonSendMessage(withParamsJSON paramsJSON: String) -> String {
        return self.pythonExecuteRequest(withMethod: "messages.sendMessage", paramsJSON: paramsJSON)
    }

    public func pythonExecuteRequest(withMethod method: String, paramsJSON: String) -> String {
        if method.hasPrefix("__ayu_native.") {
            return self.handleInternalNativeMethod(method, paramsJSON: paramsJSON)
        }
        guard let account = self.activeContext?.account else {
            return "{\"ok\":false,\"error\":\"No active Telegram account\"}"
        }
        var responseJSON = "{\"ok\":false,\"error\":\"Request timed out\"}"
        let semaphore = DispatchSemaphore(value: 0)
        let disposable = ayuPluginExecuteRequest(account: account, method: method, paramsJSON: paramsJSON).start(next: { value in
            responseJSON = value
            semaphore.signal()
        })
        let _ = semaphore.wait(timeout: .now() + .seconds(8))
        disposable.dispose()
        return responseJSON
    }

    private func handleInternalNativeMethod(_ method: String, paramsJSON: String) -> String {
        let paramsData = paramsJSON.data(using: .utf8) ?? Data()
        let params = (try? JSONSerialization.jsonObject(with: paramsData)) as? [String: Any] ?? [:]

        func encode(_ obj: [String: Any]) -> String {
            guard JSONSerialization.isValidJSONObject(obj),
                  let data = try? JSONSerialization.data(withJSONObject: obj, options: []),
                  let str = String(data: data, encoding: .utf8) else {
                return "{\"ok\":false}"
            }
            return str
        }

        switch method {
        case "__ayu_native.copy_to_clipboard":
            let text = params["text"] as? String ?? ""
            DispatchQueue.main.async {
                UIPasteboard.general.string = text
            }
            return encode(["ok": true])

        case "__ayu_native.open_url":
            let raw = params["url"] as? String ?? ""
            guard let url = URL(string: raw) else {
                return encode(["ok": false, "error": "Invalid URL"])
            }
            DispatchQueue.main.async {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
            return encode(["ok": true])

        case "__ayu_native.get_active_chat":
            self.stateLock.lock()
            let peerId = self.activeChatPeerId
            self.stateLock.unlock()
            let accountId = self.activeContext?.account.peerId.toInt64() ?? 0
            return encode([
                "ok": true,
                "result": [
                    "peer_id": peerId,
                    "account": accountId,
                ],
            ])

        case "__ayu_native.get_plugin_data_dir":
            self.ensureDirectories()
            let dataDir = self.rootDirectory.appendingPathComponent("data", isDirectory: true)
            if !FileManager.default.fileExists(atPath: dataDir.path) {
                try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
            }
            return encode([
                "ok": true,
                "result": ["path": dataDir.path],
            ])

        default:
            return encode(["ok": false, "error": "Unknown native bridge method"])
        }
    }

    public func pythonGetCurrentAccountJSON() -> String {
        let now = Date().timeIntervalSince1970
        self.stateLock.lock()
        if let cached = self.cachedAccountJSON, now - self.cachedAccountJSONTimestamp < 30.0 {
            self.stateLock.unlock()
            return cached
        }
        self.stateLock.unlock()

        guard let account = self.activeContext?.account else {
            return "{}"
        }
        var resultJSON = "{}"
        let semaphore = DispatchSemaphore(value: 0)
        let disposable = ayuPluginCurrentUserJSON(account: account).start(next: { value in
            resultJSON = value
            semaphore.signal()
        })
        let _ = semaphore.wait(timeout: .now() + .seconds(2))
        disposable.dispose()
        if resultJSON != "{}" {
            self.stateLock.lock()
            self.cachedAccountJSON = resultJSON
            self.cachedAccountJSONTimestamp = now
            self.stateLock.unlock()
        }
        return resultJSON
    }
}
