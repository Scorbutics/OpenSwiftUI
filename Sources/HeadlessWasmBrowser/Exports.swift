//
//  Exports.swift
//  HeadlessWasmBrowser
//
//  The module's C ABI, what the page's app worker calls (motu packages/ios-wasm). Text goes in as
//  UTF-8 the page writes into memory it took with `motu_alloc`; answers come out in one buffer
//  (`motu_out_ptr`, the length returned), frames in another (`motu_frame_ptr`, `motu_frame_len`).

import Foundation

/// A buffer in linear memory the page reads from; grown as needed, never moved while it is read.
private final class OutBuffer {
    var pointer = UnsafeMutableRawPointer.allocate(byteCount: 1 << 16, alignment: 8)
    var capacity = 1 << 16

    func write(_ bytes: [UInt8]) -> Int32 {
        if bytes.count > capacity {
            pointer.deallocate()
            capacity = max(bytes.count, capacity * 2)
            pointer = UnsafeMutableRawPointer.allocate(byteCount: capacity, alignment: 8)
        }
        bytes.withUnsafeBytes { pointer.copyMemory(from: $0.baseAddress!, byteCount: bytes.count) }
        return Int32(bytes.count)
    }
}

nonisolated(unsafe) private let answers = OutBuffer()
nonisolated(unsafe) private let frames = OutBuffer()
nonisolated(unsafe) private var frameLength: Int32 = 0

private func json(_ value: Any) -> Int32 {
    let data = (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data("null".utf8)
    return answers.write([UInt8](data))
}

private func string(_ pointer: UnsafeRawPointer?, _ length: Int32) -> String {
    guard let pointer, length > 0 else { return "" }
    return String(decoding: UnsafeRawBufferPointer(start: pointer, count: Int(length)), as: UTF8.self)
}

private func storeFrame() {
    frameLength = frames.write(Session.shared.frame)
}

@_expose(wasm, "motu_alloc")
@_cdecl("motu_alloc")
public func motuAlloc(_ size: Int32) -> UnsafeMutableRawPointer {
    UnsafeMutableRawPointer.allocate(byteCount: Int(max(size, 1)), alignment: 8)
}

@_expose(wasm, "motu_free")
@_cdecl("motu_free")
public func motuFree(_ pointer: UnsafeMutableRawPointer?) {
    pointer?.deallocate()
}

@_expose(wasm, "motu_out_ptr")
@_cdecl("motu_out_ptr")
public func motuOutPointer() -> UnsafeMutableRawPointer {
    answers.pointer
}

@_expose(wasm, "motu_frame_ptr")
@_cdecl("motu_frame_ptr")
public func motuFramePointer() -> UnsafeMutableRawPointer {
    frames.pointer
}

@_expose(wasm, "motu_frame_len")
@_cdecl("motu_frame_len")
public func motuFrameLength() -> Int32 {
    frameLength
}

/// One NRP request (JSON); its answers, a JSON array, in the out buffer. A settled answer's frame
/// (`"frame": "follows"`) is in the frame buffer.
@_expose(wasm, "motu_request")
@_cdecl("motu_request")
public func motuRequest(_ pointer: UnsafeRawPointer?, _ length: Int32) -> Int32 {
    let replies = Session.shared.request(string(pointer, length))
    if replies.contains(where: { $0["frame"] as? String == "follows" }) { storeFrame() }
    return json(replies)
}

/// A live frame at the page's clock (seconds); 1 when there is one, in the frame buffer.
@_expose(wasm, "motu_live_frame")
@_cdecl("motu_live_frame")
public func motuLiveFrame(_ pageTime: Double) -> Int32 {
    guard Session.shared.liveFrame(pageTime: pageTime) else { return 0 }
    storeFrame()
    return 1
}

/// Seconds until the island wants its next frame; -1 when nothing moves or changed.
@_expose(wasm, "motu_next_frame_in")
@_cdecl("motu_next_frame_in")
public func motuNextFrameIn() -> Double {
    Session.shared.nextFrameIn ?? -1
}

/// A pointer at (x, y) points: phase 0 down, 1 move, 2 up, 3 cancel. 1 when a gesture took it.
@_expose(wasm, "motu_pointer")
@_cdecl("motu_pointer")
public func motuPointer(_ phase: Int32, _ id: Int32, _ x: Double, _ y: Double) -> Int32 {
    Session.shared.pointer(phase: phase, id: id, x: x, y: y) ? 1 : 0
}

/// A key by its DOM code, down (1) or up (0), with Shift held (1). 1 when it did something.
@_expose(wasm, "motu_key")
@_cdecl("motu_key")
public func motuKey(_ code: UnsafeRawPointer?, _ length: Int32, _ down: Int32, _ shift: Int32) -> Int32 {
    Session.shared.key(code: string(code, length), down: down != 0, shift: shift != 0) ? 1 : 0
}

/// The events raised outside requests since the last call (a JSON array in the out buffer).
@_expose(wasm, "motu_events")
@_cdecl("motu_events")
public func motuEvents() -> Int32 {
    json(Session.shared.takeEvents())
}

/// The keyboard's element, `[x, y, width, height]` in points or null (JSON in the out buffer).
@_expose(wasm, "motu_keyboard_focus")
@_cdecl("motu_keyboard_focus")
public func motuKeyboardFocus() -> Int32 {
    json(Session.shared.keyboardFocusFrame.map { $0 as Any } ?? NSNull())
}
