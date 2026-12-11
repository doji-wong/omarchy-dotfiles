import Foundation

protocol AgentPlanning {
    func run(request: AgentRunRequest) -> AgentRunResponse
}

struct AgentRouteService {
    private let availabilityProvider: () -> AgentAvailabilityResponse
    private let instantPlanner: AgentPlanning
    private let localModelPlanner: AgentPlanning

    init(
        availabilityProvider: @escaping () -> AgentAvailabilityResponse = { AgentAvailability.current() },
        planner: AgentPlanning = HeuristicAgentPlanner(),
        localModelPlanner: AgentPlanning = LocalMLXAgentPlanner()
    ) {
        self.availabilityProvider = availabilityProvider
        self.instantPlanner = planner
        self.localModelPlanner = localModelPlanner
    }

    func availability() -> AgentAvailabilityResponse {
        availabilityProvider()
    }

    func run(request: AgentRunRequest) -> AgentRunResponse {
        let normalizedPrompt = request.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedPrompt.isEmpty == false else {
            return AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: "Enter a natural-language desktop task.",
                steps: [],
                warnings: ["The agent prompt was empty."]
            )
        }

        let availability = availabilityProvider()
        let mode = request.mode ?? availability.defaultMode

        switch mode {
        case .instant:
            guard availability.available else {
                return AgentRunResponse(
                    contractVersion: ContractVersion.current,
                    ok: false,
                    status: .unavailable,
                    summary: availability.unavailableReason ?? "The instant desktop agent is unavailable.",
                    steps: [],
                    warnings: availability.recovery
                )
            }
            return responseWithCompletionSound(instantPlanner.run(request: request), request: request)
        case .localMLX:
            if request.mode == nil, shouldUseInstantFastPath(prompt: normalizedPrompt) {
                let instantResponse = instantPlanner.run(request: request)
                if instantResponse.ok || containsUnsafeToRepeatAction(instantResponse) {
                    return responseWithCompletionSound(instantResponse, request: request)
                }

                guard availability.localModelAvailable else {
                    return responseWithCompletionSound(
                        instantResponse.withPrependedWarnings(
                            [
                                "Aspi tried the reliable local executor first, but Local Gemma was unavailable for recovery.",
                                availability.localModelUnavailableReason ?? "Local Gemma/MLX is unavailable.",
                            ] + availability.localModelRecovery
                        ),
                        request: request
                    )
                }

                let localResponse = localModelPlanner.run(request: request)
                return responseWithCompletionSound(
                    localResponse.withPrependedWarnings(
                        [
                            "Aspi tried the reliable local executor first, then asked Local Gemma to recover.",
                            instantResponse.summary,
                        ] + instantResponse.warnings
                    ),
                    request: request
                )
            }

            guard availability.localModelAvailable else {
                return AgentRunResponse(
                    contractVersion: ContractVersion.current,
                    ok: false,
                    status: .unavailable,
                    summary: availability.localModelUnavailableReason ?? "Local Gemma/MLX is unavailable.",
                    steps: [],
                    warnings: availability.localModelRecovery
                )
            }
            let localResponse = localModelPlanner.run(request: request)
            if request.mode == nil, shouldFallbackToInstant(request: request, localResponse: localResponse) {
                let fallback = instantPlanner.run(request: request)
                return responseWithCompletionSound(
                    fallback.withPrependedWarnings(
                        [
                            "Local Gemma failed before taking a desktop action, so Aspi used the instant local executor.",
                            localResponse.summary,
                        ] + localResponse.warnings
                    ),
                    request: request
                )
            }
            return responseWithCompletionSound(localResponse, request: request)
        case .invalid:
            return AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .unavailable,
                summary: "Unsupported agent mode.",
                steps: [],
                warnings: ["Use mode 'localMLX' or 'instant'."]
            )
        }
    }

    private func responseWithCompletionSound(
        _ response: AgentRunResponse,
        request: AgentRunRequest
    ) -> AgentRunResponse {
        let enriched = response.withSuggestedActions(
            AgentFollowUpSuggestionProvider.suggestedActions(for: request, response: response)
        )
        if enriched.ok {
            CursorRuntime.playSound(.chat)
        }
        return enriched
    }

    private func shouldUseInstantFastPath(prompt: String) -> Bool {
        guard HeuristicCommandParser.isReliablePlan(prompt) else {
            return false
        }
        return HeuristicCommandParser.parsePlan(prompt).count <= 1
    }

    private func shouldFallbackToInstant(request: AgentRunRequest, localResponse: AgentRunResponse) -> Bool {
        guard localResponse.ok == false,
              shouldUseInstantFastPath(prompt: request.prompt),
              AgentPromptClassifier.isDesktopObservationPrompt(request.prompt) == false else {
            return false
        }
        return containsUnsafeToRepeatAction(localResponse) == false
    }

    private func containsUnsafeToRepeatAction(_ response: AgentRunResponse) -> Bool {
        response.steps.contains { Self.isUnsafeToRepeatTool($0.tool) }
    }

    private static func isUnsafeToRepeatTool(_ tool: String) -> Bool {
        switch tool {
        case "click", "type_text", "press_key", "set_value", "perform_secondary_action",
            "scroll", "drag", "resize", "set_window_frame", "music_control":
            return true
        default:
            return false
        }
    }
}

