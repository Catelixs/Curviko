import SwiftUI

/// `@State` is a macro in recent SDKs, and its plugin only ships with the full Xcode.
/// The alias uses the property wrapper directly, so the Command Line Tools are enough to build.
typealias ViewState = SwiftUI.State
/// The same, under the name the shared family files use.
typealias Local = SwiftUI.State
