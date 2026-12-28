//
//  ColorSheet.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition for platforms without UIColorPickerViewController: what a color well opens, a sheet of a
//  grid, a spectrum and sliders. Its places and the grid's colors are read from motu's Paints on iOS (ios-apps run
//  52186709496). WIP: nothing is picked from the screen, nor typed in the fields, nor kept among the colors under it.

#if !canImport(Darwin)
import Foundation
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

/// A color as the sheet's sliders have it.
private struct Components: Equatable {
    var red: Double, green: Double, blue: Double
    var opacity = 1.0

    init(red: Double, green: Double, blue: Double, opacity: Double = 1) {
        (self.red, self.green, self.blue, self.opacity) = (red, green, blue, opacity)
    }

    init(_ hex: Int, opacity: Double = 1) {
        self.init(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: opacity)
    }

    init(_ color: Color.Resolved) {
        func unit(_ value: Float) -> Double { min(max(Double(value), 0), 1) }
        self.init(red: unit(color.red), green: unit(color.green), blue: unit(color.blue), opacity: unit(color.opacity))
    }

    var hex: Int { [red, green, blue].reduce(0) { $0 << 8 | Int(($1 * 255).rounded()) } }
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: opacity) }
    var opaque: Color { Color(.sRGB, red: red, green: green, blue: blue) }

    func with(_ component: WritableKeyPath<Components, Double>, _ value: Double) -> Components {
        var other = self
        other[keyPath: component] = value
        return other
    }
}

struct ColorSheet<Title: View>: View {
    @Binding var selection: Color
    var supportsOpacity: Bool
    var title: Title
    var dismiss: () -> Void

    /// Above the window's bottom safe area.
    static var height: CGFloat { 623 + 1.0 / 3 }

    private enum Page: Hashable { case grid, spectrum, sliders }

    @State private var page = Page.grid
    @Environment(\.self) private var environment

    private var color: Components { Components(selection.resolve(in: environment)) }

    private func choose(_ color: Components) { selection = color.color }

    var body: some View {
        let color = color
        VStack(alignment: .leading, spacing: 0) {
            top.frame(height: 55)
            Picker(selection: $page) {
                Text("Grid").tag(Page.grid)
                Text("Spectrum").tag(Page.spectrum)
                Text("Sliders").tag(Page.sliders)
            } label: { EmptyView() }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(height: 32)
                .padding(.bottom, 15)
            Group {
                switch page {
                case .grid: ColorGrid(hex: color.hex) { choose(Components($0, opacity: color.opacity)) }
                case .spectrum: ColorSpectrum(color: color, choose: choose)
                case .sliders: sliders(color)
                }
            }
            .frame(height: 308, alignment: .top)
            VStack(alignment: .leading, spacing: 0) {
                if supportsOpacity {
                    caption("OPACITY").padding(.top, 18).padding(.bottom, 5)
                    HStack(spacing: 16) {
                        ColorTrack(name: "Opacity", colors: [color.with(\.opacity, 0).color, color.opaque], hasBoard: true, knob: color.opaque, value: color.opacity) {
                            choose(color.with(\.opacity, $0))
                        }
                        field("\(Int((color.opacity * 100).rounded()))%")
                    }
                }
            }
            .frame(height: 97, alignment: .top)
            Color(white: 0.86).frame(height: 2.0 / 3)
            HStack(alignment: .top, spacing: 18) {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.color).frame(width: 78, height: 78)
                ForEach([0x000000, 0x0061FE, 0x34C759, 0xFFCC00, 0xFF3B30], id: \.self) { hex in
                    Button { choose(Components(hex)) } label: { Circle().fill(Components(hex).color).frame(width: 30, height: 30) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: String(format: "#%06X", hex)))
                }
            }
            .padding(.top, 21)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { Color(white: 246 / 255).ignoresSafeArea() }
        .foregroundStyle(Color.primary)
    }

    private var top: some View {
        ZStack {
            title.labelStyle(.titleOnly).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.primary)
            HStack {
                Image(systemName: "eyedropper").font(.system(size: 22)).foregroundStyle(.tint).accessibilityHidden(true)
                Spacer()
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(white: 0.5))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color(white: 0.9)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
            }
        }
    }

    private func sliders(_ color: Components) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            slider("RED", "Red", \.red, color)
            slider("GREEN", "Green", \.green, color)
            slider("BLUE", "Blue", \.blue, color)
            HStack(spacing: 16) {
                Spacer(minLength: 0)
                Text("sRGB Hex Color #").foregroundStyle(.tint)
                field(String(format: "%06X", color.hex)).frame(width: 88)
            }
            .padding(.top, 14)
        }
    }

    private func slider(_ title: String, _ name: String, _ component: WritableKeyPath<Components, Double>, _ color: Components) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            caption(title)
            HStack(spacing: 16) {
                ColorTrack(
                    name: name, colors: [color.with(component, 0).opaque, color.with(component, 1).opaque], knob: color.opaque,
                    value: color[keyPath: component]
                ) { choose(color.with(component, $0)) }
                field("\(Int((color[keyPath: component] * 255).rounded()))")
            }
        }
        .frame(height: 74 + 2.0 / 3, alignment: .top)
    }

    private func caption(_ words: String) -> some View {
        Text(verbatim: words).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(white: 0.52)).frame(height: 16)
    }

    private func field(_ words: String) -> some View {
        Text(verbatim: words)
            .font(.system(size: 17, weight: .medium))
            .frame(maxWidth: .infinity)
            .frame(width: words.count > 4 ? nil : 76, height: 36)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white))
    }
}

