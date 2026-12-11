import XCTest
@testable import BackgroundComputerUse

final class AgentRouteServiceTests: XCTestCase {
    func testAvailabilityMapperDefaultsToLocalGemma() {
        let response = AgentAvailabilityMapper.response(
            localModelStatus: LocalModelStatusResponse(
                contractVersion: ContractVersion.current,
                enabled: true,
                installed: true,
                state: .ready,
                runner: .mlxVLM,
                modelID: "mlx-community/gemma-4-e4b-it-4bit",
                serverURL: "http://127.0.0.1:38287",
                chatCompletionsURL: "http://127.0.0.1:38287/v1/chat/completions",
                processRunning: true,
                ready: true,
                summary: "Ready",
                recovery: [],
                notes: ["ready"]
            )
        )

        XCTAssertTrue(response.available)
        XCTAssertEqual(response.defaultMode, .localMLX)
        XCTAssertTrue(response.localModelEnabled)
        XCTAssertTrue(response.localModelAvailable)
        XCTAssertEqual(response.notes, ["ready"])
    }

    func testLocalModelModeEnabledButUnavailableDoesNotInvokePlanner() {
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(
                    defaultMode: .localMLX,
                    localModelEnabled: true,
                    localModelAvailable: false,
                    localModelUnavailableReason: "notRunning",
                    localModelRecovery: ["Start the local model first."]
                )
            },
            planner: FakeAgentPlanner(
                response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Instant", steps: [], warnings: [])
            ),
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "highlight Safari",
                selectedWindow: nil,
                mode: .localMLX,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.status, .unavailable)
        XCTAssertEqual(response.summary, "notRunning")
        XCTAssertEqual(response.warnings, ["Start the local model first."])
        XCTAssertEqual(localPlanner.runCount, 0)
    }

    func testExplicitLocalModelUsesGemmaPlannerForConcreteActions() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: false, status: .failed, summary: "Should not run", steps: [], warnings: [])
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Completed 2 actions. Opened Safari. Fetched Safari to the cursor.",
                steps: [
                    AgentStepDTO(index: 1, tool: "open_app", ok: true, summary: "Opened Safari.", targetWindow: nil, request: nil, responsePreview: nil),
                    AgentStepDTO(index: 2, tool: "fetch_window", ok: true, summary: "Fetched Safari.", targetWindow: "w_safari", request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(defaultMode: .localMLX, localModelEnabled: true, localModelAvailable: true)
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "open Safari then fetch it", selectedWindow: nil, mode: .localMLX, cursor: nil, maxSteps: nil)
        )

        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.steps.map(\.tool), ["open_app", "fetch_window"])
        XCTAssertEqual(instantPlanner.runCount, 0)
        XCTAssertEqual(localPlanner.runCount, 1)
    }

    func testDefaultMultiStepTaskUsesGemmaBeforeInstantParser() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: false, status: .failed, summary: "Should not run", steps: [], warnings: [])
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Local Gemma completed 2 actions. Opened Safari. Fetched Safari to the cursor.",
                steps: [
                    AgentStepDTO(index: 1, tool: "open_app", ok: true, summary: "Opened Safari.", targetWindow: nil, request: nil, responsePreview: nil),
                    AgentStepDTO(index: 2, tool: "fetch_window", ok: true, summary: "Fetched Safari.", targetWindow: "w_safari", request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(defaultMode: .localMLX, localModelEnabled: true, localModelAvailable: true)
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "open Safari then fetch it", selectedWindow: nil, mode: nil, cursor: nil, maxSteps: nil)
        )

        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.steps.map(\.tool), ["open_app", "fetch_window"])
        XCTAssertEqual(instantPlanner.runCount, 0)
        XCTAssertEqual(localPlanner.runCount, 1)
    }

    func testDefaultReliableTaskUsesInstantFastPathWhenGemmaUnavailable() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Fetched Terminal to the cursor.",
                steps: [
                    AgentStepDTO(index: 1, tool: "fetch_window", ok: true, summary: "Fetched.", targetWindow: "w_terminal", request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(
                    defaultMode: .localMLX,
                    localModelEnabled: true,
                    localModelAvailable: false,
                    localModelUnavailableReason: "notRunning",
                    localModelRecovery: ["Start the local model first."]
                )
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "fetch Terminal", selectedWindow: nil, mode: nil, cursor: nil, maxSteps: nil)
        )

        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.status, .completed)
        XCTAssertEqual(response.summary, "Fetched Terminal to the cursor.")
        XCTAssertEqual(response.steps.map(\.tool), ["fetch_window"])
        XCTAssertEqual(response.warnings, [])
        XCTAssertEqual(instantPlanner.runCount, 1)
        XCTAssertEqual(localPlanner.runCount, 0)
    }

    func testDefaultMultiStepTaskDoesNotUseInstantParserWhenGemmaUnavailable() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(
                    defaultMode: .localMLX,
                    localModelEnabled: true,
                    localModelAvailable: false,
                    localModelUnavailableReason: "notRunning",
                    localModelRecovery: ["Start the local model first."]
                )
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "open Safari then fetch it", selectedWindow: nil, mode: nil, cursor: nil, maxSteps: nil)
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.status, .unavailable)
        XCTAssertEqual(response.summary, "notRunning")
        XCTAssertEqual(response.warnings, ["Start the local model first."])
        XCTAssertEqual(instantPlanner.runCount, 0)
        XCTAssertEqual(localPlanner.runCount, 0)
    }

    func testDefaultUnreliablePromptReturnsUnavailableWhenGemmaUnavailable() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(
                    defaultMode: .localMLX,
                    localModelEnabled: true,
                    localModelAvailable: false,
                    localModelUnavailableReason: "notRunning",
                    localModelRecovery: ["Start the local model first."]
                )
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "what do you see?", selectedWindow: nil, mode: nil, cursor: nil, maxSteps: nil)
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.status, .unavailable)
        XCTAssertEqual(response.summary, "notRunning")
        XCTAssertEqual(response.warnings, ["Start the local model first."])
        XCTAssertEqual(instantPlanner.runCount, 0)
        XCTAssertEqual(localPlanner.runCount, 0)
    }

    func testLocalModelFailureBeforeActionsDoesNotFallbackToInstantPlanner() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Minimized Visual Studio Code.",
                steps: [
                    AgentStepDTO(
                        index: 1,
                        tool: "press_key",
                        ok: true,
                        summary: "Pressed command+m.",
                        targetWindow: "w_code",
                        request: "key=command+m",
                        responsePreview: nil
                    )
                ],
                warnings: []
            )
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: "Local Gemma could not complete the request: Local model server returned HTTP 500: Internal Server Error",
                steps: [],
                warnings: ["Local model error: HTTP 500"]
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(
                    defaultMode: .localMLX,
                    localModelEnabled: true,
                    localModelAvailable: true
                )
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "minimize the visual studio code window",
                selectedWindow: nil,
                mode: .localMLX,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.summary, "Local Gemma could not complete the request: Local model server returned HTTP 500: Internal Server Error")
        XCTAssertEqual(localPlanner.runCount, 1)
        XCTAssertEqual(instantPlanner.runCount, 0)
    }

    func testDefaultMultiStepLocalModelFailureDoesNotFallbackToInstantParser() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Instant parser completed the multi-step task.",
                steps: [
                    AgentStepDTO(index: 1, tool: "open_app", ok: true, summary: "Opened Safari.", targetWindow: nil, request: nil, responsePreview: nil),
                    AgentStepDTO(index: 2, tool: "fetch_window", ok: true, summary: "Fetched Safari.", targetWindow: "w_safari", request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: "Local Gemma could not complete the request: Local model server returned HTTP 500.",
                steps: [],
                warnings: ["Local model error: HTTP 500"]
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(
                    defaultMode: .localMLX,
                    localModelEnabled: true,
                    localModelAvailable: true
                )
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "open Safari then fetch it",
                selectedWindow: nil,
                mode: nil,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.summary, "Local Gemma could not complete the request: Local model server returned HTTP 500.")
        XCTAssertEqual(localPlanner.runCount, 1)
        XCTAssertEqual(instantPlanner.runCount, 0)
    }

    func testDefaultReliableTaskFallsBackToGemmaIfInstantFailsBeforeUnsafeAction() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: "Instant parser could not resolve Safari.",
                steps: [
                    AgentStepDTO(
                        index: 1,
                        tool: "list_windows",
                        ok: true,
                        summary: "Listed windows.",
                        targetWindow: nil,
                        request: nil,
                        responsePreview: nil
                    )
                ],
                warnings: ["Instant parser error: no window"]
            )
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Highlighted Safari.",
                steps: [
                    AgentStepDTO(index: 1, tool: "highlight_window", ok: true, summary: "Highlighted Safari.", targetWindow: "w_safari", request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(defaultMode: .localMLX, localModelEnabled: true, localModelAvailable: true)
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "highlight Safari",
                selectedWindow: nil,
                mode: nil,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.summary, "Highlighted Safari.")
        XCTAssertEqual(response.steps.map(\.tool), ["highlight_window"])
        XCTAssertEqual(response.warnings.first, "Aspi tried the reliable local executor first, then asked Local Gemma to recover.")
        XCTAssertEqual(instantPlanner.runCount, 1)
        XCTAssertEqual(localPlanner.runCount, 1)
    }

    func testDefaultReliableTaskDoesNotFallbackAfterUnsafeInstantAction() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: "Instant parser failed after clicking.",
                steps: [
                    AgentStepDTO(index: 1, tool: "click", ok: true, summary: "Clicked.", targetWindow: "w_notes", request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(defaultMode: .localMLX, localModelEnabled: true, localModelAvailable: true)
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "click the search field in Notes",
                selectedWindow: nil,
                mode: nil,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.summary, "Instant parser failed after clicking.")
        XCTAssertEqual(instantPlanner.runCount, 1)
        XCTAssertEqual(localPlanner.runCount, 0)
    }

    func testLocalModelReadOnlyStepLimitDoesNotFallbackToParser() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Typed hello into Terminal.",
                steps: [
                    AgentStepDTO(index: 1, tool: "type_text", ok: true, summary: "Typed.", targetWindow: "w_terminal", request: "textLength=5", responsePreview: nil),
                ],
                warnings: []
            )
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Local Gemma completed 2 desktop steps.",
                steps: [
                    AgentStepDTO(index: 1, tool: "list_windows", ok: true, summary: "Listed windows.", targetWindow: nil, request: nil, responsePreview: nil),
                    AgentStepDTO(index: 2, tool: "get_window_state", ok: true, summary: "Read Terminal.", targetWindow: "w_terminal", request: nil, responsePreview: nil),
                ],
                warnings: ["Local Gemma stopped because it reached the 2-step limit."]
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(defaultMode: .localMLX, localModelEnabled: true, localModelAvailable: true)
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "type hello into Terminal", selectedWindow: nil, mode: .localMLX, cursor: nil, maxSteps: 2)
        )

        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.steps.map(\.tool), ["list_windows", "get_window_state"])
        XCTAssertEqual(localPlanner.runCount, 1)
        XCTAssertEqual(instantPlanner.runCount, 0)
        XCTAssertTrue(response.summary.contains("Local Gemma completed 2 desktop steps."))
    }

    func testLocalModelReadOnlyFailureForObservationPromptDoesNotFallbackToActionParser() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Instant", steps: [], warnings: [])
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: "Local Gemma could not answer after observing the screen.",
                steps: [
                    AgentStepDTO(index: 1, tool: "observe_desktop", ok: true, summary: "Observed desktop.", targetWindow: nil, request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(defaultMode: .localMLX, localModelEnabled: true, localModelAvailable: true)
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "what's on my screen?", selectedWindow: nil, mode: nil, cursor: nil, maxSteps: nil)
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.summary, "Local Gemma could not answer after observing the screen.")
        XCTAssertEqual(localPlanner.runCount, 1)
        XCTAssertEqual(instantPlanner.runCount, 0)
    }

    func testDefaultVisualQuestionSkipsInstantFastPath() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "I can see Safari and Terminal.",
                steps: [
                    AgentStepDTO(index: 1, tool: "observe_desktop", ok: true, summary: "Observed desktop.", targetWindow: nil, request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(defaultMode: .localMLX, localModelEnabled: true, localModelAvailable: true)
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "what do you see?", selectedWindow: nil, mode: nil, cursor: nil, maxSteps: nil)
        )

        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.steps.map(\.tool), ["observe_desktop"])
        XCTAssertEqual(localPlanner.runCount, 1)
        XCTAssertEqual(instantPlanner.runCount, 0)
    }

    func testLocalModelFailureAfterActionsDoesNotFallbackToAvoidDuplicateActions() {
        let instantPlanner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Instant", steps: [], warnings: [])
        )
        let localPlanner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: "Local Gemma failed after acting.",
                steps: [
                    AgentStepDTO(index: 1, tool: "click", ok: true, summary: "Clicked.", targetWindow: "w", request: nil, responsePreview: nil)
                ],
                warnings: []
            )
        )
        let service = AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(defaultMode: .localMLX, localModelEnabled: true, localModelAvailable: true)
            },
            planner: instantPlanner,
            localModelPlanner: localPlanner
        )

        let response = service.run(
            request: AgentRunRequest(prompt: "click something", selectedWindow: nil, mode: .localMLX, cursor: nil, maxSteps: nil)
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.summary, "Local Gemma failed after acting.")
        XCTAssertEqual(instantPlanner.runCount, 0)
    }

    func testPromptClassifierSeparatesQuestionsFromCommands() {
        XCTAssertEqual(AgentPromptClassifier.classify("what is the difference between RAM and storage?"), .answer)
        XCTAssertEqual(AgentPromptClassifier.classify("write a short haiku about orange UI"), .answer)
        XCTAssertEqual(AgentPromptClassifier.classify("can you explain what this app does?"), .answer)
        XCTAssertEqual(AgentPromptClassifier.classify("show me a quick example of recursion"), .answer)

        XCTAssertEqual(AgentPromptClassifier.classify("open Safari"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("can you open Safari for me?"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("show me Safari"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("type hello into Terminal"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("minimize the visual studio code window"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("search the web for mlx gemma"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("what's on my screen?"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("describe this window"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("can you read the active window?"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("what windows are open right now?"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("which apps are running?"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("what do you see?"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("what is this?"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("what is the current window?"), .command)
        XCTAssertEqual(AgentPromptClassifier.classify("tell me what apps are open"), .command)
        XCTAssertTrue(AgentPromptClassifier.isDesktopObservationPrompt("what windows are open right now?"))
        XCTAssertFalse(AgentPromptClassifier.isDesktopObservationPrompt("open Safari"))
    }

    func testInvalidModeReturnsUnavailableWithoutPlanner() {
        let planner = CountingAgentPlanner(
            response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
        )
        let service = AgentRouteService(
            availabilityProvider: { AgentAvailability.response() },
            planner: planner
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "highlight Safari",
                selectedWindow: nil,
                mode: .invalid,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.status, .unavailable)
        XCTAssertEqual(planner.runCount, 0)
    }

    func testSettingsStoreDefaultsGemmaOnAndPersistsModelConfiguration() {
        let suiteName = "ASPITests.AgentSettings.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = AgentSettingsStore(defaults: defaults)

        XCTAssertTrue(store.localModelEnabled)
        XCTAssertEqual(store.localModelID, AgentSettingsStore.defaultLocalModelID)
        XCTAssertEqual(store.localModelServerURL, AgentSettingsStore.defaultLocalModelServerURL)

        store.setLocalModelEnabled(false)
        store.setLocalModelID("mlx-community/gemma-4-26b-a4b-it-4bit")
        store.setLocalModelServerURL("http://127.0.0.1:38288/")
        XCTAssertTrue(AgentSettingsStore(defaults: defaults).localModelEnabled)
        XCTAssertEqual(AgentSettingsStore(defaults: defaults).localModelID, "mlx-community/gemma-4-26b-a4b-it-4bit")
        XCTAssertEqual(AgentSettingsStore(defaults: defaults).localModelServerURL, "http://127.0.0.1:38288")

        defaults.removePersistentDomain(forName: suiteName)
    }

    func testGemmaNativeToolCallParserParsesGemma4Format() throws {
        let call = try XCTUnwrap(
            GemmaNativeToolCallParser.parseFirst(
                in: #"<|tool_call>call:press_key{window:<|"|>w_safari<|"|>,key:<|"|>command+l<|"|>,count:2}<tool_call|><|tool_response>"#
            )
        )

        XCTAssertEqual(call.name, "press_key")
        XCTAssertEqual(call.arguments["window"] as? String, "w_safari")
        XCTAssertEqual(call.arguments["key"] as? String, "command+l")
        XCTAssertEqual(call.arguments["count"] as? Int, 2)
    }

    func testGemmaNativeToolCallParserParsesFunctionGemmaFormat() throws {
        let call = try XCTUnwrap(
            GemmaNativeToolCallParser.parseFirst(
                in: #"<start_function_call>call:type_text{window:<escape>w_terminal<escape>,text:<escape>echo hello<escape>}<end_function_call>"#
            )
        )

        XCTAssertEqual(call.name, "type_text")
        XCTAssertEqual(call.arguments["window"] as? String, "w_terminal")
        XCTAssertEqual(call.arguments["text"] as? String, "echo hello")
    }

    func testFakeReadOnlyPromptProducesLoggedStep() {
        let service = serviceReturning(
            steps: [
                AgentStepDTO(
                    index: 1,
                    tool: "highlight_window",
                    ok: true,
                    summary: "Succeeded",
                    targetWindow: "w_safari",
                    request: "window=w_safari",
                    responsePreview: "{\"ok\":true}"
                )
            ],
            summary: "Highlighted Safari."
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "show me the Safari window",
                selectedWindow: nil,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.steps.first?.tool, "highlight_window")
        XCTAssertEqual(response.summary, "Highlighted Safari.")
    }

    func testFakeClickPromptProducesClickStep() {
        let service = serviceReturning(
            steps: [
                AgentStepDTO(index: 1, tool: "get_window_state", ok: true, summary: "Succeeded", targetWindow: "w_notes", request: nil, responsePreview: nil),
                AgentStepDTO(index: 2, tool: "click", ok: true, summary: "Succeeded", targetWindow: "w_notes", request: "elementIndex=4", responsePreview: nil),
            ],
            summary: "Clicked the requested item."
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "click the search field in Notes",
                selectedWindow: "w_notes",
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertEqual(response.steps.map(\.tool), ["get_window_state", "click"])
    }

    func testFakeTypePromptProducesTypeStep() {
        let service = serviceReturning(
            steps: [
                AgentStepDTO(index: 1, tool: "get_window_state", ok: true, summary: "Succeeded", targetWindow: "w_terminal", request: nil, responsePreview: nil),
                AgentStepDTO(index: 2, tool: "type_text", ok: true, summary: "Succeeded", targetWindow: "w_terminal", request: "textLength=5", responsePreview: nil),
            ],
            summary: "Typed into Terminal."
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "type hello into Terminal",
                selectedWindow: nil,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertEqual(response.steps.last?.tool, "type_text")
    }

    func testMaxStepClampUsesDefaultAndHardBounds() {
        XCTAssertEqual(AgentRunLimits.clampedMaxSteps(nil), 32)
        XCTAssertEqual(AgentRunLimits.clampedMaxSteps(-4), 1)
        XCTAssertEqual(AgentRunLimits.clampedMaxSteps(2), 2)
        XCTAssertEqual(AgentRunLimits.clampedMaxSteps(42), 42)
        XCTAssertEqual(AgentRunLimits.clampedMaxSteps(200), 80)
    }

    func testAgentCursorStatusTextNamesStepActions() {
        XCTAssertEqual(
            AgentCursorStatusText.toolStatus(
                name: "observe_desktop",
                targetWindow: nil,
                requestSummary: "maxNodes=500",
                index: 1
            ),
            "Step 1: Reading screen..."
        )
        XCTAssertEqual(
            AgentCursorStatusText.toolStatus(
                name: "list_windows",
                targetWindow: nil,
                requestSummary: "app=Safari",
                index: 2
            ),
            "Step 2: Checking Safari windows..."
        )
        XCTAssertEqual(
            AgentCursorStatusText.toolStatus(
                name: "press_key",
                targetWindow: "w_safari",
                requestSummary: "window=w_safari, key=command+l",
                index: 3
            ),
            "Step 3: Pressing command+l..."
        )
        XCTAssertEqual(
            AgentCursorStatusText.thinkingStatus("Thinking...", stepIndex: 0),
            "Step 1: Thinking..."
        )
    }

    func testMultiStepResponseIncludesSuggestedQuickActions() {
        let planner = CountingAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: "Opened Safari and searched.",
                steps: [
                    AgentStepDTO(index: 1, tool: "open_app", ok: true, summary: "Opened Safari.", targetWindow: nil, request: nil, responsePreview: nil),
                    AgentStepDTO(index: 2, tool: "type_text", ok: true, summary: "Typed query.", targetWindow: "w_safari", request: nil, responsePreview: nil),
                ],
                warnings: []
            )
        )
        let service = AgentRouteService(
            availabilityProvider: { AgentAvailability.response(defaultMode: .instant) },
            planner: planner,
            localModelPlanner: CountingAgentPlanner(
                response: AgentRunResponse(contractVersion: ContractVersion.current, ok: true, status: .completed, summary: "Should not run", steps: [], warnings: [])
            )
        )

        let response = service.run(
            request: AgentRunRequest(
                prompt: "search google for aspi",
                selectedWindow: nil,
                mode: .instant,
                cursor: nil,
                maxSteps: nil
            )
        )

        XCTAssertEqual(planner.runCount, 1)
        XCTAssertEqual(response.suggestedActions.first?.title, "Suggest next steps")
        XCTAssertTrue(response.suggestedActions.contains { $0.prompt.normalizedAgentText.hasPrefix("summarize ") })
    }

    func testSingleStepResponseDoesNotIncludeSuggestedQuickActions() {
        let response = AgentRunResponse(
            contractVersion: ContractVersion.current,
            ok: true,
            status: .completed,
            summary: "Highlighted Safari.",
            steps: [
                AgentStepDTO(index: 1, tool: "highlight_window", ok: true, summary: "Highlighted.", targetWindow: "w_safari", request: nil, responsePreview: nil),
            ],
            warnings: []
        )

        let actions = AgentFollowUpSuggestionProvider.suggestedActions(
            for: AgentRunRequest(prompt: "highlight Safari", selectedWindow: nil, cursor: nil, maxSteps: nil),
            response: response
        )

        XCTAssertEqual(actions, [])
    }

    func testHeuristicParserCoversCommonCommands() {
        XCTAssertEqual(HeuristicCommandParser.parse("highlight Safari").intent, .highlight)
        XCTAssertEqual(HeuristicCommandParser.parse("fetch Safari").intent, .fetchWindow)
        XCTAssertEqual(HeuristicCommandParser.parse("bring Terminal here").intent, .fetchWindow)
        XCTAssertEqual(HeuristicCommandParser.parse("bring the terminal here").targetPhrase, "terminal")
        XCTAssertEqual(HeuristicCommandParser.parse("bring over Terminal").intent, .fetchWindow)
        XCTAssertEqual(HeuristicCommandParser.parse("drag Spotify to my cursor").intent, .fetchWindow)
        XCTAssertEqual(HeuristicCommandParser.parse("drag Spotify").intent, .fetchWindow)
        XCTAssertEqual(HeuristicCommandParser.parse("drag Terminal to 100, 200").intent, .moveWindow)
        XCTAssertEqual(HeuristicCommandParser.parse("open Spotify").intent, .openApp)
        XCTAssertEqual(HeuristicCommandParser.parse("switch to Terminal").intent, .openApp)
        XCTAssertEqual(HeuristicCommandParser.parse("click the search field in Notes").intent, .click)
        XCTAssertEqual(HeuristicCommandParser.parse("choose the search field in Notes").intent, .click)
        XCTAssertEqual(HeuristicCommandParser.parse("double click the file in Finder").clickCount, 2)
        XCTAssertEqual(HeuristicCommandParser.parse("type hello into Terminal").intent, .typeText)
        XCTAssertEqual(HeuristicCommandParser.parse("fill search with hello in Safari").intent, .typeText)
        XCTAssertEqual(HeuristicCommandParser.parse("press command f in Safari").intent, .pressKey)
        XCTAssertEqual(HeuristicCommandParser.parse("cmd+f in Safari").intent, .pressKey)
        XCTAssertEqual(HeuristicCommandParser.parse("scroll down in the selected window").intent, .scroll)
        XCTAssertEqual(HeuristicCommandParser.parse("refresh page in Safari").key, "command+r")
        XCTAssertEqual(HeuristicCommandParser.parse("go back in Safari").key, "command+[")
        XCTAssertEqual(HeuristicCommandParser.parse("clear the search field in Safari").intent, .setValue)
        XCTAssertEqual(HeuristicCommandParser.parse("play music").intent, .musicControl)
        XCTAssertEqual(HeuristicCommandParser.parse("play music").value, "play")
        XCTAssertEqual(HeuristicCommandParser.parse("pause Spotify").value, "pause")
        XCTAssertEqual(HeuristicCommandParser.parse("next song").value, "next")
        XCTAssertEqual(HeuristicCommandParser.parse("open address bar in Safari").key, "command+l")
        XCTAssertEqual(HeuristicCommandParser.parse("send message").key, "return")
        XCTAssertEqual(HeuristicCommandParser.parse("press backspace").key, "BackSpace")
        XCTAssertEqual(HeuristicCommandParser.parse("press left arrow").key, "left")
    }

    func testHeuristicParserExtractsActionDetails() {
        let type = HeuristicCommandParser.parse("type hello into the search field in Safari")
        XCTAssertEqual(type.text, "hello")
        XCTAssertEqual(type.elementPhrase, "search")
        XCTAssertEqual(type.targetPhrase, "Safari")

        let key = HeuristicCommandParser.parse("press command f in Safari")
        XCTAssertEqual(key.key, "command+f")
        XCTAssertEqual(key.targetPhrase, "Safari")

        let scroll = HeuristicCommandParser.parse("scroll down in selected window")
        XCTAssertEqual(scroll.direction, .down)

        let move = HeuristicCommandParser.parse("move Terminal to 100, 200")
        XCTAssertEqual(move.intent, .moveWindow)
        XCTAssertEqual(move.targetPhrase, "Terminal")
        XCTAssertEqual(move.numbers, [100, 200])

        let fetch = HeuristicCommandParser.parse("move it here")
        XCTAssertEqual(fetch.intent, .fetchWindow)
        XCTAssertEqual(fetch.targetPhrase, "it")

        let clear = HeuristicCommandParser.parse("clear the search field in Safari")
        XCTAssertEqual(clear.elementPhrase, "search")
        XCTAssertEqual(clear.targetPhrase, "Safari")
        XCTAssertEqual(clear.value, "")

        let search = HeuristicCommandParser.parse("search Safari for invoices")
        XCTAssertEqual(search.intent, .typeText)
        XCTAssertEqual(search.targetPhrase, "Safari")
        XCTAssertEqual(search.elementPhrase, "search")
        XCTAssertEqual(search.text, "invoices")
    }

    func testHeuristicParserBuildsMultiStepPlans() {
        let plan = HeuristicCommandParser.parsePlan("open Safari, click the address field, then type hello")

        XCTAssertEqual(plan.map(\.intent), [.openApp, .pressKey, .typeText])
        XCTAssertEqual(plan[0].targetPhrase, "Safari")
        XCTAssertEqual(plan[1].key, "command+l")
        XCTAssertNil(plan[1].targetPhrase)
        XCTAssertEqual(plan[2].text, "hello")
    }

    func testHeuristicParserBuildsStressTestPlans() {
        let notes = HeuristicCommandParser.parsePlan("open Notes then click the search field then type meeting notes")
        XCTAssertEqual(notes.map(\.intent), [.openApp, .click, .typeText])
        XCTAssertEqual(notes[0].targetPhrase, "Notes")
        XCTAssertEqual(notes[1].elementPhrase, "search")
        XCTAssertEqual(notes[2].text, "meeting notes")

        let spotify = HeuristicCommandParser.parsePlan("open Spotify then play music")
        XCTAssertEqual(spotify.map(\.intent), [.openApp, .musicControl])
        XCTAssertEqual(spotify[0].targetPhrase, "Spotify")
        XCTAssertEqual(spotify[1].value, "play")

        let terminal = HeuristicCommandParser.parsePlan("bring Terminal here then type echo hello")
        XCTAssertEqual(terminal.map(\.intent), [.fetchWindow, .typeText])
        XCTAssertEqual(terminal[0].targetPhrase, "Terminal")
        XCTAssertEqual(terminal[1].text, "echo hello")

        let safari = HeuristicCommandParser.parsePlan("open Safari then click the address bar then type openai.com then press return")
        XCTAssertEqual(safari.map(\.intent), [.openApp, .pressKey, .typeText, .pressKey])
        XCTAssertEqual(safari[1].key, "command+l")
        XCTAssertEqual(safari[2].text, "openai.com")
        XCTAssertEqual(safari[3].key, "return")
    }

    func testHeuristicParserBuildsFetchPlan() {
        let plan = HeuristicCommandParser.parsePlan("open Safari then fetch it")

        XCTAssertEqual(plan.map(\.intent), [.openApp, .fetchWindow])
        XCTAssertEqual(plan[0].targetPhrase, "Safari")
        XCTAssertEqual(plan[1].targetPhrase, "it")
    }

    func testHeuristicParserDoesNotSplitConjunctionsInsideTypedText() {
        let plan = HeuristicCommandParser.parsePlan("type peanut butter and jelly into Notes")

        XCTAssertEqual(plan.count, 1)
        XCTAssertEqual(plan[0].intent, .typeText)
        XCTAssertEqual(plan[0].text, "peanut butter and jelly")
        XCTAssertEqual(plan[0].targetPhrase, "Notes")
    }

    func testHeuristicParserExpandsFindIntoShortcutAndTyping() {
        let plan = HeuristicCommandParser.parsePlan("find invoices in Safari")

        XCTAssertEqual(plan.map(\.intent), [.pressKey, .typeText])
        XCTAssertEqual(plan[0].key, "command+f")
        XCTAssertEqual(plan[0].targetPhrase, "Safari")
        XCTAssertEqual(plan[1].text, "invoices")
        XCTAssertEqual(plan[1].targetPhrase, "Safari")
    }

    func testHeuristicParserHandlesSpeechLikeChainedShortcutAndSearch() {
        let plan = HeuristicCommandParser.parsePlan("open Safari and search for apple intelligence then refresh page")

        XCTAssertEqual(plan.map(\.intent), [.openApp, .typeText, .pressKey])
        XCTAssertEqual(plan[0].targetPhrase, "Safari")
        XCTAssertEqual(plan[1].text, "apple intelligence")
        XCTAssertEqual(plan[2].key, "command+r")
    }

    func testHeuristicParserBuildsCommonTaskMacros() {
        let web = HeuristicCommandParser.parsePlan("search the web for apple intelligence")
        XCTAssertEqual(web.map(\.intent), [.openApp, .pressKey, .typeText, .pressKey])
        XCTAssertEqual(web[0].targetPhrase, "Safari")
        XCTAssertEqual(web[1].key, "command+l")
        XCTAssertEqual(web[2].text, "apple intelligence")
        XCTAssertEqual(web[3].key, "return")

        let website = HeuristicCommandParser.parsePlan("go to openai.com")
        XCTAssertEqual(website.map(\.intent), [.openApp, .pressKey, .typeText, .pressKey])
        XCTAssertEqual(website[2].text, "openai.com")

        let openURL = HeuristicCommandParser.parsePlan("open openai.com")
        XCTAssertEqual(openURL.map(\.intent), [.openApp, .pressKey, .typeText, .pressKey])
        XCTAssertEqual(openURL[2].text, "openai.com")

        let youtube = HeuristicCommandParser.parsePlan("open youtube")
        XCTAssertEqual(youtube.map(\.intent), [.openApp, .pressKey, .typeText, .pressKey])
        XCTAssertEqual(youtube[2].text, "youtube.com")

        let youtubeSearch = HeuristicCommandParser.parsePlan("find youtube videos of dogs")
        XCTAssertEqual(youtubeSearch.map(\.intent), [.openApp, .pressKey, .typeText, .pressKey])
        XCTAssertEqual(youtubeSearch[2].text, "youtube.com/results?search_query=dogs")

        let youtubeChainedSearch = HeuristicCommandParser.parsePlan("open YouTube then search for videos of dogs")
        XCTAssertEqual(youtubeChainedSearch.map(\.intent), [.openApp, .pressKey, .typeText, .pressKey])
        XCTAssertEqual(youtubeChainedSearch[2].text, "youtube.com/results?search_query=dogs")

        let google = HeuristicCommandParser.parsePlan("google local weather")
        XCTAssertEqual(google.map(\.intent), [.openApp, .pressKey, .typeText, .pressKey])
        XCTAssertEqual(google[2].text, "local weather")

        let chromeSearch = HeuristicCommandParser.parsePlan("search the web for local weather in Chrome")
        XCTAssertEqual(chromeSearch[0].targetPhrase, "Google Chrome")
        XCTAssertEqual(chromeSearch[2].text, "local weather")

        let locationSearch = HeuristicCommandParser.parsePlan("search the web for restaurants in Tokyo")
        XCTAssertEqual(locationSearch[0].targetPhrase, "Safari")
        XCTAssertEqual(locationSearch[2].text, "restaurants in Tokyo")

        let music = HeuristicCommandParser.parse("play lofi on Spotify")
        XCTAssertEqual(music.intent, .musicControl)
        XCTAssertEqual(music.value, "playQuery")
        XCTAssertEqual(music.text, "lofi")
        XCTAssertEqual(music.targetPhrase, "Spotify")
    }

    func testHeuristicParserMarksReliablePlans() {
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("highlight Safari"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("open Spotify"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("switch to Terminal"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("click the search field in Notes"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("type hello into Terminal"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("press command f in Safari"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("scroll down in the selected window"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("bring Terminal here then type echo hello"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("open Safari then click the address bar then type openai.com then press return"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("find YouTube videos of dogs"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("open YouTube then search for dogs"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("can you open Safari for me?"))
        XCTAssertTrue(HeuristicCommandParser.isReliablePlan("minimize the visual studio code window"))

        XCTAssertFalse(HeuristicCommandParser.isReliablePlan("what do you see?"))
        XCTAssertFalse(HeuristicCommandParser.isReliablePlan("what is the difference between RAM and storage?"))
        XCTAssertFalse(HeuristicCommandParser.isReliablePlan("make this better"))
    }

    private func serviceReturning(steps: [AgentStepDTO], summary: String) -> AgentRouteService {
        let fakePlanner = FakeAgentPlanner(
            response: AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: summary,
                steps: steps,
                warnings: []
            )
        )
        return AgentRouteService(
            availabilityProvider: {
                AgentAvailability.response(
                    available: true,
                    unavailableReason: nil,
                    recovery: [],
                    defaultMode: .localMLX,
                    localModelEnabled: true,
                    localModelAvailable: true
                )
            },
            planner: fakePlanner,
            localModelPlanner: fakePlanner
        )
    }
}

private struct FakeAgentPlanner: AgentPlanning {
    let response: AgentRunResponse

    func run(request: AgentRunRequest) -> AgentRunResponse {
        response
    }
}

private final class CountingAgentPlanner: AgentPlanning {
    let response: AgentRunResponse
    private(set) var runCount = 0

    init(response: AgentRunResponse) {
        self.response = response
    }

    func run(request: AgentRunRequest) -> AgentRunResponse {
        runCount += 1
        return response
    }
}
