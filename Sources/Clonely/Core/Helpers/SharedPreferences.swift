import Foundation

public enum SharedPreferences {
    public static let domain = "io.coreify.clonely"
    public static let theme = "appearance.theme"
    public static let routesLinks = "clones.routesLinks"
    public static let suggestsRelaunch = "clones.suggestsRelaunch"

    public static func isOn(_ key: String, in defaults: UserDefaults? = UserDefaults(suiteName: domain)) -> Bool {
        defaults?.object(forKey: key) as? Bool ?? true
    }
}
