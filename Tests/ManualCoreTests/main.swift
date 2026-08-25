import Foundation

struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) throws {
    if actual != expected {
        throw TestFailure(description: "\(message): expected \(expected), got \(actual)")
    }
}

func expect(_ condition: Bool, _ message: String) throws {
    if !condition {
        throw TestFailure(description: message)
    }
}

func testUsesGitRootWhenFileIsInsideGitRepository() throws {
    let file = URL(fileURLWithPath: "/Users/me/project/docs/guide.md")
    let resolver = RootResolver(
        currentDirectory: URL(fileURLWithPath: "/Users/me"),
        gitRootProvider: { directory in
            try? expectEqual(directory.path, "/Users/me/project/docs", "git provider receives the file parent")
            return URL(fileURLWithPath: "/Users/me/project")
        }
    )

    try expectEqual(resolver.servingRoot(for: file).path, "/Users/me/project", "uses git root")
}

func testFallsBackToCwdWhenCwdContainsTheFile() throws {
    let file = URL(fileURLWithPath: "/Users/me/notes/sub/entry.md")
    let resolver = RootResolver(
        currentDirectory: URL(fileURLWithPath: "/Users/me/notes"),
        gitRootProvider: { _ in nil }
    )

    try expectEqual(resolver.servingRoot(for: file).path, "/Users/me/notes", "uses cwd root")
}

func testFallsBackToFileParentWhenCwdDoesNotContainFile() throws {
    let file = URL(fileURLWithPath: "/Users/me/Downloads/entry.md")
    let resolver = RootResolver(
        currentDirectory: URL(fileURLWithPath: "/Users/me/notes"),
        gitRootProvider: { _ in nil }
    )

    try expectEqual(resolver.servingRoot(for: file).path, "/Users/me/Downloads", "uses file parent root")
}

func testBuildsRootRelativeURL() throws {
    let root = URL(fileURLWithPath: "/Users/me/project")
    let file = URL(fileURLWithPath: "/Users/me/project/docs/a file.md")

    try expectEqual(
        BrowserURLBuilder.url(for: file, root: root, port: 8522).absoluteString,
        "http://localhost:8522/docs/a%20file.md",
        "builds encoded mdts URL"
    )
}

func testBuildsNpxCommandPlan() throws {
    let command = NpxCommand(
        executableURL: URL(fileURLWithPath: "/opt/homebrew/bin/npx"),
        argumentsPrefix: [],
        displayName: "/opt/homebrew/bin/npx"
    )
    let support = URL(fileURLWithPath: "/Users/me/Library/Application Support/MDTSLauncher")
    let root = URL(fileURLWithPath: "/Users/me/project")
    let plan = MDTSCommandPlan(command: command, root: root, port: 8522, supportDirectory: support)

    try expectEqual(plan.executableURL.path, "/opt/homebrew/bin/npx", "uses resolved npx executable")
    try expectEqual(plan.arguments, ["--yes", "mdts", "/Users/me/project", "--port", "8522", "--no-open"], "builds mdts arguments")
    try expectEqual(plan.workingDirectory.path, support.path, "uses neutral working directory")
    try expectEqual(plan.environment["NPM_CONFIG_YES"], "true", "sets npm yes")
    try expect(plan.logHeader.contains("root: /Users/me/project"), "logs root")
    try expect(plan.logHeader.contains("port: 8522"), "logs port")
}

func testSkipsOccupiedPreferredPorts() throws {
    let picker = PortPicker(isAvailable: { port in port == 8523 })

    try expectEqual(picker.pickPort(), 8523, "skips unavailable preferred ports")
}

let tests: [(String, () throws -> Void)] = [
    ("uses git root when file is inside git repository", testUsesGitRootWhenFileIsInsideGitRepository),
    ("falls back to cwd when cwd contains the file", testFallsBackToCwdWhenCwdContainsTheFile),
    ("falls back to file parent when cwd does not contain the file", testFallsBackToFileParentWhenCwdDoesNotContainFile),
    ("builds root-relative URL", testBuildsRootRelativeURL),
    ("builds npx command plan", testBuildsNpxCommandPlan),
    ("skips occupied preferred ports", testSkipsOccupiedPreferredPorts)
]

do {
    for (name, test) in tests {
        try test()
        print("PASS \(name)")
    }
    print("PASS \(tests.count) tests")
} catch {
    print("FAIL \(error)")
    exit(1)
}
