import AppKit
import SwiftUI

/// A single-line field that shows the rest of a suggestion in grey after what you've typed,
/// like a search box. Tab, or → at the end of the text, takes the suggestion.
/// AppKit underneath, because SwiftUI's TextField gives Tab to the next field first.
struct CompletingField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var font: NSFont = .systemFont(ofSize: 13)
    /// The whole text to suggest for what's typed, or nil for none.
    var suggest: (String) -> String?
    var focusOnAppear = false
    var onSubmit: () -> Void = {}
    /// Escape; nil leaves it to the sheet or window.
    var onEscape: (() -> Void)?
    /// Called with the whole text after Tab takes a suggestion.
    var onAccept: ((String) -> Void)?
    var onFocusChange: ((Bool) -> Void)?
    var textColor: Color?
    var isEnabled = true
    /// Return and Escape also leave the field.
    var resignsOnSubmit = false
    /// Raise it to put the caret in the field, for clicks on the space around it.
    var focusRequest = 0

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> GhostTextField {
        let field = GhostTextField()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = context.coordinator
        field.focusOnAppear = focusOnAppear
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.stringValue = text
        style(field)
        return field
    }

    func updateNSView(_ field: GhostTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if focusRequest != context.coordinator.focusRequest {
            context.coordinator.focusRequest = focusRequest
            if field.currentEditor() == nil, field.isEnabled { field.window?.makeFirstResponder(field) }
        }
        style(field)
        context.coordinator.refreshGhost(field)
    }

    private func style(_ field: GhostTextField) {
        field.font = font
        field.textColor = NSColor(textColor ?? NonnaTheme.ink)
        field.isEnabled = isEnabled
        field.onFocusChange = onFocusChange
        field.ghostColor = NSColor(NonnaTheme.secondaryInk).withAlphaComponent(0.75)
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: font,
            .foregroundColor: NSColor(NonnaTheme.secondaryInk).withAlphaComponent(0.8),
        ])
        field.setAccessibilityPlaceholderValue(placeholder)
    }

    /// The grey part for `typed`: the suggestion minus what's already there.
    func ghost(for typed: String) -> String {
        guard let whole = suggest(typed) else { return "" }
        return ListCompletion.remainder(of: whole, after: typed) ?? ""
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: CompletingField
        var focusRequest: Int

        init(_ parent: CompletingField) {
            self.parent = parent
            focusRequest = parent.focusRequest
        }

        func refreshGhost(_ field: GhostTextField) {
            let ghost = parent.ghost(for: field.currentEditor()?.string ?? field.stringValue)
            if field.ghost != ghost {
                field.ghost = ghost
                field.setAccessibilityHelp(ghost.isEmpty ? nil : "Press Tab for \(parent.suggest(field.stringValue) ?? "")")
            }
            field.needsDisplay = true
        }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? GhostTextField else { return }
            parent.text = field.stringValue
            refreshGhost(field)
        }

        func controlTextDidEndEditing(_ note: Notification) {
            guard let field = note.object as? GhostTextField else { return }
            field.needsDisplay = true
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard let field = control as? GhostTextField else { return false }
            let atEnd = textView.selectedRange() == NSRange(location: (textView.string as NSString).length, length: 0)
            switch selector {
            case #selector(NSResponder.insertTab(_:)):
                return accept(field, in: textView)
            case #selector(NSResponder.moveRight(_:)), #selector(NSResponder.moveToEndOfLine(_:)),
                 #selector(NSResponder.moveToRightEndOfLine(_:)):
                return atEnd && accept(field, in: textView)
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                if parent.resignsOnSubmit { field.window?.makeFirstResponder(nil) }
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                guard parent.onEscape != nil || parent.resignsOnSubmit else { return false }
                parent.onEscape?()
                if parent.resignsOnSubmit { field.window?.makeFirstResponder(nil) }
                return true
            default:
                // The caret may move off the end, which hides the grey part.
                DispatchQueue.main.async { field.needsDisplay = true }
                return false
            }
        }

        /// Takes the suggestion: the field then holds the whole name, caret at the end.
        private func accept(_ field: GhostTextField, in textView: NSTextView) -> Bool {
            guard !field.ghost.isEmpty, let whole = parent.suggest(textView.string) else { return false }
            textView.string = whole
            textView.setSelectedRange(NSRange(location: (whole as NSString).length, length: 0))
            parent.text = whole
            refreshGhost(field)
            parent.onAccept?(whole)
            return true
        }
    }
}

