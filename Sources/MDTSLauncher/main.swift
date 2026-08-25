import AppKit
import CoreServices
import Darwin
import Foundation

private let appIdentifier = "com.codex.MDTSLauncher"

final class MDTSInstance {
    let root: URL
    let port: Int
    let browserBundleID: String?
    let process: Process

    init(root: URL, port: Int, browserBundleID: String?, process: Process) {
        self.root = root
        self.port = port
        self.browserBundleID = browserBundleID
        self.process = process
    }

    var baseURL: URL {
        URL(string: "http://localhost:\(port)/")!
    }
}

final class MDTSController {
    private var instances: [String: MDTSInstance] = [:]
    private let queue = DispatchQueue(label: "MDTSLauncher.instances")

    func openMarkdownFile(_ fileURL: URL) {
        let file = fileURL.standardizedFileURL
        let root = servingRoot(for: file)
        guard let instance = instanceForRoot(root) else {
            return
        }
        let targetURL = browserURL(for: file, root: root, port: instance.port)

        DispatchQueue.global(qos: .userInitiated).async {
            guard self.waitUntilReady(instance) else {
                self.removeInstance(instance)
                DispatchQueue.main.async {
                    AlertPresenter.show(
                        "mdts did not start",
                        informativeText: "The Markdown server for \(root.path) did not become available. Check the mdts log in ~/Library/Application Support/MDTSLauncher."
                    )
                }
                return
            }
            DispatchQueue.main.async {
                BrowserOpener.open(targetURL, replacingTabMatching: instance.baseURL, browserBundleID: instance.browserBundleID)
            }
        }
    }

    func stopAll() {
        queue.sync {
            for instance in instances.values where instance.process.isRunning {
                instance.process.terminate()
            }
        }
    }

    private func instanceForRoot(_ root: URL) -> MDTSInstance? {
        let key = root.path
        return queue.sync {
            if let instance = instances[key], instance.process.isRunning {
                return instance
            }

            let port = PortPicker().pickPort()
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("MDTSLauncher", isDirectory: true)
            try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)

            let command = NpxCommand.resolve()
            let plan = MDTSCommandPlan(command: command, root: root, port: port, supportDirectory: support)
            let process = Process()
            process.executableURL = plan.executableURL
            process.arguments = plan.arguments
            process.currentDirectoryURL = plan.workingDirectory
            process.environment = plan.environment

            let logURL = support.appendingPathComponent("mdts-\(port).log")
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
            let log = FileHandle(forWritingAtPath: logURL.path)
            if let log {
                log.truncateFile(atOffset: 0)
                if let data = plan.logHeader.data(using: .utf8) {
                    log.write(data)
                }
                process.standardOutput = log
                process.standardError = log
            }

            do {
                try process.run()
            } catch {
                DispatchQueue.main.async {
                    AlertPresenter.show("Could not start mdts", informativeText: "The wrapper could not run `npx mdts`. Make sure Node.js and npx are installed and available in /opt/homebrew/bin or /usr/local/bin.")
                }
                return nil
            }

            let instance = MDTSInstance(
                root: root,
                port: port,
                browserBundleID: BrowserOpener.defaultHTTPBrowserBundleID(),
                process: process
            )
            instances[key] = instance
            return instance
        }
    }

    private func removeInstance(_ instance: MDTSInstance) {
        queue.sync {
            if instances[instance.root.path]?.port == instance.port {
                instances.removeValue(forKey: instance.root.path)
            }
        }
    }

    private func waitUntilReady(_ instance: MDTSInstance) -> Bool {
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            if !instance.process.isRunning {
                return false
            }

            var request = URLRequest(url: instance.baseURL)
            request.timeoutInterval = 0.5

            let semaphore = DispatchSemaphore(value: 0)
            var isReady = false
            URLSession.shared.dataTask(with: request) { _, response, _ in
                if let http = response as? HTTPURLResponse, (200..<500).contains(http.statusCode) {
                    isReady = true
                }
                semaphore.signal()
            }.resume()
            _ = semaphore.wait(timeout: .now() + 0.75)

            if isReady {
                return instance.process.isRunning
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return false
    }

    private func servingRoot(for file: URL) -> URL {
        RootResolver(
            currentDirectory: URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
            gitRootProvider: Git.root(containing:)
        ).servingRoot(for: file)
    }

    private func browserURL(for file: URL, root: URL, port: Int) -> URL {
        BrowserURLBuilder.url(for: file, root: root, port: port)
    }
}

