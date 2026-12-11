import Foundation
import Combine
import Darwin
import ScreenSaver

/// Everything the native shell needs to know about Johnny, persisted in the
/// screen-saver defaults domain. The web engine itself keeps its own state in
/// `webStorage`, which mirrors the browser's localStorage.
final class JohnnyPrefs: ObservableObject {

    static let moduleName = "com.isp33dy.JohnnyCastaway"

    static let holidays: [(id: String, title: String)] = [
        ("calendar", "Kalender (automatisch)"),
        ("none", "Keine"),
        ("st-patricks-day", "St. Patrick's Day"),
        ("halloween", "Halloween"),
        ("christmas", "Weihnachten"),
        ("new-year", "Neujahr"),
    ]

    static let timeModes: [(id: String, title: String)] = [
        ("original", "Original-Reihenfolge"),
        ("local", "Lokale Uhrzeit"),
    ]

    private let defaults: UserDefaults

    @Published var crt: Bool
    @Published var clouds: Bool
    @Published var waves: Bool
    @Published var sound: Bool
    @Published var timeMode: String
    @Published var holiday: String
    @Published var clock: Bool
    @Published var ambient: Bool
    @Published var vignette: Bool
    @Published var storyAuto: Bool
    @Published var storyDay: Int

    init() {
        let store = ScreenSaverDefaults(forModuleWithName: Self.moduleName) ?? .standard
        defaults = store
        store.register(defaults: [
            "opt.crt": false,
            "opt.clouds": true,
            "opt.waves": true,
            "opt.sound": true,
            "opt.time": "local",
            "opt.holiday": "calendar",
            "opt.clock": true,
            "opt.ambient": true,
            "opt.vignette": true,
            "opt.storyAuto": true,
            "opt.storyDay": 1,
        ])
        crt = store.bool(forKey: "opt.crt")
        clouds = store.bool(forKey: "opt.clouds")
        waves = store.bool(forKey: "opt.waves")
        sound = store.bool(forKey: "opt.sound")
        timeMode = store.string(forKey: "opt.time") ?? "original"
        holiday = store.string(forKey: "opt.holiday") ?? "calendar"
        clock = store.bool(forKey: "opt.clock")
        ambient = store.bool(forKey: "opt.ambient")
        vignette = store.bool(forKey: "opt.vignette")
        storyAuto = store.bool(forKey: "opt.storyAuto")
        storyDay = store.integer(forKey: "opt.storyDay")
        readHostOptions()
        applySharedSettings()
    }

    func save() {
        defaults.set(crt, forKey: "opt.crt")
        defaults.set(clouds, forKey: "opt.clouds")
        defaults.set(waves, forKey: "opt.waves")
        defaults.set(sound, forKey: "opt.sound")
        defaults.set(timeMode, forKey: "opt.time")
        defaults.set(holiday, forKey: "opt.holiday")
        defaults.set(clock, forKey: "opt.clock")
        defaults.set(ambient, forKey: "opt.ambient")
        defaults.set(vignette, forKey: "opt.vignette")
        defaults.set(storyAuto, forKey: "opt.storyAuto")
        defaults.set(storyDay, forKey: "opt.storyDay")
        defaults.synchronize()
        persistHostOptions()
        persistSharedSettings()
    }

    func reload() {
        crt = defaults.bool(forKey: "opt.crt")
        clouds = defaults.bool(forKey: "opt.clouds")
        waves = defaults.bool(forKey: "opt.waves")
        sound = defaults.bool(forKey: "opt.sound")
        timeMode = defaults.string(forKey: "opt.time") ?? "original"
        holiday = defaults.string(forKey: "opt.holiday") ?? "calendar"
        clock = defaults.bool(forKey: "opt.clock")
        ambient = defaults.bool(forKey: "opt.ambient")
        vignette = defaults.bool(forKey: "opt.vignette")
        storyAuto = defaults.bool(forKey: "opt.storyAuto")
        storyDay = defaults.integer(forKey: "opt.storyDay")
        readHostOptions()
        applySharedSettings()
    }

