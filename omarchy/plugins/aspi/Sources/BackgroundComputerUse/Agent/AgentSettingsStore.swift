import Foundation

struct AgentSettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let localModelIDKey = "ASPI.Agent.localModelID"
    private let localModelServerURLKey = "ASPI.Agent.localModelServerURL"

    static let defaultLocalModelID = "mlx-community/gemma-4-e4b-it-4bit"
    static let defaultLocalModelServerURL = "http://127.0.0.1:38287"

    static let shared = AgentSettingsStore(defaults: .standard)

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var localModelEnabled: Bool {
        true
    }

    var localModelID: String {
        let value = defaults.string(forKey: localModelIDKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return value?.isEmpty == false ? value! : Self.defaultLocalModelID
    }

    var localModelServerURL: String {
        let value = defaults.string(forKey: localModelServerURLKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return value?.isEmpty == false ? value! : Self.defaultLocalModelServerURL
    }

    func setLocalModelEnabled(_ enabled: Bool) {
        // Local Gemma is the default agent path. Keep this method for older
        // control clients that may still POST the field.
    }

    func setLocalModelID(_ modelID: String) {
        let cleaned = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(cleaned.isEmpty ? Self.defaultLocalModelID : cleaned, forKey: localModelIDKey)
    }

    func setLocalModelServerURL(_ serverURL: String) {
        let cleaned = serverURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        defaults.set(cleaned.isEmpty ? Self.defaultLocalModelServerURL : cleaned, forKey: localModelServerURLKey)
    }

    func localModelConfiguration() -> LocalModelConfiguration {
        LocalModelConfiguration(
            enabled: localModelEnabled,
            modelID: localModelID,
            serverURL: localModelServerURL
        )
    }

    func response() -> AgentSettingsResponse {
        AgentSettingsResponse(
            contractVersion: ContractVersion.current,
            localModelEnabled: localModelEnabled,
            localModelID: localModelID,
            localModelServerURL: localModelServerURL
        )
    }
}
