//
//  ScrollPosition.swift
//  OpenSwiftUICore
//
//  Written from the public interface and documentation of SwiftUI (MIT).

public import OpenCoreGraphicsShims

/// A type that defines the semantic position of where a scroll view is scrolled within its content.
@available(OpenSwiftUI_v6_0, *)
public struct ScrollPosition: Equatable, Sendable {
    /// What was asked for last: a number tells one request from the same one made again.
    package enum Request: Equatable, Sendable {
        case none
        case place(ScrollPlace)
        case view(ViewID, UnitPoint?)
    }

    /// An identity of any type.
    package struct ViewID: Equatable, Sendable {
        nonisolated(unsafe) var value: AnyHashable
        package var base: AnyHashable { value }
        package init(_ value: AnyHashable) { self.value = value }
    }

    package private(set) var request: Request
    package private(set) var serial = 0

    /// The view the person has scrolled to.
    package private(set) var shown: ViewID?
    /// The type of the identities asked about.
    private var identity: @Sendable (_ViewList_ID) -> ViewID?

    /// Whether the scroll view has been positioned by the user.
    public private(set) var isPositionedByUser = false

    private init<ID: Hashable & Sendable>(request: Request, idType: ID.Type) {
        self.request = request
        identity = { $0.explicitID(for: ID.self).map { ViewID(AnyHashable($0)) } }
    }

    public init(idType: (some Hashable & Sendable).Type = Never.self) { self.init(request: .none, idType: idType) }

    public init(id: some Hashable & Sendable, anchor: UnitPoint? = nil) {
        self.init(request: .view(ViewID(AnyHashable(id)), anchor), idType: type(of: id))
    }

    public init(idType: (some Hashable & Sendable).Type = Never.self, edge: Edge) { self.init(request: .place(.edge(edge)), idType: idType) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, point: CGPoint) {
        self.init(request: .place(.offset(x: point.x, y: point.y)), idType: idType)
    }

    public init(idType: (some Hashable & Sendable).Type = Never.self, x: CGFloat, y: CGFloat) {
        self.init(request: .place(.offset(x: x, y: y)), idType: idType)
    }

    public init(idType: (some Hashable & Sendable).Type = Never.self, x: CGFloat) { self.init(request: .place(.offset(x: x, y: nil)), idType: idType) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, y: CGFloat) { self.init(request: .place(.offset(x: nil, y: y)), idType: idType) }

    private mutating func ask(_ request: Request) {
        self.request = request
        serial += 1
        shown = nil
        isPositionedByUser = false
    }

    /// Scrolls to the view with the identity.
    public mutating func scrollTo(id: some Hashable & Sendable, anchor: UnitPoint? = nil) {
        ask(.view(ViewID(AnyHashable(id)), anchor))
        identity = Self(request: .none, idType: type(of: id)).identity
    }

    /// Scrolls to an edge of the content.
    public mutating func scrollTo(edge: Edge) { ask(.place(.edge(edge))) }

    /// Scrolls to a point of the content.
    public mutating func scrollTo(point: CGPoint) { ask(.place(.offset(x: point.x, y: point.y))) }

    public mutating func scrollTo(x: CGFloat, y: CGFloat) { ask(.place(.offset(x: x, y: y))) }

    public mutating func scrollTo(x: CGFloat) { ask(.place(.offset(x: x, y: nil))) }

    public mutating func scrollTo(y: CGFloat) { ask(.place(.offset(x: nil, y: y))) }

    /// The edge asked for, until the person scrolls.
    public var edge: Edge? { if case let .place(.edge(edge)) = request { edge } else { nil } }

    /// The point asked for, until the person scrolls.
    public var point: CGPoint? { if case let .place(.offset(x?, y?)) = request { CGPoint(x: x, y: y) } else { nil } }

    public var x: CGFloat? { if case let .place(.offset(x, _)) = request { x } else { nil } }

    public var y: CGFloat? { if case let .place(.offset(_, y)) = request { y } else { nil } }

    /// The identity of the view asked for, or scrolled to by the person.
    public var viewID: (any Hashable & Sendable)? {
        (current?.base.base as? any Hashable).map { unsafeBitCast($0, to: (any Hashable & Sendable).self) }
    }

    /// The identity of the view asked for, or scrolled to by the person.
    public func viewID<T: Hashable & Sendable>(type: T.Type) -> T? { current?.base.base as? T }

    private var current: ViewID? { if case let .view(id, _) = request { id } else { shown } }

    /// The person has scrolled, to `view`.
    package mutating func scrolled(to view: ViewID?) {
        request = .none
        shown = view
        isPositionedByUser = true
    }

    package func id(of view: _ViewList_ID) -> ViewID? { identity(view) }

    public static func == (lhs: ScrollPosition, rhs: ScrollPosition) -> Bool {
        lhs.request == rhs.request && lhs.serial == rhs.serial && lhs.shown == rhs.shown && lhs.isPositionedByUser == rhs.isPositionedByUser
    }
}
