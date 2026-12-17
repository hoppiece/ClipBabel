import Foundation

enum InterfaceLanguage: String, CaseIterable {
    case system, ja, en

    func resolved(preferences: [String] = Locale.preferredLanguages) -> InterfaceLanguage {
        guard self == .system else { return self }
        let best = Bundle.preferredLocalizations(from: ["en", "ja"], forPreferences: preferences).first
        return best == "ja" ? .ja : .en
    }
}

// Keep notices as keys until display so an active alert can change language.
enum UIKey: String, CaseIterable {
    case setup, setupDetail, acceptLicense, download, downloading, verifying, cancel
    case quitShort, setupRequired, storageError, downloadBusy, downloadError, integrityError
    case settings, settingsMenu, general, appLanguage, systemLanguage, alwaysOnTop
    case clipboard, onOpen, onCopy, copyNote, clipboardNote, enableWatching, characterLimit
    case target, automatic, japanese, english, autoHint, source
    case models, activeModel, experimental, addModel, modelNote
    case translation, previousTranslation, stop, typeHere, translate, draft, undo, redo, cut, paste
    case clear, copy, copyTranslation, copied, preparing, preparationNote, translating
    case retry, again, fewerLines, byParagraph
    case local, characters, oneCharacter
    case tokens, oneToken, counts, segments, seconds, outputCount
    case memory, speed, refresh, more, loading, manual
    case translateClipboard, openSettings, openWindow, showWindow, copyAndClose, quit
    case hide, help, helpIntro
    case edit, selectAll, window
    case close, minimize, licenseTitle, waiting
    case changed, clipboardDenied, clipboardUnavailable, unsupported, concealed, tooLong, tooLongMax, empty
    case size, load, context, inference, truncated, noText
}

struct InterfaceStrings {
    static let appName = "Clip Babel"
    private static let english = InterfaceStrings(code: "en")
    private static let japanese = InterfaceStrings(code: "ja")
    let code: String
    let locale: Locale
    private let bundle: Bundle

    static func forLanguage(_ language: InterfaceLanguage) -> InterfaceStrings {
        language.resolved() == .ja ? japanese : english
    }

    var modelLicenseURL: URL {
        URL(string: "https://plamo.preferredai.jp/info/plamo-community-license-\(code)")!
    }

    private init(code: String) {
        self.code = code
        locale = Locale(identifier: code)
        let path = Bundle.main.url(forResource: code, withExtension: "lproj")
        bundle = path.flatMap { Bundle(url: $0) } ?? .main
    }

    subscript(_ key: UIKey) -> String {
        bundle.localizedString(forKey: key.rawValue, value: nil, table: nil)
    }

    func format(_ key: UIKey, _ value: CVarArg) -> String {
        String(format: self[key], locale: locale, arguments: [value])
    }

    func modelSize(_ model: ModelSpec) -> String {
        model.size.formatted(.byteCount(style: .file).locale(locale))
    }

    func shortcut(_ key: UIKey, _ binding: String) -> String {
        self[key] + "  " + binding
    }

    func count(_ key: UIKey, _ n: Int) -> String {
        if n == 1 && key == .characters { return self[.oneCharacter] }
        if n == 1 && key == .tokens { return self[.oneToken] }
        return format(key, n.formatted(.number.locale(locale)))
    }

    func notice(_ key: UIKey, limit: Int) -> String {
        switch key {
        case .tooLong, .tooLongMax: return format(key, count(.characters, limit))
        default: return self[key]
        }
    }
}
