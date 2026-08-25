import Foundation
import XCTest

@testable import MDTSLauncherCore

final class RootResolutionTests: XCTestCase {
    func testUsesGitRootWhenFileIsInsideGitRepository() {
        let file = URL(fileURLWithPath: "/Users/me/project/docs/guide.md")
        let cwd = URL(fileURLWithPath: "/Users/me")
        let resolver = RootResolver(
            currentDirectory: cwd,
            gitRootProvider: { directory in
                XCTAssertEqual(directory.path, "/Users/me/project/docs")
                return URL(fileURLWithPath: "/Users/me/project")
            }
        )

        XCTAssertEqual(resolver.servingRoot(for: file).path, "/Users/me/project")
    }

    func testFallsBackToCwdWhenCwdContainsTheFile() {
        let file = URL(fileURLWithPath: "/Users/me/notes/sub/entry.md")
        let resolver = RootResolver(
            currentDirectory: URL(fileURLWithPath: "/Users/me/notes"),
            gitRootProvider: { _ in nil }
        )

        XCTAssertEqual(resolver.servingRoot(for: file).path, "/Users/me/notes")
    }

    func testFallsBackToFileParentWhenCwdDoesNotContainFile() {
        let file = URL(fileURLWithPath: "/Users/me/Downloads/entry.md")
        let resolver = RootResolver(
            currentDirectory: URL(fileURLWithPath: "/Users/me/notes"),
            gitRootProvider: { _ in nil }
        )

        XCTAssertEqual(resolver.servingRoot(for: file).path, "/Users/me/Downloads")
    }
}

final class BrowserURLTests: XCTestCase {
    func testBuildsRootRelativeURL() {
        let root = URL(fileURLWithPath: "/Users/me/project")
        let file = URL(fileURLWithPath: "/Users/me/project/docs/a file.md")

        XCTAssertEqual(
            BrowserURLBuilder.url(for: file, root: root, port: 8522).absoluteString,
            "http://localhost:8522/docs/a%20file.md"
        )
    }
}

final class CommandPlanTests: XCTestCase {
    func testBuildsNpxCommandPlan() {
        let command = NpxCommand(
            executableURL: URL(fileURLWithPath: "/opt/homebrew/bin/npx"),
            argumentsPrefix: [],
            displayName: "/opt/homebrew/bin/npx"
        )
        let support = URL(fileURLWithPath: "/Users/me/Library/Application Support/MDTSLauncher")
        let root = URL(fileURLWithPath: "/Users/me/project")

        let plan = MDTSCommandPlan(command: command, root: root, port: 8522, supportDirectory: support)

        XCTAssertEqual(plan.executableURL.path, "/opt/homebrew/bin/npx")
        XCTAssertEqual(plan.arguments, ["--yes", "mdts", "/Users/me/project", "--port", "8522", "--no-open"])
        XCTAssertEqual(plan.workingDirectory.path, support.path)
        XCTAssertEqual(plan.environment["NPM_CONFIG_YES"], "true")
        XCTAssertTrue(plan.logHeader.contains("root: /Users/me/project"))
        XCTAssertTrue(plan.logHeader.contains("port: 8522"))
    }
}

final class PortPickingTests: XCTestCase {
    func testSkipsOccupiedPreferredPorts() {
        let picker = PortPicker(isAvailable: { port in port == 8523 })

        XCTAssertEqual(picker.pickPort(), 8523)
    }
}
