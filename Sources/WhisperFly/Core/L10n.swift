import Foundation

/// The SwiftPM resource bundle (WhisperFly_WhisperFly.bundle).
///
/// SwiftPM's generated `Bundle.module` only looks next to the executable's
/// bundle root and at the absolute `.build` path of the machine that built it.
/// `scripts/build-app.sh` puts the bundle in `Contents/Resources`, where
/// `Bundle.module` never looks, so a packaged app only worked while that
/// `.build` folder still existed — anywhere else it crashed on the first
/// string. Look in `Contents/Resources` first; `Bundle.module` still covers
/// `swift run` and the tests.
private let resourceBundle: Bundle = {
    if let url = Bundle.main.url(forResource: "WhisperFly_WhisperFly", withExtension: "bundle"),
       let bundle = Bundle(url: url) {
        return bundle
    }
    return Bundle.module
}()

/// Resolves localized strings from the SwiftPM module bundle (WhisperFly_WhisperFly.bundle).
/// SwiftPM places resources in a sub-bundle, not in Bundle.main, so we must
/// always look them up in `resourceBundle`.
func L(_ key: String, _ defaultValue: String = "") -> String {
    resourceBundle.localizedString(forKey: key, value: defaultValue, table: nil)
}

func L(_ key: String, _ defaultValue: String = "", _ args: CVarArg...) -> String {
    String(format: L(key, defaultValue), arguments: args)
}
