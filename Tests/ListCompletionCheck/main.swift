import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

let lists = ["History", "History essay", "Chemistry", "Math 101", "Café shifts", "Art history"]

check(ListCompletion.suggestion(for: "HIST", among: lists) == "History", "typing HIST suggests History, the shortest match")
check(ListCompletion.remainder(of: "History", after: "HIST") == "ory", "the grey part is what's left after the typed letters")
check(ListCompletion.suggestion(for: "History", among: lists) == nil, "a name that is already a list suggests nothing more")
check(ListCompletion.suggestion(for: "History e", among: lists) == "History essay", "typing on past a list name finds the longer one")
check(ListCompletion.suggestion(for: "math 1", among: lists) == "Math 101", "case doesn't matter and spaces are kept")
check(ListCompletion.suggestion(for: "cafe", among: lists) == "Café shifts", "accents don't matter")
check(ListCompletion.suggestion(for: "", among: lists) == nil, "nothing typed, nothing suggested")
check(ListCompletion.suggestion(for: "  ", among: lists) == nil, "spaces alone suggest nothing")
check(ListCompletion.suggestion(for: "story", among: lists) == nil, "only the start of a name is finished")
check(ListCompletion.suggestion(for: "Bio", among: lists) == nil, "no list, no suggestion")
check(ListCompletion.suggestion(for: "Chemistry", among: lists) == nil, "an exact name has nothing left to add")

check(ListCompletion.existing(" history ", among: lists) == 0, "an existing name is found ignoring case and outer spaces")
check(ListCompletion.existing("Hist", among: lists) == nil, "part of a name is not an existing list")

check(ListCompletion.matches(for: "hist", among: lists) == [0, 1, 5], "matches: names that start with it, then later words")
check(ListCompletion.matches(for: "", among: lists).isEmpty, "no matches for an empty field")
check(ListCompletion.matches(for: "h", among: lists, limit: 2).count == 2, "matches stop at the limit")

let focus = ["Read chapter 4", "History", "Read notes", "Reading log"]
check(ListCompletion.firstSuggestion(for: "rea", among: focus) == "Read chapter 4", "the focus box takes the first match in order, not the shortest")
check(ListCompletion.firstSuggestion(for: "hist", among: focus) == "History", "the focus box finishes list names too")
check(ListCompletion.firstSuggestion(for: "read notes", among: focus) == nil, "nothing more once it matches exactly")
check(ListCompletion.firstSuggestion(for: "", among: focus) == nil, "an empty focus box suggests nothing")

print("List completion checks passed")
