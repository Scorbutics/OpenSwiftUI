//
//  Session.swift
//  HeadlessWasmBrowser
//
//  One island on a headless renderer, driven by a browser page: NRP requests (motu's Native Renderer
//  Protocol, the subset the iOS renderer answers), live frames on the page's clock, and its pointer
//  and keyboard. Every answer and every frame is data the page reads out of linear memory.

import Foundation
@_spi(Headless) import OpenSwiftUI
@_spi(Headless) @_spi(ForOpenSwiftUIOnly) import OpenSwiftUICore

final class Session {
    static let shared = Session()

    /// The device, in points (an iPhone 16 Pro's width by default) and pixels per point.
    private(set) var width: Double = 402
    private(set) var height: Double = 874
    private(set) var scale: Double = 3

    private var renderer: _HeadlessRenderer?
    private var slot: String?
    private var target: String?
    private var seed: [String: Any] = [:]
    /// The answers of the request being handled, oldest first.
    private var replies: [[String: Any]] = []
    /// The seq of the request whose events are being collected.
    private var seq = 0
    private var inRequest = false
    /// Events raised outside a request (a pointer's tap between frames), for the page to take.
    private var pendingEvents: [[String: Any]] = []

    /// The last frame, as the binary display list (Docs/BinaryDisplayList.md).
    private(set) var frame: [UInt8] = []
    /// The page's clock at the last live frame, and the renderer's then: live frames advance by the
    /// page's elapsed time from there.
    private var pageClock: Double?
    private var rendererClock: Double = 0

    /// The accessibility element the keyboard is on (Full Keyboard Access: Tab moves, Space acts).
    private(set) var keyboardFocus: Int?

    // MARK: NRP

    /// Handles one NRP request; its answers (events, then one settled or error) are returned.
    func request(_ text: String) -> [[String: Any]] {
        replies = []
        inRequest = true
        defer { inRequest = false }
        guard let data = text.data(using: .utf8),
              let message = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = message["type"] as? String else {
            return [Self.error(seq: 0, code: 1, "not an NRP message: \(text.prefix(80))")]
        }
        seq = message["seq"] as? Int ?? 0
        do {
            switch type {
            case "hello":
                replies.append(["type": "ready", "seq": seq, "v": 0, "platform": "ios", "renderer": "openswiftui-wasm",
                                "sdk": 0, "app": "HeadlessWasmBrowser"])
            case "display":
                if let w = message["width"] as? Double { width = w } else if let w = message["width"] as? Int { width = Double(w) }
                if let h = message["height"] as? Double { height = h } else if let h = message["height"] as? Int { height = Double(h) }
                if let s = message["density"] as? Double { scale = s }
                if target != nil { try remount() }
                replies.append(["type": "settled", "seq": seq, "slot": slot ?? "",
                                "display": ["width": width, "height": height, "orientation": width > height ? "landscape" : "portrait", "density": scale]])
            case "mount":
                guard let slot = message["slot"] as? String, let target = message["target"] as? String else {
                    throw SeedError(description: "mount needs a slot and a target")
                }
                self.slot = slot
                self.target = target
                seed = message["seed"] as? [String: Any] ?? [:]
                try remount()
                try settle()
            case "keys":
                try requireSlot(message)
                for (key, value) in message["values"] as? [String: Any] ?? [:] { seed[key] = value }
                guard let target, let spec = Islands.all[target], let renderer else { throw SeedError(description: "nothing mounted") }
                renderer.update(rootView: try spec.make(seed, { [weak self] name, detail in self?.emit(name, detail) }))
                try settle()
            case "input":
                try requireSlot(message)
                try input(message)
                try settle()
            case "unmount":
                try requireSlot(message)
                renderer = nil
                target = nil
                frame = []
                replies.append(["type": "settled", "seq": seq, "slot": slot ?? "", "unmounted": true])
            default:
                replies.append(Self.error(seq: seq, code: 1, "\(type) is not answered by this renderer (mount, keys, input, unmount, display)"))
            }
        } catch let error as SeedError {
            replies.append(Self.error(seq: seq, code: 1, error.description))
        } catch {
            replies.append(Self.error(seq: seq, code: 2, "\(error)"))
        }
        return replies
    }

