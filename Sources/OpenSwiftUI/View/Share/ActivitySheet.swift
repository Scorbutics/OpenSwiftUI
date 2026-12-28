//
//  ActivitySheet.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition for platforms without UIActivityViewController. What an app shares, and what can be done
//  with it here: copied, or saved as a file, which the host does. There are no other apps to send it to. Measured on iOS
//  with motu's Presses (ios-apps run 52182320451).

#if !canImport(Darwin)
import Foundation
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

/// What the host does with what is shared: none, and the sheet offers nothing.
@_spi(Headless)
public enum _HeadlessSharing {
    /// The name of a thing shared, as its sheet says it.
    @MainActor public static var name: (Any) -> String = { ($0 as? URL)?.absoluteString ?? "\($0)" }
    @MainActor public static var copy: (([Any]) -> Void)?
    @MainActor public static var save: (([Any]) -> Void)?
}

@_spi(Headless)
public struct _HeadlessActivitySheet: View {
    /// What was done with it, when something was.
    public enum Activity: Sendable { case copied, saved }

    var items: [Any]
    var title: Text?
    var done: @MainActor (Activity?) -> Void

    public init(items: [Any], title: Text? = nil, done: @escaping @MainActor (Activity?) -> Void) {
        self.items = items
        self.title = title
        self.done = done
    }

    /// Above the window's bottom safe area.
    public static var height: CGFloat { 400 }

    private static var cornerRadius: CGFloat { 10 }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.white)
                    .frame(width: 40, height: 40)
                    .overlay { Image(systemName: "doc.text").font(.system(size: 20)).foregroundStyle(.secondary) }
                    .accessibilityHidden(true)
                (title ?? Text(verbatim: items.first.map(_HeadlessSharing.name) ?? ""))
                    .font(.system(size: 13))
                    .lineLimit(2)
                Spacer(minLength: 0)
                Button { done(nil) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(white: 0.5))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color(white: 0.88)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
                .padding(.trailing, -3)
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 16)
            .frame(height: 72)
            Color(white: 0.8).frame(height: 1.0 / 3)
            VStack(spacing: 10) {
                if let copy = _HeadlessSharing.copy { action("Copy", "doc.on.doc", .copied, copy) }
                if let save = _HeadlessSharing.save { action("Save to Files", "folder", .saved, save) }
            }
            .padding(16)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Color(white: 246 / 255).ignoresSafeArea() }
    }

    private func action(_ name: LocalizedStringKey, _ symbol: String, _ activity: Activity, _ act: @escaping ([Any]) -> Void) -> some View {
        Button {
            act(items)
            done(activity)
        } label: {
            HStack {
                Text(name)
                Spacer(minLength: 0)
                Image(systemName: symbol).font(.system(size: 22)).frame(width: 32).accessibilityHidden(true)
            }
            .foregroundStyle(Color.primary)
            .padding(.leading, 20)
            .padding(.trailing, 10)
            .frame(height: 50 + 1.0 / 3)
            .background(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous).fill(.white))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
