//
//  BackgroundTask.swift
//  OpenSwiftUI
//
//  Written from the public interface and documentation of SwiftUI (MIT).
//  Status: API only. Nothing wakes the app in the background here: the action is not called.
//

/// The kinds of background tasks that your app or extension can handle.
@available(OpenSwiftUI_v4_0, *)
public struct BackgroundTask<Request, Response>: Sendable {
    init() {}
}

@available(OpenSwiftUI_v4_0, *)
extension BackgroundTask {
    /// A task that responds to background URL sessions.
    public static var urlSession: BackgroundTask<String, Void> { .init() }

    /// A task that responds to the background URL session of an identifier.
    public static func urlSession(_ identifier: String) -> BackgroundTask<Void, Void> { .init() }

    /// A task that responds to the background URL sessions whose identifiers match.
    public static func urlSession(matching: @escaping @Sendable (String) -> Bool) -> BackgroundTask<String, Void> { .init() }

    /// A task that updates your app's state in the background.
    public static func appRefresh(_ identifier: String) -> BackgroundTask<Void, Void> { .init() }
}

@available(OpenSwiftUI_v4_0, *)
extension Scene {
    /// Runs the specified action when the system provides a background task.
    nonisolated public func backgroundTask<D, R>(
        _ task: BackgroundTask<D, R>,
        action: @escaping @Sendable (D) async -> R
    ) -> some Scene where D: Sendable, R: Sendable {
        self
    }
}
