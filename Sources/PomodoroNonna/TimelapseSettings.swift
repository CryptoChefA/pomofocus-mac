import SwiftUI

/// Settings → Study timelapse: the switch, camera access, and where the movies are.
struct TimelapseSettingsCard: View {
    private var timelapse: Timelapse { Timelapse.shared }
    @AppStorage(Timelapse.previewKey) private var showsPreview = true
    @AppStorage(Timelapse.listNamesKey) private var showsListNames = false
    @AppStorage(Timelapse.clockKey) private var showsClock = true
    @State private var confirmsDeleteAll = false

    var body: some View {
        SettingsCard(title: "Study timelapse", icon: "video", summary: timelapse.enabled ? "On" : "Off") {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Record a timelapse")
                        .font(.system(size: 12, weight: .medium))
                    Text("The camera keeps a frame every \(Int(Timelapse.secondsPerFrame)) seconds during focus blocks. Ending the session saves a 1080p video, about 20 seconds at most.")
                        .font(.system(size: 10))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Toggle("Record a timelapse", isOn: Binding(get: { timelapse.enabled }, set: { on in Task { await timelapse.setEnabled(on) } }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            if let problem = timelapse.problem {
                HStack(spacing: 10) {
                    Text(problem)
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.alert)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if problem == Timelapse.deniedMessage {
                        Button("Open Settings") { timelapse.openPrivacySettings() }
                            .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                    }
                }
            }
            if timelapse.enabled {
                Text("The camera light is on while a block runs, and off during breaks and pauses.")
                    .font(.system(size: 10))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                HStack(spacing: 12) {
                    Text("Show a preview on the Focus screen")
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 12)
                    Toggle("Show a preview on the Focus screen", isOn: $showsPreview)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show the time of day on videos")
                            .font(.system(size: 12, weight: .medium))
                        Text("The clock while you focus, and when you started and finished at the end.")
                            .font(.system(size: 10))
                            .foregroundStyle(NonnaTheme.secondaryInk)
                    }
                    Spacer(minLength: 12)
                    Toggle("Show the time of day on videos", isOn: $showsClock)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show list names on videos")
                            .font(.system(size: 12, weight: .medium))
                        Text("The list you're working on, and your top list at the end.")
                            .font(.system(size: 10))
                            .foregroundStyle(NonnaTheme.secondaryInk)
                    }
                    Spacer(minLength: 12)
                    Toggle("Show list names on videos", isOn: $showsListNames)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
            Label("Videos are saved only on this Mac, in a private Pomofocus folder that only your account can open. Pomofocus never uploads them. A video leaves this Mac only when you share or save a copy.",
                  systemImage: "lock")
                .font(.system(size: 10))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if timelapse.enabled || !timelapse.movies.isEmpty {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keep videos")
                            .font(.system(size: 12, weight: .medium))
                        Text(timelapse.keepDays == 0 ? "Older videos stay until you delete them." : "Older videos move to the Trash.")
                            .font(.system(size: 10))
                            .foregroundStyle(NonnaTheme.secondaryInk)
                    }
                    Spacer(minLength: 12)
                    Picker("Keep videos", selection: Binding(get: { timelapse.keepDays }, set: { timelapse.keepDays = $0 })) {
                        Text("Forever").tag(0)
                        Text("For a year").tag(365)
                        Text("For 3 months").tag(90)
                        Text("For a month").tag(30)
                        Text("For a week").tag(7)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                HStack(spacing: 8) {
                    Text(timelapse.storageText)
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .monospacedDigit()
                    Spacer(minLength: 8)
                    Button("Show Timelapses") { timelapse.goTo = .gallery }
                        .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                    Button("Delete All…") { confirmsDeleteAll = true }
                        .buttonStyle(NonnaButtonStyle(prominent: false, compact: true))
                        .disabled(timelapse.movies.isEmpty)
                }
            }
        }
        .onAppear { timelapse.refreshMovies() }
        .confirmationDialog("Move all \(timelapse.movies.count) timelapses to the Trash?", isPresented: $confirmsDeleteAll) {
            Button("Move to Trash", role: .destructive) { timelapse.trashAll() }
        } message: {
            Text("You can put them back from the Trash until it's emptied.")
        }
    }
}
