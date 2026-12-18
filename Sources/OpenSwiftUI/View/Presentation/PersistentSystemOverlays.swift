//
//  PersistentSystemOverlays.swift
//  OpenSwiftUI
//
//  Status: WIP. The preference is accepted; a headless renderer draws no system overlay (the home
//  indicator) for it to show or hide, so the view draws as it is (motu oracle: a view with
//  `persistentSystemOverlays(.hidden)` draws as the view alone).

@available(OpenSwiftUI_v4_0, *)
extension View {
    /// Sets the preferred visibility of the non-transient system views overlaying the app.
    nonisolated public func persistentSystemOverlays(_ visibility: Visibility) -> some View {
        self
    }
}
