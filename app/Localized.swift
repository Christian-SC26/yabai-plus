import Foundation

private let isRussian = Locale.preferredLanguages.first?.hasPrefix("ru") ?? false

// NOTE: the program is a single file without resources, so both languages are in the code, next to each other.
nonisolated func localized(_ english: String, _ russian: String) -> String {
    isRussian ? russian : english
}