/// Twelve colors in ten lights.
private struct ColorGrid: View {
    var hex: Int
    var choose: (Int) -> Void

    static let colors = [
            0xFFFFFF, 0xEBEBEB, 0xD6D6D6, 0xC2C2C2, 0xADADAD, 0x999999, 0x858585, 0x707070, 0x5C5C5C, 0x474747, 0x333333, 0x000000,
            0x00374A, 0x011D57, 0x11053B, 0x2E063D, 0x3C071B, 0x5C0701, 0x5A1C00, 0x583300, 0x563D00, 0x666100, 0x4F5504, 0x263E0F,
            0x004D65, 0x012F7B, 0x1A0A52, 0x450D59, 0x551029, 0x831100, 0x7B2900, 0x7A4A00, 0x785800, 0x8D8602, 0x6F760A, 0x38571A,
            0x016E8F, 0x0042A9, 0x2C0977, 0x61187C, 0x791A3D, 0xB51A00, 0xAD3E00, 0xA96800, 0xA67B01, 0xC4BC00, 0x9BA50E, 0x4E7A27,
            0x008CB4, 0x0056D6, 0x371A94, 0x7A219E, 0x99244F, 0xE22400, 0xDA5100, 0xD38301, 0xD19D01, 0xF5EC00, 0xC3D117, 0x669D34,
            0x00A1D8, 0x0061FE, 0x4D22B2, 0x982ABC, 0xB92D5D, 0xFF4015, 0xFF6A00, 0xFFAB01, 0xFDC700, 0xFEFB41, 0xD9EC37, 0x76BB40,
            0x01C7FC, 0x3A87FE, 0x5E30EB, 0xBE38F3, 0xE63B7A, 0xFF6250, 0xFF8648, 0xFEB43F, 0xFECB3E, 0xFFF76B, 0xE4EF65, 0x96D35F,
            0x52D6FC, 0x74A7FF, 0x864FFE, 0xD357FE, 0xEE719E, 0xFF8C82, 0xFFA57D, 0xFFC777, 0xFFD977, 0xFFF994, 0xEAF28F, 0xB1DD8B,
            0x93E3FD, 0xA7C6FF, 0xB18CFE, 0xE292FE, 0xF4A4C0, 0xFFB5AF, 0xFFC5AB, 0xFFD9A8, 0xFEE4A8, 0xFFFBB9, 0xF2F7B7, 0xCDE8B5,
            0xCBF0FF, 0xD3E2FF, 0xD9C9FE, 0xEFCAFF, 0xF9D3E0, 0xFFDBD8, 0xFFE2D6, 0xFFECD4, 0xFFF2D5, 0xFEFCDD, 0xF7FADB, 0xDFEED4,
    ]

    var body: some View {
        GeometryReader { proxy in
            let cell = CGSize(width: proxy.size.width / 12, height: proxy.size.height / 10)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for (index, hex) in Self.colors.enumerated() {
                        // Each a little under the next: no line is seen between them.
                        let place = CGRect(x: CGFloat(index % 12) * cell.width, y: CGFloat(index / 12) * cell.height, width: cell.width + 0.5, height: cell.height + 0.5)
                        context.fill(Path(place), with: .color(Components(hex).color))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                if let index = Self.colors.firstIndex(of: hex) {
                    RoundedRectangle(cornerRadius: 2).strokeBorder(.white, lineWidth: 3)
                        .frame(width: cell.width + 2, height: cell.height + 2)
                        .shadow(color: .black.opacity(0.2), radius: 2)
                        .offset(x: CGFloat(index % 12) * cell.width - 1, y: CGFloat(index / 12) * cell.height - 1)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let column = min(max(Int(drag.location.x / cell.width), 0), 11), row = min(max(Int(drag.location.y / cell.height), 0), 9)
                choose(Self.colors[12 * row + column])
            })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Color grid"))
    }
}

/// The hues from the top to the bottom, from white to them to black.
private struct ColorSpectrum: View {
    var color: Components
    var choose: (Components) -> Void

