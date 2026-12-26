import Foundation

/// A text of Localizable.xcstrings with its arguments.
func text(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    return args.isEmpty ? format : String(format: format, locale: appLocale, arguments: args)
}

/// The language the texts come in, one of `CFBundleLocalizations`.
var appLanguage: String { Bundle.main.preferredLocalizations.first ?? "en" }