/// Draws the grey remainder right after the last typed character, measured from the
/// field editor's own layout so it lines up at any font size.
final class GhostTextField: NSTextField {
    var ghost = ""
    var ghostColor = NSColor.tertiaryLabelColor
    var focusOnAppear = false
    var onFocusChange: ((Bool) -> Void)?

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocusChange?(true) }
        return became
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        onFocusChange?(false)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard focusOnAppear, let window else { return }
        focusOnAppear = false
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window === window else { return }
            window.makeFirstResponder(self)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !ghost.isEmpty, let font, let rect = ghostRect() else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: bounds).addClip()
        (ghost as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: ghostColor])
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Where the grey text goes, in this view's coordinates; nil when the caret isn't at
    /// the end or nothing is being edited.
    private func ghostRect() -> NSRect? {
        guard let editor = currentEditor() as? NSTextView,
              let layout = editor.layoutManager, let container = editor.textContainer else { return nil }
        let length = (editor.string as NSString).length
        guard length > 0, editor.selectedRange() == NSRange(location: length, length: 0) else { return nil }
        layout.ensureLayout(for: container)
        let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: 0, length: length), actualCharacterRange: nil)
        let used = layout.boundingRect(forGlyphRange: glyphs, in: container)
        let line = layout.lineFragmentRect(forGlyphAt: max(0, glyphs.upperBound - 1), effectiveRange: nil)
        let origin = editor.textContainerOrigin
        let inEditor = NSRect(x: used.maxX + origin.x, y: line.minY + origin.y, width: 4000, height: line.height)
        return editor.convert(inEditor, to: self)
    }
}

/// Lists that match what's typed, shown under a list-name field. Click one to use it;
/// the ✕ deletes it (after asking, as Delete list… does).
struct ListSuggestions: View {
    @Environment(AppModel.self) private var model
    let query: String
    let onPick: (FocusTask) -> Void
    @State private var hovered: UUID?

    var body: some View {
        let lists = model.tasks
        let matches = ListCompletion.matches(for: query, among: lists.map(\.name)).map { lists[$0] }
        if !matches.isEmpty {
            VStack(spacing: 0) {
                ForEach(matches) { list in
                    row(list)
                    if list.id != matches.last?.id {
                        Rectangle().fill(NonnaTheme.line.opacity(0.6)).frame(height: 0.8)
                    }
                }
            }
            .background(NonnaTheme.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(NonnaTheme.line, lineWidth: 0.8) }
        }
    }

    private func row(_ list: FocusTask) -> some View {
        let open = model.todos.filter { $0.listID == list.id && !$0.isDone }.count
        return HStack(spacing: 6) {
            Button { onPick(list) } label: {
                HStack(spacing: 10) {
                    Circle().fill(NonnaTheme.taskColor(for: list.colorHex)).frame(width: 8, height: 8)
                    Text(list.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(NonnaTheme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if open > 0 {
                        Text("\(open) to do")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(NonnaTheme.secondaryInk)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Use \(list.name)")

            Button { model.confirmDeleteList(list.id) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Delete \(list.name)")
            .accessibilityLabel("Delete \(list.name)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .frame(height: 34)
        .background(hovered == list.id ? NonnaTheme.raisedPaper : .clear)
        .onHover { hovered = $0 ? list.id : (hovered == list.id ? nil : hovered) }
    }
}
