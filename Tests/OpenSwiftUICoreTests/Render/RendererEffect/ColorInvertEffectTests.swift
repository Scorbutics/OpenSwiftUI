//
//  ColorInvertEffectTests.swift
//  OpenSwiftUICoreTests

import Foundation
@testable import OpenSwiftUICore
import Testing

@MainActor
struct ColorInvertEffectTests {
    @Test
    func itInvertsWhatIsDrawn() {
        guard case let .filter(filter) = _ColorInvertEffect().effectValue(size: .zero), case .colorInvert = filter else {
            Issue.record("Expected the colorInvert filter")
            return
        }
    }
}
