// HTTP implementation of BackendClient, speaking to the Python backend's
// localhost IPC server (`lucidos serve`, default http://127.0.0.1:4517).
// Wire contract: docs/LOCAL_BACKEND_IPC.md.
//
// Localhost-only by design; never point this at a remote host
// (docs/SAFETY_MODEL.md).
//
// REQUIRES LOCAL MAC/XCODE VERIFICATION.

import Foundation

enum BackendError: LocalizedError {
    case offline(underlying: String)
    case badResponse(status: Int)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .offline(let underlying):
            return "Backend offline (\(underlying))"
        case .badResponse(let status):
            return "Backend returned HTTP \(status)"
        case .decoding(let detail):
            return "Bad backend payload: \(detail)"
        }
    }
}

final class HTTPBackendClient: BackendClient {
    private let baseURL: URL
    private let session: URLSession

    init(baseURL: URL) {
        self.baseURL = baseURL
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        self.session = URLSession(configuration: config)
    }

    // MARK: - BackendClient

    func sendCommand(text: String, note: NoteSource?) async throws -> CommandOutcome {
        var body: [String: String] = ["text": text]
        if let note {
            body["selection"] = note.selection
            if let app = note.sourceApp { body["source_app"] = app }
        }
        let response: CommandResponseDTO = try await post(
            path: "/command", body: body
        )

        // Server-side pending action: carry the REAL pending id — /confirm
        // and /cancel resolve by it.
        let pendingAction = response.pending_action.map { dto in
            SuggestedAction(
                id: dto.id,
                toolName: dto.tool,
                summary: response.message,
                argumentsDescription: Self.describe(arguments: dto.arguments),
                sideEffects: dto.side_effects,
                requiresConfirmation: true
            )
        }

        let executedResult = response.result.map { dto in
            ActionResult(
                actionSummary: response.message,
                succeeded: dto.ok,
                detail: dto.detail
            )
        }

        // If a layout-affecting tool executed (set_layout, apply_custom_layout,
        // or apply_profile), the authoritative resulting layout is in the
        // response's active_layout — the signal for desktop control.
        let layoutTools: Set<String> = [
            "set_layout", "apply_custom_layout", "apply_profile",
        ]
        var executedLayoutPreset: String? = nil
        if response.executed == true, let tool = response.result?.tool,
           layoutTools.contains(tool) {
            executedLayoutPreset = response.active_layout
                ?? response.actions.first?.arguments["preset"]?.description
        }

        // Informational/e.g. future multi-option responses: surface any
        // non-pending actions as plain suggestions (none in V1 stub router).
        let suggestions: [SuggestedAction] =
            (pendingAction != nil || executedResult != nil)
            ? []
            : response.actions.enumerated().map { index, action in
                SuggestedAction(
                    id: "\(response.command_id)#\(index)",
                    toolName: action.tool,
                    summary: response.message,
                    argumentsDescription: Self.describe(arguments: action.arguments),
                    sideEffects: action.side_effects,
                    requiresConfirmation: action.requires_confirmation
                )
            }

        return CommandOutcome(
            message: response.message,
            suggestions: suggestions,
            pendingAction: pendingAction,
            executedResult: executedResult,
            executedLayoutPreset: executedLayoutPreset,
            activeProfile: response.active_profile,
            readabilityDensity: response.readability_density,
            notePreview: response.preview
        )
    }

    func listProfiles() async throws -> [ProfileSummary] {
        let response: ProfilesResponseDTO = try await get(path: "/profiles")
        return response.profiles
    }

    func applyProfile(id: String) async throws -> CommandOutcome {
        let dto: ProfileApplyResponseDTO = try await post(
            path: "/profile", body: ["id": id]
        )
        let result = ActionResult(
            actionSummary: dto.message,
            succeeded: dto.ok,
            detail: dto.message
        )
        return CommandOutcome(
            message: dto.message,
            suggestions: [],
            pendingAction: nil,
            executedResult: result,
            executedLayoutPreset: dto.executed ? dto.active_layout : nil,
            activeProfile: dto.active_profile,
            readabilityDensity: dto.readability_density
        )
    }

    private static func describe(arguments: [String: JSONValue]) -> String {
        arguments
            .map { "\($0.key): \($0.value.description)" }
            .sorted()
            .joined(separator: ", ")
    }

    func listLayouts() async throws -> [LayoutSummary] {
        let response: LayoutsResponseDTO = try await get(path: "/layouts")
        return response.layouts.map {
            LayoutSummary(name: $0.name, description: $0.description)
        }
    }

    func listTools() async throws -> [ToolSummary] {
        let response: ToolsResponseDTO = try await get(path: "/tools")
        return response.tools.map {
            ToolSummary(
                name: $0.name,
                description: $0.description,
                requiresConfirmation: $0.requires_confirmation,
                sideEffects: $0.side_effects
            )
        }
    }

