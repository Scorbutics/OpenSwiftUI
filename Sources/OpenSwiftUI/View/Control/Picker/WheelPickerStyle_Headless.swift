//
//  WheelPickerStyle_Headless.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition for platforms without UIPickerView

#if !canImport(Darwin)
@_spi(ForOpenSwiftUIOnly)
@_spi(Headless) import OpenSwiftUICore

// MARK: - WheelPicker

/// The options around the selected one, in a band, as UIPickerView shows them at rest.
struct WheelPicker<SelectionValue>: View where SelectionValue: Hashable {
    var configuration: PickerStyleConfiguration<SelectionValue>

    var body: some View {
        Group(subviews: configuration.content) { subviews in
            let index = subviews.base.tagIndex(configuration.$selection)
            WheelBand {
                WheelColumn(
                    count: subviews.count,
                    selected: index.wrappedValue ?? 0,
                    select: { index.wrappedValue = $0 }
                ) { row in
                    subviews[row]
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - WheelBand

/// The columns of a wheel over the band their selected rows are in.
struct WheelBand<Columns>: View where Columns: View {
    /// What the band keeps free at its sides.
    var margin: CGFloat = 9
    @ViewBuilder var columns: Columns

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(_light: Color(red: 118 / 255, green: 118 / 255, blue: 128 / 255, opacity: 0.08), dark: Color(red: 118 / 255, green: 118 / 255, blue: 128 / 255, opacity: 0.18)))
                .frame(height: 34)
                .padding(.horizontal, margin)
            columns
        }
        .frame(height: 216)
        .clipped()
    }
}

// MARK: - WheelRow

/// Where a wheel's rows are, by their distance from the selected one: on a cylinder seen from the front. Measured on
/// the date wheels of Milestones (motu's iOS recording, run 51697257631): the rows' digits, 14.8 points tall when flat.
private enum WheelRow {
    static let offset: [CGFloat] = [0, 31.7, 58.4, 77.9, 87.4]
    static let height: [CGFloat] = [1, 0.95, 0.735, 0.445, 0.12]
    static let width: [CGFloat] = [1, 1, 1, 0.985, 0.95]
    static let opacity: [Double] = [0.8, 0.35, 0.325, 0.19, 0.1]
    /// How far the rows of a column to the side are nearer to the middle than the band's, which is seen larger.
    static let lean: [CGFloat] = [0, 5.8, 7.2, 9.8, 13.6]
    /// What is left of a row that cannot be chosen.
    static let disabled: Double = 0.23
}

/// One wheel: its rows around the selected one. A finger that moves by a row turns it by one; a tapped row is chosen.
struct WheelColumn<Row>: View where Row: View {
    var count: Int
    var selected: Int
    /// After its last row the first comes again.
    var isCyclic = false
    /// What its rows keep free at its sides.
    var inset = EdgeInsets()
    var alignment: HorizontalAlignment = .center
    /// Which side of the picker's middle it is on, and how far: -1 ... 1.
    var side: CGFloat = 0
    var isEnabled: (Int) -> Bool = { _ in true }
    var select: (Int) -> Void
    @ViewBuilder var row: (Int) -> Row

    @State private var turned = 0

    var body: some View {
        ZStack {
            ForEach(shown, id: \.self) { distance in
                let step = abs(distance), index = index(distance)
                row(index)
                    .lineLimit(1)
                    .font(.system(size: distance == 0 ? 23.5 : 21))
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
                    .frame(height: 32)
                    .accessibilityHidden(distance != 0)
                    .opacity(WheelRow.opacity[step] * (isEnabled(index) ? 1 : WheelRow.disabled))
                    .scaleEffect(x: WheelRow.width[step], y: WheelRow.height[step])
                    .offset(x: -side * WheelRow.lean[step], y: distance < 0 ? -WheelRow.offset[step] : WheelRow.offset[step])
            }
        }
        .padding(inset)
        // What iOS says a wheel takes: 291 points, more than the 216 that are seen of it.
        .frame(height: 291)
        .accessibilityElement(children: .combine)
        .frame(height: 216)
        .contentShape(Rectangle())
        // Anywhere in the column: the row at that height.
        .onTapGesture { place in
            let y = place.y - 108
            func far(_ distance: Int) -> CGFloat { abs((distance < 0 ? -1 : 1) * WheelRow.offset[abs(distance)] - y) }
            if let distance = shown.min(by: { far($0) < far($1) }) { choose(index(distance)) }
        }
        .gesture(DragGesture(minimumDistance: 8)
            .onChanged { drag in
                let rows = Int((-drag.translation.height / 32).rounded())
                guard rows != turned, count > 0 else { return }
                let next = selected + rows - turned
                turned = rows
                choose(isCyclic ? index(next - selected) : min(max(next, 0), count - 1))
            }
            .onEnded { _ in turned = 0 })
    }

    private var shown: [Int] {
        (-4 ... 4).filter { isCyclic ? count > 0 : (0 ..< count).contains(selected + $0) }
    }

    private func index(_ distance: Int) -> Int {
        guard isCyclic else { return selected + distance }
        return ((selected + distance) % count + count) % count
    }

    private func choose(_ index: Int) {
        if isEnabled(index), index != selected { select(index) }
    }
}
#endif
