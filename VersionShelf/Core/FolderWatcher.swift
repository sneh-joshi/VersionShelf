import Foundation
import CoreServices

/// Wraps the FSEvents C API to watch a set of directories and call back on changes.
final class FolderWatcher {

    typealias EventHandler = (_ changedURLs: [URL]) -> Void

    private var streamRef: FSEventStreamRef?
    private var paths: [String] = []
    let handler: EventHandler
    private let queue = DispatchQueue(label: "sh.versionshelf.fsevents", qos: .utility)

    init(handler: @escaping EventHandler) {
        self.handler = handler
    }

    deinit { stop() }

    // MARK: - Start / Stop

    func start(watching paths: [String]) {
        stop()
        guard !paths.isEmpty else { return }
        self.paths = paths

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let flags = UInt32(kFSEventStreamCreateFlagUseCFTypes |
                          kFSEventStreamCreateFlagFileEvents |
                          kFSEventStreamCreateFlagNoDefer)
        let latency: CFTimeInterval = 1.0

        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            fsEventsCallback,
            &context,
            paths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency,
            flags
        ) else { return }

        streamRef = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
    }

    func stop() {
        guard let stream = streamRef else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        streamRef = nil
    }

    func restart(watching paths: [String]) {
        start(watching: paths)
    }
}

// MARK: - C Callback (must be a free function)

private let fsEventsCallback: FSEventStreamCallback = { _, clientCallBackInfo, numEvents, eventPaths, _, _ in
    guard let info = clientCallBackInfo else { return }
    let watcher = Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue()

    guard let paths = unsafeBitCast(eventPaths, to: NSArray.self) as? [String] else { return }
    let urls = paths.prefix(numEvents).map { URL(fileURLWithPath: $0) }
    watcher.handler(urls)
}
