import Foundation

private let resourceBundle: Bundle = {
    let bundleName = "WhisperFly_WhisperFly"
    if let bundleURL = Bundle.main.url(forResource: bundleName, withExtension: "bundle"),
       let bundle = Bundle(url: bundleURL) {
        return bundle
    }
    return Bundle.main
}()

/// Resolves localized strings. Falls back to Bundle.main if the SPM bundle is missing.
func L(_ key: String, _ defaultValue: String = "") -> String {
    resourceBundle.localizedString(forKey: key, value: defaultValue, table: nil)
}

func L(_ key: String, _ defaultValue: String = "", _ args: CVarArg...) -> String {
    String(format: L(key, defaultValue), arguments: args)
}
