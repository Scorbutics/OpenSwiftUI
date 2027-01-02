//
//  HeadlessKeyboardView.swift
//  OpenSwiftUI
//
//  Status: WIP. An iPhone's English keyboard, for a host that has none: drawn by the renderer under the field
//  being edited, its keys typing into it (HeadlessTextInput.swift). Its measures are the oracle's, read off
//  motu's recordings on an iPhone 16 Pro: 336 points tall, its keys 42 tall in rows of 54, a tenth of the
//  width apart, white, the others gray; the symbols are the table's. Suggestions are not made: their bar is
//  empty. A screen reader does not read it: the recordings' trees have no keyboard in the app's window.

#if !canImport(Darwin)
import OpenAttributeGraphShims
@_spi(Headless) import OpenSwiftUICore
import OpenCoreGraphicsShims

struct HeadlessKeyboardView: View {
    var traits: TextInputTraits
    var text: String
    var isMultiline: Bool
    /// The items of the toolbar on the keyboard.
    var items: [ToolbarStorage.Item] = []
    /// Whether the field takes the password of the page, or the address it goes with.
    var isOfLogin = false

    /// The page of the letters' keyboard.
    private enum Page { case letters, numbers, symbols }
    @State private var page = Page.letters
    /// Shift as the finger left it; nil: as the text asks.
    @State private var shift: Bool?
    @Environment(\.colorScheme) private var scheme

    /// The toolbar's bar, over the keys (motu's recording of its own questions, run 51536768696: 44 tall, a hairline on
    /// it, its button's end 16 from the edge).
    static let barHeight: CGFloat = 44

    @MainActor static func height(_ traits: TextInputTraits, items: [ToolbarStorage.Item]) -> CGFloat {
        (traits.keyboardType.isPad || hasNoSuggestions ? 336 - suggestions : 336) + (items.isEmpty ? 0 : barHeight)
    }

    /// The bar of suggestions, over the letters.
    static let suggestions: CGFloat = 45

    /// The fields of passwords on the pages shown. On a page of two, one to repeat the other, iOS suggests nothing, for any
    /// of its fields, and its keyboard has no bar for it (Geocache-ios-project's "Sign Up", motu's ios-apps run 52938910073:
    /// 291 points tall). On a page of one the bar is there, with "Passwords" in it for the fields of the login (motu's
    /// Elevenths, ios-apps run 53055075686).
    @MainActor static var passwords: Set<ObjectIdentifier> = []
    @MainActor private static var hasNoSuggestions: Bool { passwords.count > 1 }

    private var keys: Color { scheme == .dark ? Color(white: 0.42) : .white }
    private var others: Color { scheme == .dark ? Color(white: 0.27) : _HeadlessLook.isGlass ? .white : Color(red: 168 / 255, green: 173 / 255, blue: 186 / 255) }
    private var ground: Color { scheme == .dark ? Color(white: 0.17) : _HeadlessLook.isGlass ? Color(red: 225 / 255, green: 225 / 255, blue: 229 / 255) : Color(red: 207 / 255, green: 210 / 255, blue: 217 / 255) }

