import Foundation

final class RuntimeNetworkSettings: @unchecked Sendable {
    static let shared = RuntimeNetworkSettings()

    private let defaults: UserDefaults
    private let key = "ASPI.Runtime.AllowsLANAccess"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var allowsLANAccess: Bool {
        defaults.bool(forKey: key)
    }

    func setAllowsLANAccess(_ allowed: Bool) {
        defaults.set(allowed, forKey: key)
    }
}

