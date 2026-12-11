import Foundation

struct RuntimeBootState {
    let baseURL: URL
    let lanURL: URL?
    let allowsLANAccess: Bool
    let startedAt: Date
    let manifestPath: String
}

final class RuntimeBootstrap: @unchecked Sendable {
    static let shared = RuntimeBootstrap()

    private let server: LoopbackServer

    init(server: LoopbackServer = LoopbackServer()) {
        self.server = server
    }

    func start() async throws -> RuntimeBootState {
        let endpoint = try await server.start()
        return try makeBootState(endpoint: endpoint)
    }

    func setLANAccessAllowed(_ allowed: Bool) async throws -> RuntimeBootState {
        let endpoint = try await server.setLANAccessAllowed(allowed)
        return try makeBootState(endpoint: endpoint)
    }

    private func makeBootState(endpoint: RuntimeEndpointState) throws -> RuntimeBootState {
        let manifestURL = try writeManifest(baseURL: endpoint.baseURL, startedAt: endpoint.startedAt)
        return RuntimeBootState(
            baseURL: endpoint.baseURL,
            lanURL: endpoint.lanURL,
            allowsLANAccess: endpoint.allowsLANAccess,
            startedAt: endpoint.startedAt,
            manifestPath: manifestURL.path
        )
    }

    private func writeManifest(baseURL: URL, startedAt: Date) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(AppBranding.tempDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let manifestURL = directory.appendingPathComponent("runtime-manifest.json")
        let permissions = RuntimePermissionsSnapshot.current().dto
        let instructions = RuntimePermissionInstructions.make(permissions: permissions, baseURL: baseURL)
        let manifest = RuntimeManifestDTO(
            contractVersion: ContractVersion.current,
            baseURL: baseURL.absoluteString,
            startedAt: Time.iso8601String(from: startedAt),
            permissions: permissions,
            instructions: instructions,
            guide: APIDocumentation.guide,
            routes: RouteRegistry.bootstrapRouteDescriptors(baseURL: baseURL)
        )
        try JSONSupport.encoder.encode(manifest).write(to: manifestURL, options: .atomic)
        return manifestURL
    }
}