    /// How much of the hue there is, from an edge to the middle.
    private static let share: [(CGFloat, Double)] = [(0, 0), (0.1, 0.1), (0.25, 0.4), (0.4, 0.8), (0.5, 1)]

    private static func amount(_ x: CGFloat) -> Double {
        guard let next = share.firstIndex(where: { $0.0 >= x }), next > 0 else { return x <= 0 ? 0 : 1 }
        let (from, to) = (share[next - 1], share[next])
        return from.1 + (to.1 - from.1) * Double((x - from.0) / (to.0 - from.0))
    }

    private static func place(_ amount: Double) -> CGFloat {
        guard let next = share.firstIndex(where: { $0.1 >= amount }), next > 0 else { return amount <= 0 ? 0 : 0.5 }
        let (from, to) = (share[next - 1], share[next])
        return from.0 + (to.0 - from.0) * CGFloat((amount - from.1) / (to.1 - from.1))
    }

    private static func color(at place: UnitPoint, opacity: Double) -> Components {
        let hue = min(max(Double(place.y), 0), 1) * 6, x = min(max(place.x, 0), 1)
        let white = x < 0.5 ? 1 - amount(x) : 0, light = x > 0.5 ? amount(1 - x) : 1
        func part(_ center: Double) -> Double {
            let far = min(abs(hue - center), 6 - abs(hue - center))
            return (white + (1 - white) * min(max(2 - far, 0), 1)) * light
        }
        return Components(red: part(0), green: part(2), blue: part(4), opacity: opacity)
    }

    private var place: UnitPoint {
        let high = max(color.red, color.green, color.blue), low = min(color.red, color.green, color.blue), range = high - low
        guard range > 0 else { return UnitPoint(x: high > 0.5 ? 0 : 1, y: 0) }
        let sector = high == color.red ? (color.green - color.blue) / range : high == color.green ? 2 + (color.blue - color.red) / range : 4 + (color.red - color.green) / range
        let hue = (sector < 0 ? sector + 6 : sector) / 6
        return UnitPoint(x: high < 1 ? 1 - Self.place(high) : Self.place(range / high), y: CGFloat(hue))
    }

    var body: some View {
        GeometryReader { proxy in
            let place = place
            ZStack(alignment: .topLeading) {
                ZStack {
                    LinearGradient(colors: (0 ... 12).map { Self.color(at: UnitPoint(x: 0.5, y: CGFloat($0) / 12), opacity: 1).color }, startPoint: .top, endPoint: .bottom)
                    LinearGradient(
                        stops: Self.share.map { Gradient.Stop(color: .white.opacity(1 - $0.1), location: $0.0) }
                            + Self.share.reversed().map { Gradient.Stop(color: .black.opacity(1 - $0.1), location: 1 - $0.0) },
                        startPoint: .leading, endPoint: .trailing
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                ColorKnob(color: color.opaque).position(x: place.x * proxy.size.width, y: place.y * proxy.size.height)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                choose(Self.color(at: UnitPoint(x: drag.location.x / proxy.size.width, y: drag.location.y / proxy.size.height), opacity: color.opacity))
            })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Color spectrum"))
    }
}

private struct ColorKnob: View {
    var color: Color

    var body: some View {
        Circle().fill(color)
            .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
            .frame(width: 30, height: 30)
            .shadow(color: .black.opacity(0.2), radius: 2)
    }
}

/// A slider over what it chooses among.
private struct ColorTrack: View {
    var name: String
    var colors: [Color]
    var hasBoard = false
    var knob: Color
    var value: Double
    var choose: (Double) -> Void

    var body: some View {
        GeometryReader { proxy in
            // The knob keeps in the track's round ends.
            let room = max(proxy.size.width - 36, 1)
            ZStack(alignment: .leading) {
                ZStack {
                    if hasBoard {
                        Color.white
                        Canvas { context, size in
                            for row in 0 ..< 3 {
                                for column in stride(from: row % 2, to: Int(size.width / 12) + 1, by: 2) {
                                    context.fill(Path(CGRect(x: 12 * CGFloat(column), y: 12 * CGFloat(row), width: 12, height: 12)), with: .color(Color(white: 0.84)))
                                }
                            }
                        }
                    }
                    LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
                }
                .clipShape(Capsule())
                ColorKnob(color: knob).offset(x: 3 + room * CGFloat(value))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in choose(min(max(Double((drag.location.x - 18) / room), 0), 1)) })
        }
        .frame(height: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: "\(Int((value * 100).rounded()))%"))
    }
}
#endif
