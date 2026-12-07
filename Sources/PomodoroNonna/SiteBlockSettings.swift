import AppKit
import SwiftUI

/// Settings → Site blocking: the switch, the list, and what macOS needs to allow.
struct SiteBlockSettingsCard: View {
    @State private var typed = ""
    @State private var invalid = false
    private var blocker: SiteBlocker { SiteBlocker.shared }

    var body: some View {
        SettingsCard(title: "Site blocking", icon: "hand.raised",
                     summary: blocker.enabled ? "\(blocker.sites.count) \(blocker.sites.count == 1 ? "site" : "sites")" : "Off") {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Block sites during focus")
                        .font(.system(size: 12, weight: .medium))
                    Text("Turns these sites away while a focus block is under way")
                        .font(.system(size: 10))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
                Spacer(minLength: 12)
                Toggle("Block sites during focus", isOn: Binding(get: { blocker.enabled }, set: { blocker.enabled = $0 }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            if blocker.enabled {
                Divider().overlay(NonnaTheme.line)
                list
                addRow
                suggestions
                Divider().overlay(NonnaTheme.line)
                access
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 4) {
            if blocker.sites.isEmpty {
                Text("No sites yet.")
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            ForEach(blocker.sites, id: \.self) { site in
                HStack {
                    Text(site)
                        .font(.system(size: 12))
                    Spacer()
                    Button {
                        blocker.remove(site)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(NonnaTheme.secondaryInk)
                    }
                    .buttonStyle(.plain)
                    .help("Remove \(site)")
                    .accessibilityLabel("Remove \(site)")
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 10)
                .background(NonnaTheme.sunken, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
    }

    private var addRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TextField("Add a site, like youtube.com", text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                Button("Add", action: add)
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if invalid {
                Text("That isn't a site. Try something like youtube.com or reddit.com/r/all.")
                    .font(.system(size: 10))
                    .foregroundStyle(NonnaTheme.alert)
            }
        }
    }

    private func add() {
        invalid = !blocker.add(typed)
        if !invalid { typed = "" }
    }

    @ViewBuilder private var suggestions: some View {
        let left = SiteBlocking.suggestions.filter { !blocker.sites.contains($0) }
        if !left.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(left, id: \.self) { site in
                    Button {
                        blocker.add(site)
                    } label: {
                        Label(site, systemImage: "plus")
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(NonnaTheme.raisedPaper, in: Capsule())
                            .overlay { Capsule().stroke(NonnaTheme.line, lineWidth: 0.8) }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var access: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Works in Safari, Chrome, Arc, Brave, Edge and Vivaldi. Firefox doesn't let other apps see its tabs. macOS asks once for each browser.")
                .font(.system(size: 10))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if !blocker.refused.isEmpty {
                Text("\(blocker.refused.sorted().formatted(.list(type: .and))) said no. Turn Pomofocus on for it in System Settings, Privacy & Security, Automation.")
                    .font(.system(size: 10))
                    .foregroundStyle(NonnaTheme.alert)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Button("Ask Open Browsers Now") { blocker.askForAccess() }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                if !blocker.refused.isEmpty {
                    Button("Open Automation Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                }
            }
        }
    }
}
