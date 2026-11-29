import SwiftUI

/// A tiny piece of view state (hover, drop highlight). Used instead of `@State`,
/// which needs a compiler plugin that the command-line tools don't ship.
final class Flag: ObservableObject {
    @Published var on = false
}
