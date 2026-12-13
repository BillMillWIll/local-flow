import Foundation

/// The CLI tools write their transcript to a file, so stdout is disposable.
/// Drain stderr while the child is running: waiting first deadlocks when
/// either pipe fills up during a long dictation.
public enum LocalProcess {
    public struct Result: Sendable {
        public let status: Int32
        public let uncaughtSignal: Bool
        public let standardError: String
        /// The tool did not finish within the time limit and was stopped.
        public let timedOut: Bool
    }

    public static func run(_ executable: URL, arguments: [String], timeout: TimeInterval? = nil) throws -> Result {
        let errors = Pipe()
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment
        // A tool that asks a question (CrispASR offers model downloads) must
        // read end-of-file instead of waiting for an answer nobody can give.
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        try process.run()

        // A hung tool would otherwise block every later dictation until the
        // app is restarted.
        let watchdog = Watchdog(processIdentifier: process.processIdentifier)
        if let timeout {
            watchdog.arm(after: timeout)
        }
        let diagnostic = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.disarm()
        return Result(status: process.terminationStatus,
                      uncaughtSignal: process.terminationReason == .uncaughtSignal,
                      standardError: String(decoding: diagnostic, as: UTF8.self),
                      timedOut: watchdog.fired)
    }

    private final class Watchdog: @unchecked Sendable {
        private let processIdentifier: pid_t
        private let lock = NSLock()
        private var isArmed = true
        private var didFire = false

        init(processIdentifier: pid_t) {
            self.processIdentifier = processIdentifier
        }

        var fired: Bool {
            lock.withLock { didFire }
        }

        func arm(after timeout: TimeInterval) {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) { [self] in
                guard lock.withLock({ () -> Bool in
                    guard isArmed else { return false }
                    didFire = true
                    return true
                }) else { return }
                kill(processIdentifier, SIGTERM)
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) { [self] in
                    if lock.withLock({ isArmed }) {
                        kill(processIdentifier, SIGKILL)
                    }
                }
            }
        }

        func disarm() {
            lock.withLock { isArmed = false }
        }
    }
}

/// How long a recognition may take before it counts as hung: generous for
/// slow Macs and the one-time GPU preparation after an update.
public enum RecognitionTimeout {
    public static func seconds(forAudioBytes bytes: Int64) -> TimeInterval {
        // 16 kHz mono 16-bit WAV: 32 000 bytes per second after the header.
        let audioSeconds = Double(max(0, bytes - 44)) / 32_000
        return 120 + 3 * audioSeconds
    }
}
