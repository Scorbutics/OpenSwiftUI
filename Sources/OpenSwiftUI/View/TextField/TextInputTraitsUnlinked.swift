//
//  TextInputTraitsUnlinked.swift
//  OpenSwiftUI
//
//  Status: API only. Where UIKit is not there to take them, the text input traits the phone's
//  modifiers name (UIKeyboardType, UITextContentType, UITextAutocapitalizationType, as UIKit's public
//  documentation declares them) and the modifiers that set them, for the keyboard a headless host
//  draws (HeadlessKeyboardView.swift). They change nothing else drawn (motu oracle, capture 50331892333, ApiCases View.keyboardType(_:),
//  View.textContentType(_:), View.autocapitalization(_:): the field laid out as without them).

#if !(canImport(UIKit) && canImport(Darwin))
public import OpenSwiftUICore

/// The type of keyboard to display for a given text-based view.
public enum UIKeyboardType: Int, Sendable {
    case `default` = 0
    case asciiCapable = 1
    case numbersAndPunctuation = 2
    case URL = 3
    case numberPad = 4
    case phonePad = 5
    case namePhonePad = 6
    case emailAddress = 7
    case decimalPad = 8
    case twitter = 9
    case webSearch = 10
    case asciiCapableNumberPad = 11

    public static var alphabet: UIKeyboardType { .asciiCapable }
}

/// The autocapitalization behavior applied during text editing.
public enum UITextAutocapitalizationType: Int, Sendable {
    case none = 0
    case words = 1
    case sentences = 2
    case allCharacters = 3
}

/// The semantic meaning for a text-entry area.
public struct UITextContentType: RawRepresentable, Hashable, Sendable {
    public var rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public static let name = UITextContentType("name")
    public static let namePrefix = UITextContentType("namePrefix")
    public static let givenName = UITextContentType("givenName")
    public static let middleName = UITextContentType("middleName")
    public static let familyName = UITextContentType("familyName")
    public static let nameSuffix = UITextContentType("nameSuffix")
    public static let nickname = UITextContentType("nickname")
    public static let jobTitle = UITextContentType("jobTitle")
    public static let organizationName = UITextContentType("organizationName")
    public static let location = UITextContentType("location")
    public static let fullStreetAddress = UITextContentType("fullStreetAddress")
    public static let streetAddressLine1 = UITextContentType("streetAddressLine1")
    public static let streetAddressLine2 = UITextContentType("streetAddressLine2")
    public static let addressCity = UITextContentType("addressCity")
    public static let addressState = UITextContentType("addressState")
    public static let addressCityAndState = UITextContentType("addressCityAndState")
    public static let sublocality = UITextContentType("sublocality")
    public static let countryName = UITextContentType("countryName")
    public static let postalCode = UITextContentType("postalCode")
    public static let telephoneNumber = UITextContentType("telephoneNumber")
    public static let emailAddress = UITextContentType("emailAddress")
    public static let URL = UITextContentType("URL")
    public static let creditCardNumber = UITextContentType("creditCardNumber")
    public static let username = UITextContentType("username")
    public static let password = UITextContentType("password")
    public static let newPassword = UITextContentType("newPassword")
    public static let oneTimeCode = UITextContentType("oneTimeCode")
    public static let shipmentTrackingNumber = UITextContentType("shipmentTrackingNumber")
    public static let flightNumber = UITextContentType("flightNumber")
    public static let dateTime = UITextContentType("dateTime")
    public static let birthdate = UITextContentType("birthdate")
    public static let creditCardSecurityCode = UITextContentType("creditCardSecurityCode")
    public static let creditCardName = UITextContentType("creditCardName")
    public static let creditCardExpiration = UITextContentType("creditCardExpiration")
}

@available(OpenSwiftUI_v1_0, *)
extension View {
    // (Disfavored: a module that brings its own UIKit has these over its types.)

    /// Sets the keyboard type for this view.
    @_disfavoredOverload
    nonisolated public func keyboardType(_ type: UIKeyboardType) -> some View {
        _keyboardType(type.rawValue)
    }

    /// Sets whether to apply auto-capitalization to this view.
    @available(*, deprecated, renamed: "textInputAutocapitalization(_:)")
    @_disfavoredOverload
    nonisolated public func autocapitalization(_ style: UITextAutocapitalizationType) -> some View {
        _autocapitalization(style.rawValue)
    }

    /// Sets the text content type for this view, which the system uses to
    /// offer suggestions while the user enters text.
    @_disfavoredOverload
    nonisolated public func textContentType(_ textContentType: UITextContentType?) -> some View {
        self
    }
}
#endif
