import Darwin
import Foundation

public struct RootResolver {
    public typealias GitRootProvider = (URL) -> URL?

    private let currentDirectory: URL
    private let gitRootProvider: GitRootProvider

    public init(currentDirectory: URL, gitRootProvider: @escaping GitRootProvider) {
        self.currentDirectory = currentDirectory.standardizedFileURL
        self.gitRootProvider = gitRootProvider
    }

    public func servingRoot(for file: URL) -> URL {
        let standardizedFile = file.standardizedFileURL
        let directory = standardizedFile.deletingLastPathComponent()
        if let gitRoot = gitRootProvider(directory) {
            return gitRoot.standardizedFileURL
        }

        if standardizedFile.path.hasPrefix(currentDirectory.path + "/"), currentDirectory.path != "/" {
            return currentDirectory
        }

        return directory
    }
}

public enum BrowserURLBuilder {
    public static func url(for file: URL, root: URL, port: Int) -> URL {
        let standardizedFile = file.standardizedFileURL
        let standardizedRoot = root.standardizedFileURL
        let relative = standardizedFile.path
            .dropFirst(standardizedRoot.path.count)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let encodedPath = relative
            .split(separator: "/", omittingEmptySubsequences: false)
            .map { component in
                String(component).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String(component)
            }
            .joined(separator: "/")
        return URL(string: "http://localhost:\(port)/\(encodedPath)")!
    }
}

public struct NpxCommand: Equatable {
    public let executableURL: URL
    public let argumentsPrefix: [String]
    public let displayName: String

    public init(executableURL: URL, argumentsPrefix: [String], displayName: String) {
        self.executableURL = executableURL
        self.argumentsPrefix = argumentsPrefix
        self.displayName = displayName
    }

    public static let defaultPath = [
        "/opt/homebrew/bin",
        "/opt/homebrew/sbin",
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
        "/usr/sbin",
        "/sbin",
        "\(NSHomeDirectory())/.local/bin",
        "\(NSHomeDirectory())/.bun/bin",
        "\(NSHomeDirectory())/Library/pnpm",
        "\(NSHomeDirectory())/Library/pnpm/bin"
    ].joined(separator: ":")

    public static func resolve(fileManager: FileManager = .default) -> NpxCommand {
        let candidates = [
            "/opt/homebrew/bin/npx",
            "/usr/local/bin/npx",
            "\(NSHomeDirectory())/.local/bin/npx"
        ]

        for candidate in candidates where fileManager.isExecutableFile(atPath: candidate) {
            return NpxCommand(
                executableURL: URL(fileURLWithPath: candidate),
                argumentsPrefix: [],
                displayName: candidate
            )
        }

        return NpxCommand(
            executableURL: URL(fileURLWithPath: "/usr/bin/env"),
            argumentsPrefix: ["npx"],
            displayName: "npx"
        )
    }
}

public struct MDTSCommandPlan {
    public let executableURL: URL
    public let arguments: [String]
    public let workingDirectory: URL
    public let environment: [String: String]
    public let logHeader: String

    public init(
        command: NpxCommand,
        root: URL,
        port: Int,
        supportDirectory: URL,
        inheritedEnvironment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        executableURL = command.executableURL
        arguments = command.argumentsPrefix + ["--yes", "mdts", root.path, "--port", "\(port)", "--no-open"]
        workingDirectory = supportDirectory

        var mergedEnvironment = inheritedEnvironment
        mergedEnvironment["PATH"] = NpxCommand.defaultPath
        mergedEnvironment["NPM_CONFIG_YES"] = "true"
        mergedEnvironment["NPM_CONFIG_AUDIT"] = "false"
        mergedEnvironment["NPM_CONFIG_FUND"] = "false"
        environment = mergedEnvironment

        logHeader = """
        MDTS Launcher
        root: \(root.path)
        port: \(port)
        command: \(command.displayName) --yes mdts \(root.path) --port \(port) --no-open
        working-directory: \(supportDirectory.path)
        path: \(NpxCommand.defaultPath)

        """
    }
}

public struct PortPicker {
    private let isAvailable: (Int) -> Bool

    public init(isAvailable: @escaping (Int) -> Bool = SystemPortAvailability.isAvailable) {
        self.isAvailable = isAvailable
    }

    public func pickPort() -> Int {
        for port in 8521...8599 where isAvailable(port) {
            return port
        }

        for _ in 0..<200 {
            let port = Int.random(in: 8600...65500)
            if isAvailable(port) {
                return port
            }
        }

        return 8521
    }
}

public enum SystemPortAvailability {
    public static func isAvailable(_ port: Int) -> Bool {
        canBindIPv4(port) && canBindIPv6(port)
    }

    private static func canBindIPv4(_ port: Int) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else {
            return false
        }
        defer { close(fd) }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(port).bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_ANY.bigEndian)

        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                bind(fd, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }

    private static func canBindIPv6(_ port: Int) -> Bool {
        let fd = socket(AF_INET6, SOCK_STREAM, 0)
        guard fd >= 0 else {
            return false
        }
        defer { close(fd) }

        var address = sockaddr_in6()
        address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        address.sin6_family = sa_family_t(AF_INET6)
        address.sin6_port = in_port_t(port).bigEndian
        address.sin6_addr = in6addr_any

        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                bind(fd, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in6>.size)) == 0
            }
        }
    }
}
