// Keeps the last crash for the report page, the twin of `keepCrashes` of the Android app. Nothing is ever sent by itself.
// The handler below only sees Objective-C exceptions. Swift traps (a force unwrap, an index out of range) and bad
// memory only reach MetricKit, which delivers them on a later launch.
import Foundation
import MetricKit

// A C function pointer captures nothing.
private var crashDir = URL.applicationSupportDirectory
private var before: (@convention(c) (NSException) -> Void)?

final class CrashLog: NSObject, MXMetricManagerSubscriber {
    static let shared = CrashLog()
    private var found: @MainActor () -> Void = {}

    /// `found` = a crash of an earlier run has arrived from MetricKit.
    func keep(found: @escaping @MainActor () -> Void) {
        self.found = found
        before = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { e in
            keepCrash(crashDir, crashTrace(e.name.rawValue, e.callStackSymbols))
            before?(e)
        }
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard let crash = payloads.flatMap({ $0.crashDiagnostics ?? [] }).last else { return }
        // The handler's trace of the same crash names the functions: it stays.
        guard lastCrash(crashDir) == nil else { return }
        let trace = metricTrace(crash.exceptionType?.intValue, crash.exceptionCode?.intValue, crash.signal?.intValue,
                                crash.callStackTree.jsonRepresentation())
        keepCrash(crashDir, trace, version: crash.applicationVersion)
        let found = found
        Task { @MainActor in found() }
    }
}
