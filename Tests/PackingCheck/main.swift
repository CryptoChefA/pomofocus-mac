import Foundation

// Checks that widgets on the Progress board line up: no overlaps, level rows and no thin gaps.

func check(_ ok: Bool, _ what: String) {
    if !ok { FileHandle.standardError.write(Data("FAIL: \(what)\n".utf8)); exit(1) }
}

let steps = 12
typealias Item = WidgetPacking.Item
func item(_ columns: Int, _ rows: Int) -> Item { Item(id: UUID(), columns: columns, rows: rows) }
func lay(_ items: [Item], columns: Int = 4) -> [GridSlot] {
    let slots = WidgetPacking.pack(items, columns: columns, steps: steps)
    return items.map { slots[$0.id]! }
}
func overlaps(_ slots: [GridSlot]) -> Bool {
    slots.indices.contains { a in slots.indices.contains { b in
        a < b && slots[a].column < slots[b].column + slots[b].columns && slots[b].column < slots[a].column + slots[a].columns
            && slots[a].row < slots[b].bottom && slots[b].row < slots[a].bottom
    } }
}
/// Gaps between a widget and the next thing under it that are too short for any widget.
func thinGaps(_ slots: [GridSlot]) -> Int {
    let end = slots.map(\.bottom).max() ?? 0
    return slots.filter { slot in
        let under = slots.filter { $0.row >= slot.bottom && $0.column < slot.column + slot.columns && slot.column < $0.column + $0.columns }.map(\.row).min() ?? end
        return under > slot.bottom && under - slot.bottom < steps
    }.count
}

// The case from a real board: two small tiles beside a card a little taller than both.
let beside = lay([item(1, 12), item(2, 26), item(1, 12), item(2, 30)], columns: 3)
check(beside[2].bottom == 26, "a short stack grows to meet the card beside it (got \(beside[2].bottom))")
check(beside[0].rows == 13 && beside[2].rows == 13, "and its tiles share the extra evenly (got \(beside[0].rows), \(beside[2].rows))")
check(beside[3].row == 26, "so the next row starts on that line")

let pair = lay([item(2, 28), item(2, 31), item(2, 20), item(2, 20)])
check(pair[0].bottom == 31 && pair[1].bottom == 31, "two cards side by side end together")
check(pair[2].row == 31 && pair[3].row == 31, "and the two under them start together")

let tall = lay([item(1, 12), item(2, 23), item(1, 12)], columns: 3)
check(tall[1].bottom == 24 && tall[2].row == 12, "a card a touch shorter than two tiles still leaves room for the second")

let row = lay([item(1, 12), item(1, 12), item(2, 12)])
check(row.allSatisfy { $0.row == 0 && $0.rows == 12 }, "widgets that already line up don't change")
check(lay([item(2, 24), item(1, 12)])[1].rows == 12, "a gap big enough for a widget stays open")
check(lay([item(4, 30), item(2, 12)], columns: 2).allSatisfy { $0.columns == 2 }, "wide widgets fit a narrow window")

// Lots of boards: never an overlap or a thin gap, at every width.
var seed: UInt64 = 7
func random(_ upper: Int) -> Int { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int((seed >> 33) % UInt64(upper)) }
for _ in 0..<1_500 {
    let items = (0..<(1 + random(14))).map { _ -> Item in
        let columns = [1, 2, 2, 4][random(4)]
        return item(columns, columns == 1 ? 12 : [12, 18 + random(30)][random(2)])
    }
    for columns in [1, 2, 4] {
        let slots = lay(items, columns: columns)
        check(!overlaps(slots), "no two widgets overlap")
        check(thinGaps(slots) == 0, "no thin gaps")
        check(zip(items, slots).allSatisfy { $0.rows <= $1.rows }, "no widget is cut shorter than it needs")
    }
}
print("Packing checks passed")