enum Git {
    static func root(containing directory: URL) -> URL? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", directory.path, "rev-parse", "--show-toplevel"]

        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        guard process.terminationStatus == 0 else {
            return nil
        }

        let data = output.fileHandleForReading.readDataToEndOfFile()
        guard let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !path.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: path).standardizedFileURL
    }
}

enum BrowserOpener {
    static func defaultHTTPBrowserBundleID() -> String? {
        guard let url = URL(string: "http://localhost/"),
              let applicationURL = NSWorkspace.shared.urlForApplication(toOpen: url),
              let bundle = Bundle(url: applicationURL) else {
            return nil
        }
        return bundle.bundleIdentifier
    }

    static func open(_ target: URL, replacingTabMatching base: URL, browserBundleID: String?) {
        guard let browserBundleID else {
            NSWorkspace.shared.open(target)
            return
        }

        switch browserBundleID {
        case "com.apple.Safari":
            runSafariScript(target: target, base: base)
        case "com.google.Chrome",
             "com.google.Chrome.canary",
             "com.microsoft.edgemac",
             "com.brave.Browser",
             "com.vivaldi.Vivaldi",
             "company.thebrowser.Browser":
            runChromiumScript(target: target, base: base, browserBundleID: browserBundleID)
        default:
            NSWorkspace.shared.open(target)
        }
    }

    private static func runSafariScript(target: URL, base: URL) {
        let script = """
        tell application id "com.apple.Safari"
            repeat with w in windows
                repeat with d in documents of w
                    if URL of d starts with "\(base.absoluteString)" then
                        set URL of d to "about:blank"
                        delay 0.1
                        set URL of d to "\(target.absoluteString)"
                        set index of w to 1
                        activate
                        return
                    end if
                end repeat
            end repeat
            open location "\(target.absoluteString)"
            activate
        end tell
        """
        runAppleScript(script, fallback: target)
    }

    private static func runChromiumScript(target: URL, base: URL, browserBundleID: String) {
        let script = """
        tell application id "\(browserBundleID)"
            repeat with w in windows
                set tabIndex to 0
                repeat with t in tabs of w
                    set tabIndex to tabIndex + 1
                    if URL of t starts with "\(base.absoluteString)" then
                        set URL of t to "\(target.absoluteString)"
                        set active tab index of w to tabIndex
                        delay 0.1
                        reload t
                        set index of w to 1
                        activate
                        return
                    end if
                end repeat
            end repeat
            if (count of windows) = 0 then
                make new window
            end if
            set URL of active tab of front window to "\(target.absoluteString)"
            activate
        end tell
        """
        runAppleScript(script, fallback: target)
    }

    private static func runAppleScript(_ source: String, fallback: URL) {
        var error: NSDictionary?
        if let script = NSAppleScript(source: source) {
            script.executeAndReturnError(&error)
        }
        if error != nil {
            NSWorkspace.shared.open(fallback)
        }
    }
}

enum DefaultAppRegistrar {
    static func register() {
        guard let bundleID = Bundle.main.bundleIdentifier else {
            return
        }

        let identifiers = [
            "public.markdown",
            "net.daringfireball.markdown"
        ]

        for identifier in identifiers {
            LSSetDefaultRoleHandlerForContentType(identifier as CFString, .all, bundleID as CFString)
        }
    }
}

enum AlertPresenter {
    static func show(_ messageText: String, informativeText: String) {
        let alert = NSAlert()
        alert.messageText = messageText
        alert.informativeText = informativeText
        alert.alertStyle = .warning
        alert.runModal()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = MDTSController()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        DefaultAppRegistrar.register()
        installMenuBarItem()

        let paths = CommandLine.arguments.dropFirst().map(URL.init(fileURLWithPath:))
        paths.filter { $0.pathExtension.lowercased().hasPrefix("md") }.forEach(controller.openMarkdownFile)
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        controller.openMarkdownFile(URL(fileURLWithPath: filename))
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.filter { $0.isFileURL }.forEach(controller.openMarkdownFile)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        controller.stopAll()
        return .terminateNow
    }

    private func installMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "mdts"

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Quit MDTS Launcher", action: #selector(quit), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