    private func requireSlot(_ message: [String: Any]) throws {
        guard renderer != nil, let slot, (message["slot"] as? String) == slot else {
            throw SeedError(description: "no island mounted in slot \(message["slot"] ?? "nil")")
        }
    }

    private func emit(_ name: String, _ detail: [Any]) {
        if inRequest {
            replies.append(["type": "event", "seq": seq, "slot": slot ?? "", "name": name, "detail": detail])
        } else {
            pendingEvents.append(["type": "event", "seq": 0, "slot": slot ?? "", "name": name, "detail": detail])
        }
    }

    /// The events raised since the last call outside any request.
    func takeEvents() -> [[String: Any]] {
        defer { pendingEvents = [] }
        return pendingEvents
    }

    private func remount() throws {
        guard let target, let spec = Islands.all[target] else {
            throw SeedError(description: "no island \(target ?? "nil") (\(Islands.all.keys.sorted().joined(separator: ", ")))")
        }
        let view = try spec.make(seed, { [weak self] name, detail in self?.emit(name, detail) })
        let renderer = _HeadlessRenderer(rootView: view, width: width, height: height, scale: scale, touches: true)
        renderer.enableAccessibility()
        self.renderer = renderer
        pageClock = nil
        keyboardFocus = nil
    }

    /// The settled frame of a request: animations run to their end; the frame is kept for the page.
    private func settle() throws {
        guard let renderer else { throw SeedError(description: "nothing mounted") }
        let snapshot = renderer.render()
        rendererClock = renderer.currentTime
        pageClock = nil
        frame = snapshot.binaryEncoded()
        replies.append(settledAnswer(snapshot))
    }

    private func settledAnswer(_ snapshot: _HeadlessSnapshot) -> [String: Any] {
        let nodes = renderer?.accessibilityNodes() ?? []
        let text = nodes.compactMap(\.label).joined(separator: "\n")
        return [
            "type": "settled", "seq": seq, "slot": slot ?? "",
            "frame": "follows", "width": Int((snapshot.width * snapshot.scale).rounded()),
            "height": Int((snapshot.height * snapshot.scale).rounded()), "density": Double(snapshot.scale),
            "semantics": [
                "text": text,
                "size": [Int((snapshot.width * snapshot.scale).rounded()), Int((snapshot.height * snapshot.scale).rounded())],
                "nodes": nodes.map { semanticsNode($0, scale: Double(snapshot.scale)) },
            ] as [String: Any],
        ]
    }

    /// An accessibility node as NRP's semantics node: bounds in device pixels.
    private func semanticsNode(_ node: _HeadlessAccessibilityNode, scale: Double) -> [String: Any] {
        let frame = node.frame.map { $0.map { Double($0) * scale } } ?? [0, 0, 0, 0]
        let role: Any = ["button", "image", "header"].first(where: node.traits.contains) ?? NSNull()
        return [
            "id": node.id, "text": node.label ?? "", "role": role, "clickable": node.actionable,
            "disabled": node.traits.contains("notEnabled"),
            "selected": node.traits.contains("selected"),
            "bounds": frame.map { Int($0.rounded()) },
        ]
    }

