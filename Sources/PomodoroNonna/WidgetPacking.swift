import Foundation

/// Where a widget sits on the grid, in cells.
struct GridSlot: Equatable {
    var column: Int
    var row: Int
    var columns: Int
    var rows: Int
    var bottom: Int { row + rows }
}

/// Lays widgets out on the Progress board. Plain data in, plain data out, checked by
/// Tests/PackingCheck.
enum WidgetPacking {
    /// A widget's width in columns and height in steps.
    struct Item: Equatable {
        let id: UUID
        var columns: Int
        var rows: Int
    }

    /// Each widget, in order, takes the first place it fits, scanning rows top to bottom, so
    /// a small widget later in the list fills a gap left beside a bigger one.
    ///
    /// Cards are as tall as what's in them, so neighbours rarely end level by themselves. A
    /// widget that ends a little short of one nearby grows to meet it, before anything goes
    /// underneath, so the next row starts on one line. Gaps too small for any widget are
    /// filled at the end. `steps` is the height of the smallest widget.
    static func pack(_ items: [Item], columns: Int, steps: Int) -> [UUID: GridSlot] {
        var slots: [GridSlot] = []

        /// The first row at or below `row` that something occupies in these columns.
        func nextTaken(under slot: GridSlot) -> Int? {
            slots.filter { $0.row >= slot.bottom && $0.column < slot.column + slot.columns && slot.column < $0.column + $0.columns }
                .map(\.row).min()
        }
        func grow(_ index: Int, to bottom: Int) {
            guard bottom > slots[index].bottom, nextTaken(under: slots[index]).map({ $0 >= bottom }) ?? true else { return }
            slots[index].rows = bottom - slots[index].row
        }

        for item in items {
            let width = min(item.columns, columns), height = max(1, item.rows)
            func place() -> GridSlot {
                var row = 0
                while true {
                    for column in 0...(columns - width) {
                        let slot = GridSlot(column: column, row: row, columns: width, rows: height)
                        if !slots.contains(where: { overlap($0, slot) }) { return slot }
                    }
                    row += 1
                }
            }
            slots.append(place())
            let new = slots.count - 1
            // Meet a neighbour that ends a little lower, then bring up the ones that end a little
            // higher. Half a small widget at most: past that, another may still fit in the gap.
            if let lower = slots.map(\.bottom).filter({ $0 > slots[new].bottom && $0 - slots[new].bottom <= steps / 2 }).max() {
                grow(new, to: lower)
            }
            let line = slots[new].bottom
            for index in slots.indices where index != new && line - slots[index].bottom <= steps / 2 { grow(index, to: line) }
        }

        // What's left over and too small to hold a widget.
        let end = slots.map(\.bottom).max() ?? 0
        for index in slots.indices.sorted(by: { slots[$0].bottom > slots[$1].bottom }) {
            let limit = nextTaken(under: slots[index]) ?? end
            if limit - slots[index].bottom < steps { grow(index, to: limit) }
        }
        evenOut(&slots, items: items)
        return Dictionary(zip(items.map(\.id), slots), uniquingKeysWith: { first, _ in first })
    }

    private static func overlap(_ a: GridSlot, _ b: GridSlot) -> Bool {
        a.column < b.column + b.columns && b.column < a.column + a.columns && a.row < b.bottom && b.row < a.bottom
    }

    /// Widgets of one size stacked on each other share any extra height, rather than the
    /// bottom one taking it all. Left alone where a widget beside them ends on the same line.
    private static func evenOut(_ slots: inout [GridSlot], items: [Item]) {
        func below(_ index: Int) -> Int? {
            slots.indices.first {
                slots[$0].row == slots[index].bottom && slots[$0].column == slots[index].column
                    && slots[$0].columns == slots[index].columns && items[$0].rows == items[index].rows
            }
        }
        let tops = Set(slots.indices).subtracting(slots.indices.compactMap(below))
        for top in tops.sorted() {
            var stack = [top]
            while let next = below(stack.last!) { stack.append(next) }
            guard stack.count > 1, Set(stack.map { slots[$0].rows }).count > 1 else { continue }
            let lines = Set(stack.dropFirst().map { slots[$0].row })
            let others = slots.indices.filter { !stack.contains($0) }
            guard !others.contains(where: { lines.contains(slots[$0].row) || lines.contains(slots[$0].bottom) }) else { continue }
            let total = stack.reduce(0) { $0 + slots[$1].rows }
            var row = slots[top].row
            for (place, index) in stack.enumerated() {
                let rows = total / stack.count + (place < total % stack.count ? 1 : 0)
                slots[index].row = row
                slots[index].rows = rows
                row += rows
            }
        }
    }
}