    func getStatus() async throws -> BackendStatus {
        let dto: StatusResponseDTO = try await get(path: "/status")
        let pendingAction = dto.pending_action.map { pending in
            SuggestedAction(
                id: pending.id,
                toolName: pending.tool,
                summary: "Pending: \(pending.tool)",
                argumentsDescription: Self.describe(arguments: pending.arguments),
                sideEffects: pending.side_effects,
                requiresConfirmation: true
            )
        }
        return BackendStatus(
            modelStatus: ModelStatus(
                providerName: dto.active_provider,
                modelName: dto.active_model,
                isAvailable: true  // reachable server == available stub
            ),
            activeLayout: dto.active_layout,
            usage: UsageStatus(
                requestsThisSession: dto.usage.used,
                promptTokens: 0,
                completionTokens: 0,
                lastError: nil
            ),
            pendingAction: pendingAction,
            activeProfile: dto.active_profile,
            readabilityDensity: dto.readability_density,
            routerDescription: dto.router?.description,
            notes: dto.notes
        )
    }

    func confirmAction(id: String) async throws -> ActionResult {
        // The overlay's SuggestedAction ids are "<command_id>#<index>";
        // the backend stub echoes whatever id it is given.
        let dto: ConfirmResponseDTO = try await post(
            path: "/confirm", body: ["id": id]
        )
        return ActionResult(
            actionSummary: dto.id,
            succeeded: dto.ok,
            detail: dto.detail
        )
    }

    func cancelAction(id: String) async throws {
        let _: ConfirmResponseDTO = try await post(
            path: "/cancel", body: ["id": id]
        )
    }

    // MARK: - Transport

    private func get<T: Decodable>(path: String) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "GET"
        return try await run(request)
    }

    private func post<T: Decodable>(
        path: String, body: [String: String]
    ) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await run(request)
    }

    private func run<T: Decodable>(_ request: URLRequest) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw BackendError.offline(underlying: error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw BackendError.offline(underlying: "no HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw BackendError.badResponse(status: http.statusCode)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw BackendError.decoding(String(describing: error))
        }
    }
}

// MARK: - Wire DTOs (snake_case matches the Python server verbatim)

private struct CommandResponseDTO: Decodable {
    struct ActionDTO: Decodable {
        var tool: String
        var arguments: [String: JSONValue]
        var requires_confirmation: Bool
        var side_effects: [String]
    }

    var ok: Bool
    var command_id: String
    var message: String
    var actions: [ActionDTO]
    var requires_confirmation: Bool
    // Executor sprint (optional so older servers still decode):
    var executed: Bool?
    var result: ExecutionResultDTO?
    var pending_action: PendingActionDTO?
    // Profiles sprint (optional):
    var active_layout: String?
    var active_profile: String?
    var readability_density: ReadabilityDensity?
    // Notes sprint (optional):
    var preview: NotePreview?
}

private struct ProfilesResponseDTO: Decodable {
    var profiles: [ProfileSummary]
}

private struct ProfileApplyResponseDTO: Decodable {
    var ok: Bool
    var message: String
    var executed: Bool
    var active_profile: String?
    var active_layout: String?
    var readability_density: ReadabilityDensity?
}

struct PendingActionDTO: Decodable {
    var id: String
    var tool: String
    var arguments: [String: JSONValue]
    var side_effects: [String]
}

struct ExecutionResultDTO: Decodable {
    var ok: Bool
    var executed: Bool
    var tool: String
    var detail: String
}

private struct LayoutsResponseDTO: Decodable {
    struct LayoutDTO: Decodable {
        var name: String
        var description: String
    }

    var layouts: [LayoutDTO]
}

private struct ToolsResponseDTO: Decodable {
    struct ToolDTO: Decodable {
        var name: String
        var description: String
        var requires_confirmation: Bool
        var side_effects: [String]
    }

    var tools: [ToolDTO]
}

private struct StatusResponseDTO: Decodable {
    struct UsageDTO: Decodable {
        var kind: String
        var used: Int
        var limit: Int?
    }

    var active_model: String
    var active_provider: String
    var active_layout: String
    var current_machine: String
    var usage: UsageDTO
    // Executor sprint (optional for compatibility):
    var last_command: String?
    var pending_action: PendingActionDTO?
    // Profiles sprint (optional):
    var active_profile: String?
    var readability_density: ReadabilityDensity?
    // LLM router sprint (optional):
    var router: RouterStatusDTO?
    // Notes sprint (optional):
    var notes: NotesStatus?
}

struct RouterStatusDTO: Decodable, Equatable {
    var mode: String                 // "stub" | "llm"
    var provider: String?
    var model: String?
    var availability: String         // available/offline/unknown/n/a
    var detail: String?

    /// One dashboard-friendly line, e.g. "llm · ollama · llama3 (offline)".
    var description: String {
        if mode == "stub" || provider == nil {
            return "stub"
        }
        let parts = [mode, provider, model].compactMap { $0 }
        return parts.joined(separator: " · ") + " (\(availability))"
    }
}

private struct ConfirmResponseDTO: Decodable {
    var ok: Bool
    var id: String
    var executed: Bool
    var detail: String
}

/// Minimal JSON scalar wrapper so command arguments of any type decode
/// without a full JSON library.
enum JSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else {
            // Nested arrays/objects are not expected in V1 arguments;
            // represent them opaquely rather than failing the whole decode.
            self = .string("(complex value)")
        }
    }

    var description: String {
        switch self {
        case .string(let value): return value
        case .number(let value):
            return value == value.rounded()
                ? String(Int(value)) : String(value)
        case .bool(let value): return String(value)
        case .null: return "null"
        }
    }
}
