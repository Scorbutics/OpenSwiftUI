//
//  QuartzCoreShims.swift
//  OpenSwiftUICore

#if !(canImport(QuartzCore) && canImport(Darwin))
public import Foundation

// MARK: - CAPresentationModifierGroup

open class CAPresentationModifierGroup: NSObject {}

// MARK: - CAPresentationModifier

open class CAPresentationModifier: NSObject {}

#endif