    /// NRP `input`: `action: "tap"` on a node (by id) or the node whose text it is; `"pointer"` with
    /// `phase` and `x`, `y` in device pixels.
    private func input(_ message: [String: Any]) throws {
        guard let renderer else { return }
        switch message["action"] as? String {
        case "tap":
            let nodes = renderer.accessibilityNodes()
            let node: _HeadlessAccessibilityNode?
            if let id = message["node"] as? Int {
                node = nodes.first { $0.id == id }
            } else if let text = message["text"] as? String {
                node = nodes.first { $0.label == text && $0.actionable } ?? nodes.first { $0.label == text }
            } else {
                node = nil
            }
            guard let node else { throw SeedError(description: "no node to tap (node or text)") }
            guard renderer.performAccessibilityAction(on: node.id) else {
                throw SeedError(description: "node \(node.id) (\(node.label ?? "")) has no action")
            }
        case "pointer":
            let x = number(message["x"]) / scale, y = number(message["y"]) / scale
            guard let phase = touchPhase(message["phase"] as? String) else { throw SeedError(description: "pointer phase down, move, up or cancel") }
            renderer.touch(phase, id: 1, at: CGPoint(x: x, y: y))
        default:
            throw SeedError(description: "input action tap or pointer")
        }
    }

    private func number(_ value: Any?) -> Double {
        (value as? Double) ?? (value as? Int).map(Double.init) ?? (value as? NSNumber)?.doubleValue ?? 0
    }

    private func touchPhase(_ name: String?) -> _HeadlessRenderer.TouchPhase? {
        switch name {
        case "down": .began
        case "move": .moved
        case "up": .ended
        case "cancel": .cancelled
        default: nil
        }
    }

    static func error(seq: Int, code: Int, _ message: String) -> [String: Any] {
        ["type": "error", "seq": seq, "code": code, "message": message]
    }

    // MARK: Live frames

    /// One live frame at the page's clock (seconds): the renderer's clock moves on by the time the page
    /// saw pass since the last one. Returns whether there is a frame (an island is mounted).
    func liveFrame(pageTime: Double) -> Bool {
        guard let renderer else { return false }
        let elapsed = pageClock.map { max(pageTime - $0, 0) } ?? 0
        pageClock = pageTime
        rendererClock = max(rendererClock, renderer.currentTime) + elapsed
        frame = renderer.renderFrame(at: rendererClock).binaryEncoded()
        return true
    }

    /// When the island wants its next frame (seconds); nil when nothing moves or changed.
    var nextFrameIn: Double? {
        renderer?.nextFrameIn
    }

    // MARK: Pointer and keyboard

    /// A pointer on the canvas, in points: the gestures under it, as a finger on a phone.
    func pointer(phase: Int32, id: Int32, x: Double, y: Double) -> Bool {
        guard let renderer else { return false }
        let phase: _HeadlessRenderer.TouchPhase = switch phase {
        case 0: .began
        case 1: .moved
        case 2: .ended
        default: .cancelled
        }
        return renderer.touch(phase, id: Int(id), at: CGPoint(x: x, y: y))
    }

    /// A key, by its DOM `code`, pressed (`down`) or released. The keyboard as Full Keyboard Access
    /// uses it on iOS: Tab (Shift-Tab back) moves among the elements that act, Space or Enter acts on
    /// the one it is on. Returns whether the key did something.
    func key(code: String, down: Bool, shift: Bool) -> Bool {
        guard let renderer, down else { return false }
        let actionable = renderer.accessibilityNodes().filter(\.actionable).map(\.id)
        switch code {
        case "Tab":
            guard !actionable.isEmpty else { return false }
            if let focus = keyboardFocus, let index = actionable.firstIndex(of: focus) {
                let next = (index + (shift ? actionable.count - 1 : 1)) % actionable.count
                keyboardFocus = actionable[next]
            } else {
                keyboardFocus = shift ? actionable.last : actionable.first
            }
            return true
        case "Space", "Enter", "NumpadEnter":
            guard let focus = keyboardFocus, actionable.contains(focus) else { return false }
            return renderer.performAccessibilityAction(on: focus)
        default:
            return false
        }
    }

    /// The frame of the element the keyboard is on, in points; nil when none.
    var keyboardFocusFrame: [Double]? {
        guard let focus = keyboardFocus,
              let node = renderer?.accessibilityNodes().first(where: { $0.id == focus }) else { return nil }
        return node.frame?.map(Double.init)
    }
}
