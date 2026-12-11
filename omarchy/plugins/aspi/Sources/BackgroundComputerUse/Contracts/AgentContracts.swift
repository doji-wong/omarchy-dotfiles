import Foundation

enum AgentRunStatusDTO: String, Encodable, Equatable {
    case completed
    case unavailable
    case failed
}

enum AgentRunModeDTO: String, Codable, Equatable {
    case instant
    case localMLX
    case invalid

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = AgentRunModeDTO(rawValue: raw) ?? .invalid
    }
}

enum AgentRunLimits {
    static let defaultMaxSteps = 32
    static let minimumMaxSteps = 1
    static let maximumMaxSteps = 80

    static func clampedMaxSteps(_ value: Int?) -> Int {
        min(max(value ?? defaultMaxSteps, minimumMaxSteps), maximumMaxSteps)
    }
}

struct AgentAvailabilityResponse: Encodable {
    let contractVersion: String
    let available: Bool
    let unavailableReason: String?
    let recovery: [String]
    let defaultMode: AgentRunModeDTO
    let localModelEnabled: Bool
    let localModelAvailable: Bool
    let localModelUnavailableReason: String?
    let localModelRecovery: [String]
    let localModelID: String
    let localModelServerURL: String
    let notes: [String]
}

struct AgentRunRequest: Decodable {
    let prompt: String
    let selectedWindow: String?
    let mode: AgentRunModeDTO?
    let cursor: CursorRequestDTO?
    let maxSteps: Int?

    init(
        prompt: String,
        selectedWindow: String?,
        mode: AgentRunModeDTO? = nil,
        cursor: CursorRequestDTO?,
        maxSteps: Int?
    ) {
        self.prompt = prompt
        self.selectedWindow = selectedWindow
        self.mode = mode
        self.cursor = cursor
        self.maxSteps = maxSteps
    }
}

struct AgentStepDTO: Encodable {
    let index: Int
    let tool: String
    let ok: Bool
    let summary: String
    let targetWindow: String?
    let request: String?
    let responsePreview: String?
}

struct AgentSuggestedActionDTO: Encodable, Equatable {
    let title: String
    let prompt: String
    let symbolName: String
}

struct AgentRunResponse: Encodable {
    let contractVersion: String
    let ok: Bool
    let status: AgentRunStatusDTO
    let summary: String
    let steps: [AgentStepDTO]
    let warnings: [String]
    let suggestedActions: [AgentSuggestedActionDTO]

    init(
        contractVersion: String,
        ok: Bool,
        status: AgentRunStatusDTO,
        summary: String,
        steps: [AgentStepDTO],
        warnings: [String],
        suggestedActions: [AgentSuggestedActionDTO] = []
    ) {
        self.contractVersion = contractVersion
        self.ok = ok
        self.status = status
        self.summary = summary
        self.steps = steps
        self.warnings = warnings
        self.suggestedActions = suggestedActions
    }
}

struct AgentSettingsResponse: Encodable {
    let contractVersion: String
    let localModelEnabled: Bool
    let localModelID: String
    let localModelServerURL: String
}

struct UpdateAgentSettingsRequest: Decodable {
    let localModelEnabled: Bool?
    let localModelID: String?
    let localModelServerURL: String?
}

enum LocalModelRuntimeStateDTO: String, Encodable, Equatable {
    case disabled
    case notRunning
    case installing
    case starting
    case ready
    case failed
}

enum LocalModelRunnerDTO: String, Encodable, Equatable {
    case mlxLM
    case mlxVLM
}

struct LocalModelStatusResponse: Encodable {
    let contractVersion: String
    let enabled: Bool
    let installed: Bool
    let state: LocalModelRuntimeStateDTO
    let runner: LocalModelRunnerDTO
    let modelID: String
    let serverURL: String
    let chatCompletionsURL: String
    let processRunning: Bool
    let ready: Bool
    let summary: String
    let recovery: [String]
    let notes: [String]
}

struct LocalModelControlRequest: Decodable {
    let modelID: String?
    let serverURL: String?
}