    func restoreDefaults() {
        crt = false
        clouds = true
        waves = true
        sound = true
        timeMode = "original"
        holiday = "calendar"
        clock = true
        ambient = true
        vignette = true
        storyAuto = true
        storyDay = 1
    }

    // MARK: - Shared options (the settings helper app cannot write into the
    // sandboxed screen-saver container, but the saver can read the real
    // Application Support folder).

    private static var realHome: String {
        if let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir {
            return String(cString: directory)
        }
        return NSHomeDirectory()
    }

    static var sharedSettingsURL: URL {
        URL(fileURLWithPath: realHome)
            .appendingPathComponent("Library/Application Support/JohnnyCastaway/settings.json")
    }

    private func applySharedSettings() {
        guard let data = try? Data(contentsOf: Self.sharedSettingsURL),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }
        NSLog("JohnnyCastaway: shared settings loaded")
        if let value = object["crt"] as? Bool { crt = value }
        if let value = object["clouds"] as? Bool { clouds = value }
        if let value = object["waves"] as? Bool { waves = value }
        if let value = object["sound"] as? Bool { sound = value }
        if let value = object["clock"] as? Bool { clock = value }
        if let value = object["ambient"] as? Bool { ambient = value }
        if let value = object["vignette"] as? Bool { vignette = value }
        if let value = object["storyAuto"] as? Bool { storyAuto = value }
        if let value = object["storyDay"] as? Int { storyDay = max(1, min(11, value)) }
        if let value = object["timeMode"] as? String, JohnnyPrefs.timeModes.contains(where: { $0.id == value }) { timeMode = value }
        if let value = object["holiday"] as? String, JohnnyPrefs.holidays.contains(where: { $0.id == value }) { holiday = value }
    }

    // The legacy saver reads its ScreenSaverDefaults from its sandbox
    // container. A helper app outside that container cannot use
    // ScreenSaverDefaults, so it writes the container's plist directly.
    private static var hostPlistURLs: [URL] {
        let folder = URL(fileURLWithPath: realHome)
            .appendingPathComponent("Library/Containers/com.apple.ScreenSaver.Engine.legacyScreenSaver/Data/Library/Preferences/ByHost")
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.filter {
            $0.lastPathComponent.hasPrefix("com.isp33dy.JohnnyCastaway.") && $0.lastPathComponent.hasSuffix(".plist")
        }
    }

    private func readHostOptions() {
        for url in Self.hostPlistURLs {
            guard let data = try? Data(contentsOf: url),
                  let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
            else { continue }
            readHostDict(dict)
        }
    }

    private func readHostDict(_ dict: [String: Any]) {
        if let value = dict["opt.crt"] { crt = Self.boolValue(value) }
        if let value = dict["opt.clouds"] { clouds = Self.boolValue(value) }
        if let value = dict["opt.waves"] { waves = Self.boolValue(value) }
        if let value = dict["opt.sound"] { sound = Self.boolValue(value) }
        if let value = dict["opt.clock"] { clock = Self.boolValue(value) }
        if let value = dict["opt.ambient"] { ambient = Self.boolValue(value) }
        if let value = dict["opt.vignette"] { vignette = Self.boolValue(value) }
        if let value = dict["opt.storyAuto"] { storyAuto = Self.boolValue(value) }
        if let value = dict["opt.storyDay"] as? Int { storyDay = max(1, min(11, value)) }
        if let value = dict["opt.time"] as? String, JohnnyPrefs.timeModes.contains(where: { $0.id == value }) { timeMode = value }
        if let value = dict["opt.holiday"] as? String, JohnnyPrefs.holidays.contains(where: { $0.id == value }) { holiday = value }
    }

    private func persistHostOptions() {
        for url in Self.hostPlistURLs {
            var dict = (try? Data(contentsOf: url)).flatMap {
                try? PropertyListSerialization.propertyList(from: $0, options: [], format: nil) as? [String: Any]
            } ?? [:]
            dict["opt.crt"] = crt ? 1 : 0
            dict["opt.clouds"] = clouds ? 1 : 0
            dict["opt.waves"] = waves ? 1 : 0
            dict["opt.sound"] = sound ? 1 : 0
            dict["opt.clock"] = clock ? 1 : 0
            dict["opt.ambient"] = ambient ? 1 : 0
            dict["opt.vignette"] = vignette ? 1 : 0
            dict["opt.storyAuto"] = storyAuto ? 1 : 0
            dict["opt.storyDay"] = storyDay
            dict["opt.time"] = timeMode
            dict["opt.holiday"] = holiday
            guard let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0) else { continue }
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func boolValue(_ value: Any) -> Bool {
        if let number = value as? NSNumber { return number.boolValue }
        if let string = value as? String { return string == "1" || string.lowercased() == "true" }
        return false
    }

    private func persistSharedSettings() {
        let payload: [String: Any] = [
            "crt": crt, "clouds": clouds, "waves": waves, "sound": sound,
            "clock": clock, "ambient": ambient, "vignette": vignette,
            "timeMode": timeMode, "holiday": holiday,
            "storyAuto": storyAuto, "storyDay": storyDay,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) else { return }
        let url = Self.sharedSettingsURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    var currentStoryDay: Int {
        Int(webStorage()["jc-story-day"] ?? "1") ?? 1
    }

    func resetStory() {
        var storage = webStorage()
        storage.removeValue(forKey: "jc-story-day")
        storage.removeValue(forKey: "jc-story-target")
        storage.removeValue(forKey: "jc-story-date")
        writeStorage(storage)
        storyAuto = true
        storyDay = 1
        save()
    }

    // MARK: - Web storage bridge

    private func webStorage() -> [String: String] {
        (defaults.dictionary(forKey: "webStorage") as? [String: String]) ?? [:]
    }

    private func writeStorage(_ storage: [String: String]) {
        defaults.set(storage, forKey: "webStorage")
        defaults.synchronize()
    }

    /// Called from the WKScriptMessageHandler for every localStorage write.
    func applyStorage(op: String, key: String?, value: String?) {
        var storage = webStorage()
        switch op {
        case "set":
            guard let key, let value else { return }
            storage[key] = value
        case "remove":
            guard let key else { return }
            storage.removeValue(forKey: key)
        case "clear":
            storage.removeAll()
        default:
            return
        }
        writeStorage(storage)
    }

    /// The localStorage snapshot injected before the page boots. Values the
    /// native settings own always win; story progress survives between visits.
    func webSeed(preview: Bool = false) -> [String: String] {
        var seed = webStorage()
        seed["jc-sound"] = (preview ? false : sound) ? "on" : "off"
        seed["jc-scale-mode"] = "freeform"
        seed["jc-clouds"] = clouds ? "on" : "off"
        seed["jc-waves"] = waves ? "on" : "off"
        seed["jc-time"] = timeMode
        seed["jc-holiday-theme"] = holiday
        seed["jc-crt-v1"] = crtJSON()
        if !storyAuto {
            let day = max(1, min(11, storyDay))
            seed["jc-story-day"] = String(day)
            seed["jc-story-target"] = String(day)
            seed["jc-story-date"] = Self.dateKey(Date())
        }
        seed.removeValue(forKey: "jc-debug-story-day")
        return seed
    }

    private func crtJSON() -> String {
        let settings: [String: Any] = [
            "bypass": !crt,
            "blur": 1.0,
            "bleed": 0.7,
            "bloom": 0.08,
            "scanlines": 0.1,
            "curvature": 0.01,
            "vignette": 0.05,
        ]
        let lottes: [String: Any] = [
            "maskType": 3,
            "bloom": 0.15,
            "bypass": !crt,
        ]
        let state: [String: Any] = [
            "enabled": crt,
            "model": "creative",
            "settings": settings,
            "lottes": lottes,
        ]
        guard
            let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]),
            let json = String(data: data, encoding: .utf8)
        else { return "{}" }
        return json
    }

    static func dateKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 1970)-\((parts.month ?? 1) - 1)-\(parts.day ?? 1)"
    }
}
