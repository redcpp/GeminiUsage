import AppKit
import Foundation
import ServiceManagement

@MainActor
public final class KeepAwakeManager: ObservableObject {
    @Published public private(set) var isKeepingAwake: Bool = false
    @Published public private(set) var launchAtLoginEnabled: Bool = false

    private var caffeinateProcess: Process?
    nonisolated(unsafe) private var terminationObserver: (any NSObjectProtocol)?

    public init() {
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.setKeepAwake(false)
            }
        }
        refreshLaunchAtLoginState()
    }

    deinit {
        if let observer = terminationObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public func toggleKeepAwake() {
        setKeepAwake(!isKeepingAwake)
    }

    public func setKeepAwake(_ enabled: Bool) {
        if enabled {
            if let existing = caffeinateProcess, existing.isRunning {
                isKeepingAwake = true
                return
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
            process.arguments = ["-di"]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let current = self.caffeinateProcess, !current.isRunning {
                        self.caffeinateProcess = nil
                        self.isKeepingAwake = false
                    }
                }
            }

            do {
                try process.run()
                caffeinateProcess = process
                isKeepingAwake = true
            } catch {
                caffeinateProcess = nil
                isKeepingAwake = false
            }
        } else {
            if let process = caffeinateProcess {
                if process.isRunning {
                    process.terminate()
                }
                caffeinateProcess = nil
            }
            isKeepingAwake = false
        }
    }

    public func refreshLaunchAtLoginState() {
        launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Gracefully ignore registration errors during unsigned development runs.
        }
        refreshLaunchAtLoginState()
    }
}
