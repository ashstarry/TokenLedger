import Foundation

enum L10n {
    // Packaged apps carry .lproj folders in Contents/Resources. SwiftPM provides
    // the same tables in its resource bundle when running the executable directly.
    static let bundle: Bundle = {
        if Bundle.main.url(forResource: "TokenLedger", withExtension: "strings",
                           subdirectory: nil, localization: "en") != nil { return .main }
        return .module
    }()

    private static let language = bundle.preferredLocalizations.first ?? "en"
    static let isChinese = language.hasPrefix("zh")
    static let locale: Locale = {
        var components = Locale.Components(identifier: language)
        components.region = Locale.current.region
        return Locale(components: components)
    }()

    static func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = bundle.localizedString(forKey: key, value: key, table: "TokenLedger")
        return arguments.isEmpty ? format : String(format: format, locale: locale, arguments: arguments)
    }
}
