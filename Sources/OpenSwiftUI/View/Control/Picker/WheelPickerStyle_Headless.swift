//
//  WheelPickerStyle_Headless.swift
//  OpenSwiftUI
//
//  Status: OpenSwiftUI addition for platforms without UIPickerView

#if !canImport(Darwin)
@_spi(ForOpenSwiftUIOnly)
import OpenSwiftUICore

// MARK: - WheelPicker

/// The options around the selected one, in a band, as UIPickerView shows them at rest.
///
/// The wheel is drawn flat: its curve is not measured. An option is chosen by
/// tapping it.
struct WheelPicker<SelectionValue>: View where SelectionValue: Hashable {
    var configuration: PickerStyleConfiguration<SelectionValue>

    private static var rowHeight: CGFloat { 32 }

    private static var height: CGFloat { 216 }

    var body: some View {
        Group(subviews: configuration.content) { subviews in
            let index = subviews.base.tagIndex(configuration.$selection)
            let selected = index.wrappedValue ?? 0
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: Self.rowHeight)
                    .padding(.horizontal, 9)
                ForEach(rows(around: selected, count: subviews.count), id: \.self) { row in
                    let distance = row - selected
                    subviews[row]
                        .lineLimit(1)
                        .font(.system(size: 21))
                        .opacity(distance == 0 ? 1 : 0.5 / Double(abs(distance)))
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.rowHeight)
                        .contentShape(Rectangle())
                        .onTapGesture { index.wrappedValue = row }
                        .offset(y: CGFloat(distance) * Self.rowHeight)
                }
            }
            .frame(height: Self.height)
            .clipped()
        }
    }

    private func rows(around selected: Int, count: Int) -> [Int] {
        (selected - 3 ... selected + 3).filter { (0 ..< count).contains($0) }
    }
}
#endif
