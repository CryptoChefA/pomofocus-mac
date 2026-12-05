import Foundation

/// Finishing a list name as you type, like a search box: "Hist" suggests "History", so you
/// add to the list you have instead of making a second one.
enum ListCompletion {
    /// The name to suggest for what's typed: the shortest list name that starts with it.
    /// Nothing once the typed name is already a list, so "History" doesn't offer "History essay".
    static func suggestion(for typed: String, among names: [String]) -> String? {
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty, existing(typed, among: names) == nil else { return nil }
        return names
            .filter { !(remainder(of: $0, after: typed) ?? "").isEmpty }
            .min { $0.count < $1.count }
    }

    /// The first of `candidates`, in the order given, that starts with what's typed.
    /// Nothing once what's typed is already one of them.
    static func firstSuggestion(for typed: String, among candidates: [String]) -> String? {
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty, existing(typed, among: candidates) == nil else { return nil }
        return candidates.first { !(remainder(of: $0, after: typed) ?? "").isEmpty }
    }

    /// What's left of `name` after `typed`, or nil when `name` doesn't start with it.
    /// Case and accents don't matter, so "cafe" finishes "Café au lait".
    static func remainder(of name: String, after typed: String) -> String? {
        guard !typed.isEmpty,
              let range = name.range(of: typed, options: [.caseInsensitive, .diacriticInsensitive, .anchored])
        else { return nil }
        return String(name[range.upperBound...])
    }

    /// The index of the list already called what's typed, ignoring case and outer spaces.
    static func existing(_ typed: String, among names: [String]) -> Int? {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        return names.firstIndex { $0.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    /// Lists to show under the field, by index: names that start with what's typed, then
    /// names with a later word that does.
    static func matches(for typed: String, among names: [String], limit: Int = 5) -> [Int] {
        let query = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let starts = names.indices.filter { remainder(of: names[$0], after: query) != nil }
        let words = names.indices.filter { index in
            !starts.contains(index) && names[index]
                .split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "_" || $0 == "/" })
                .dropFirst()
                .contains { remainder(of: String($0), after: query) != nil }
        }
        return Array((starts + words).prefix(limit))
    }
}