private extension AgentRunResponse {
    func withPrependedWarnings(_ newWarnings: [String]) -> AgentRunResponse {
        AgentRunResponse(
            contractVersion: contractVersion,
            ok: ok,
            status: status,
            summary: summary,
            steps: steps,
            warnings: (newWarnings + warnings).filter { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false },
            suggestedActions: suggestedActions
        )
    }

    func withSuggestedActions(_ actions: [AgentSuggestedActionDTO]) -> AgentRunResponse {
        AgentRunResponse(
            contractVersion: contractVersion,
            ok: ok,
            status: status,
            summary: summary,
            steps: steps,
            warnings: warnings,
            suggestedActions: suggestedActions.isEmpty ? actions : suggestedActions
        )
    }
}

enum AgentAvailability {
    static func current(settingsStore: AgentSettingsStore = .shared) -> AgentAvailabilityResponse {
        let localStatus = LocalModelRuntime.shared.status(configuration: settingsStore.localModelConfiguration())
        return AgentAvailabilityMapper.response(localModelStatus: localStatus)
    }

    static func response(
        available: Bool = true,
        unavailableReason: String? = nil,
        recovery: [String] = [],
        defaultMode: AgentRunModeDTO = .localMLX,
        localModelEnabled: Bool = true,
        localModelAvailable: Bool = false,
        localModelUnavailableReason: String? = nil,
        localModelRecovery: [String] = [],
        localModelID: String = AgentSettingsStore.defaultLocalModelID,
        localModelServerURL: String = AgentSettingsStore.defaultLocalModelServerURL,
        notes: [String] = []
    ) -> AgentAvailabilityResponse {
        AgentAvailabilityResponse(
            contractVersion: ContractVersion.current,
            available: available,
            unavailableReason: unavailableReason,
            recovery: recovery,
            defaultMode: defaultMode,
            localModelEnabled: localModelEnabled,
            localModelAvailable: localModelAvailable,
            localModelUnavailableReason: localModelUnavailableReason,
            localModelRecovery: localModelRecovery,
            localModelID: localModelID,
            localModelServerURL: localModelServerURL,
            notes: notes
        )
    }
}

enum AgentAvailabilityMapper {
    static func response(
        localModelStatus: LocalModelStatusResponse = LocalModelRuntime.shared.status(
            configuration: AgentSettingsStore.shared.localModelConfiguration()
        )
    ) -> AgentAvailabilityResponse {
        let localEnabled = localModelStatus.enabled
        let localReady = localModelStatus.ready
        return AgentAvailability.response(
            available: true,
            unavailableReason: nil,
            recovery: [],
            defaultMode: .localMLX,
            localModelEnabled: localEnabled,
            localModelAvailable: localReady,
            localModelUnavailableReason: localReady ? nil : localModelStatus.state.rawValue,
            localModelRecovery: localReady ? [] : localModelStatus.recovery,
            localModelID: localModelStatus.modelID,
            localModelServerURL: localModelStatus.serverURL,
            notes: localModelStatus.notes
        )
    }
}
