//
//  PlatformImage.swift
//  OpenSwiftUI

#if (canImport(UIKit) && canImport(Darwin))
typealias PlatformImage = UIImage
#elseif (canImport(AppKit) && canImport(Darwin))
typealias PlatformImage = NSImage
#else
import Foundation
typealias PlatformImage = NSObject
#endif