    var body: some View {
        VStack(spacing: 0) {
            if !items.isEmpty { bar }
            // The system's own: what the app says of its field's text is not said of the keys.
            keyboard.transformEnvironment(\.self) {
                $0.lineLimit = nil
                $0.lowerLineLimit = nil
                $0.textCase = nil
                $0.minimumScaleFactor = 1
                $0.fontModifiers = []
            }
        }
        .environment(\.isEnabled, true)
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { items[$0].view }
        }
        .environment(\.barItemPlace, .keyboard)
        .padding(.horizontal, NavigationBar.margin)
        .frame(maxWidth: .infinity)
        .frame(height: Self.barHeight)
        .background {
            (scheme == .dark ? Color(white: 0.11) : Color(white: 247 / 255)).contentShape(Rectangle()).onTapGesture {}
        }
        .overlay(alignment: .top) { Color.primary.opacity(0.3).frame(height: 1.0 / 3) }
    }

    private var keyboard: some View {
        GeometryReader { proxy in
            let pitch = proxy.size.width / 10
            ZStack(alignment: .topLeading) {
                UnevenRoundedRectangle(topLeadingRadius: _HeadlessLook.pick(0, glass: 27), topTrailingRadius: _HeadlessLook.pick(0, glass: 27)).fill(ground)
                // A touch between two keys reaches nothing under them.
                Color.clear.contentShape(Rectangle()).onTapGesture {}
                if traits.keyboardType.isPad {
                    pad(width: proxy.size.width)
                } else {
                    letters(pitch: pitch, width: proxy.size.width)
                        .offset(y: Self.hasNoSuggestions ? -Self.suggestions : 0)
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Letters

    private var isShifted: Bool {
        guard page == .letters else { return false }
        if let shift { return shift }
        switch traits.autocapitalization?.behavior ?? .sentences {
        case .never: return false
        case .characters: return true
        case .words: return text.last?.isWhitespace ?? true
        case .sentences:
            let said = text.reversed().drop { $0.isWhitespace }
            return said.isEmpty || said.count < text.count && ".!?\n".contains(said.first!)
        }
    }

    private var rows: [String] {
        switch page {
        case .letters: ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        case .numbers: ["1234567890", "-/:;()$&@\"", ".,?!'"]
        case .symbols: ["[]{}#%^*+=", "_\\|~<>€£¥•", ".,?!'"]
        }
    }

    @ViewBuilder
    private func letters(pitch: CGFloat, width: CGFloat) -> some View {
        let shifted = isShifted, wide = pitch - 6.2
        // The suggestions' two lines.
        let isPasswords = isOfLogin && Self.passwords.count == 1
        ForEach(Self.hasNoSuggestions ? [] : isPasswords ? [30, width - 30] : [width / 3, width * 2 / 3], id: \.self) { x in
            Capsule().fill(Color.gray.opacity(0.4)).frame(width: 1, height: 25).offset(x: x, y: 13)
        }
        if isPasswords {
            HStack(spacing: 6) {
                Image(systemName: "key.fill").font(.system(size: 17))
                Text(verbatim: "Passwords").font(.system(size: 17))
            }
            .frame(width: width, height: Self.suggestions + 6)
        }
        ForEach(0 ..< 3, id: \.self) { row in
            let row = (index: row, keys: Array(rows[row]))
            // The third row's five marks share the room of its seven letters.
            let step = row.index == 2 && page != .letters ? pitch * 7 / 5 : pitch
            let leading = (width - step * CGFloat(row.keys.count)) / 2
            ForEach(row.keys.indices, id: \.self) { i in
                let key = shifted ? row.keys[i].uppercased() : String(row.keys[i])
                Key(color: keys, size: CGSize(width: step - (pitch - wide), height: 42)) {
                    Text(verbatim: key).font(.system(size: shifted || page != .letters ? 22.5 : 25)).padding(.bottom, shifted ? 0 : 3)
                } action: { type(key) }
                .offset(x: leading + step * CGFloat(i) + 3.1, y: 53 + 54 * CGFloat(row.index))
            }
        }
        let edge = CGSize(width: 45.3, height: 42)
        Key(color: !shifted ? others : scheme == .dark ? Color(white: 213 / 255) : keys, size: edge) {
            if page == .letters {
                if shifted { ShiftArrow().fill(Color.black).frame(width: 20, height: 17) } else {
                    ShiftArrow().stroke(.primary, style: StrokeStyle(lineWidth: 1.7, lineJoin: .round)).frame(width: 20, height: 17)
                }
            } else {
                Text(verbatim: page == .numbers ? "#+=" : "123").font(.system(size: 16))
            }
        } action: {
            switch page {
            case .letters: shift = !shifted
            case .numbers: page = .symbols
            case .symbols: page = .numbers
            }
        }
        .offset(x: 3, y: 161)
        Key(color: others, size: edge) { Image(systemName: "delete.left").font(.system(size: 19)) } action: { delete() }
            .offset(x: width - 48.3, y: 161)
        Key(color: others, size: CGSize(width: 94.7, height: 42)) { Text(verbatim: page == .letters ? "123" : "ABC").font(.system(size: 16)) } action: {
            page = page == .letters ? .numbers : .letters
        }
        .offset(x: 3, y: 215)
        bar(width: width - 207)
            .offset(x: 103.7, y: 215)
        Key(color: isReturnBlue ? .blue : others, size: CGSize(width: 94, height: 42)) {
            returnFace.font(.system(size: 16)).foregroundStyle(isReturnBlue ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.primary.opacity(isReturnOff ? 0.35 : 1)))
        } action: { if !isReturnOff { _HeadlessTextInput.submit() } }
        .offset(x: width - 97, y: 215)
        Image(systemName: "face.smiling").font(.system(size: 26)).foregroundStyle(scheme == .dark ? .white : _HeadlessLook.isGlass ? .black : Color(red: 80 / 255, green: 87 / 255, blue: 93 / 255))
            .position(x: 42.5, y: 296)
        Image(systemName: "mic").font(.system(size: 25)).foregroundStyle(scheme == .dark ? .white : _HeadlessLook.isGlass ? .black : Color(red: 80 / 255, green: 87 / 255, blue: 93 / 255))
            .position(x: width - 42.7, y: 295)
    }

    /// What is between 123 and return: the space, and what an address is made of.
    @ViewBuilder
    private func bar(width: CGFloat) -> some View {
        let marks: [String] = switch traits.keyboardType {
        case .emailAddress: ["@", "."]
        case .URL: [".", "/", ".com"]
        case .twitter: ["@", "#"]
        case .webSearch: ["."]
        default: []
        }
        let mark: CGFloat = traits.keyboardType == .URL ? (width - 12) / 3 : 42
        HStack(spacing: 6) {
            if traits.keyboardType != .URL {
                Key(color: keys, size: CGSize(width: width - CGFloat(marks.count) * (mark + 6), height: 42)) {
                    Text(verbatim: _HeadlessLook.pick("space", glass: "")).font(.system(size: 16))
                } action: { type(" ") }
            }
            ForEach(marks, id: \.self) { m in
                Key(color: keys, size: CGSize(width: mark, height: 42)) { Text(verbatim: m).font(.system(size: 16)) } action: { type(m) }
            }
        }
    }

    private var isReturnOff: Bool { traits.submitsText && text.isEmpty }

    private var isReturnBlue: Bool { !isReturnOff && ![.return, .next, .continue].contains(traits.submitLabel.kind) }

    private var returnTitle: String { "\(traits.submitLabel.kind)" }

    /// iOS 26's shows a symbol where there is one for what it does (swift-todo's and sample-native-app's, ios-apps-26 run 53273717246).
    @ViewBuilder
    private var returnFace: some View {
        if _HeadlessLook.isGlass, let symbol = returnSymbol { Image(systemName: symbol).imageScale(.large) } else { Text(verbatim: returnTitle) }
    }

    private var returnSymbol: String? {
        switch traits.submitLabel.kind {
        case .return: "return"
        case .done: "checkmark"
        case .search: "magnifyingglass"
        default: nil
        }
    }

    // MARK: Digits

    private func pad(width: CGFloat) -> some View {
        let wide = (width - 24) / 3
        let under = ["", "ABC", "DEF", "GHI", "JKL", "MNO", "PQRS", "TUV", "WXYZ"]
        return ZStack(alignment: .topLeading) {
            ForEach(0 ..< 9, id: \.self) { i in
                Key(color: keys, size: CGSize(width: wide, height: 46)) {
                    VStack(spacing: -1) {
                        Text(verbatim: "\(i + 1)").font(.system(size: 25))
                        Text(verbatim: under[i]).font(.system(size: 10, weight: .bold)).tracking(2)
                    }
                } action: { type("\(i + 1)") }
                .offset(x: 6 + CGFloat(i % 3) * (wide + 6), y: 6 + CGFloat(i / 3) * 53)
            }
            Key(color: keys, size: CGSize(width: wide, height: 46)) { Text(verbatim: "0").font(.system(size: 25)) } action: { type("0") }
                .offset(x: 12 + wide, y: 165)
            if let mark = traits.keyboardType == .decimalPad ? "." : traits.keyboardType == .phonePad ? "+" : nil {
                Key(color: .clear, size: CGSize(width: wide, height: 46)) { Text(verbatim: mark).font(.system(size: 25)) } action: { type(mark) }
                    .offset(x: 6, y: 165)
            }
            Key(color: .clear, size: CGSize(width: wide, height: 46)) { Image(systemName: "delete.left").font(.system(size: 22)) } action: { delete() }
                .offset(x: 18 + 2 * wide, y: 165)
        }
    }

    // MARK: Typing

    private func type(_ key: String) {
        _HeadlessTextInput.insert(key)
        shift = nil
        // A space after a mark goes back to the letters.
        if key == " " { page = .letters }
    }

    private func delete() {
        _HeadlessTextInput.deleteBackward()
        shift = nil
    }
}

/// An arrow up: a wide head on a short stem.
private struct ShiftArrow: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let points: [(CGFloat, CGFloat)] = [(0.5, 0), (1, 0.56), (0.74, 0.56), (0.74, 1), (0.26, 1), (0.26, 0.56), (0, 0.56)]
        path.addLines(points.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
        path.closeSubpath()
        return path
    }
}

private struct Key<Label: View>: View {
    var color: Color
    var size: CGSize
    @ViewBuilder var label: Label
    var action: () -> Void

    var body: some View {
        ZStack {
            if color != .clear {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.black.opacity(0.35)).offset(y: 1)
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color)
            }
            label.foregroundStyle(Color.primary).lineLimit(1).fixedSize()
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}

extension ToolbarStorage {
    /// What it puts on the keyboard.
    var keyboardItems: [Item] {
        entries.flatMap { entry -> [Item] in
            switch entry.kind {
            case let .item(item): [item]
            case let .group(group): group.items
            default: []
            }
        }
        .filter { !$0.isHidden && $0.placement == .keyboard }
    }
}

/// What a toolbar puts on the keyboard, after what those around it do.
final class HeadlessKeyboardItems {
    var storage: WeakAttribute<ToolbarStorage>?
    var outer: HeadlessKeyboardItems?

    var all: [ToolbarStorage.Item] { (outer?.all ?? []) + (storage?.wrappedValue?.keyboardItems ?? []) }
}

private struct HeadlessKeyboardItemsKey: EnvironmentKey {
    static var defaultValue: HeadlessKeyboardItems? { nil }
}

extension EnvironmentValues {
    /// The items the toolbars around put on the keyboard.
    var headlessKeyboardItems: HeadlessKeyboardItems? {
        get { self[HeadlessKeyboardItemsKey.self] }
        set { self[HeadlessKeyboardItemsKey.self] = newValue }
    }
}

/// A field of a password on a page that is shown.
struct HeadlessPasswordField: ViewModifier {
    private final class Token {}
    @State private var token = Token()
    @Environment(\.isInCoveredLevel) private var isCovered

    func body(content: Content) -> some View {
        content
            .onAppear { tell(isShown: !isCovered) }
            .onChange(of: isCovered) { _, isCovered in tell(isShown: !isCovered) }
            .onDisappear { tell(isShown: false) }
    }

    private func tell(isShown: Bool) {
        if isShown { HeadlessKeyboardView.passwords.insert(ObjectIdentifier(token)) } else { HeadlessKeyboardView.passwords.remove(ObjectIdentifier(token)) }
    }
}
#endif
