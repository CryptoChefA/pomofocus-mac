# Pomofocus

Pomofocus is a free, open source Pomodoro timer for macOS, with tasks, breaks, session ratings and stats. Everything stays on your Mac. There is no account or subscription.

> Piano piano. One meaningful thing at a time.

**[Download for Mac](https://github.com/CryptoChefA/pomofocus-mac/releases/latest/download/Pomofocus.zip)** | **[Website](https://cryptochefa.github.io/pomofocus-mac/)** | macOS 14+ on Apple silicon, free and open source

![The Pomofocus focus screen: an analog dial, the current intention, and a day timeline of focus blocks and breaks](docs/assets/focus.jpg)

![Cinema mode on an ultrawide display](docs/assets/cinema.jpg)

## Install

1. [Download `Pomofocus.zip`](https://github.com/CryptoChefA/pomofocus-mac/releases/latest/download/Pomofocus.zip) and unzip it.
2. Drag **Pomofocus** into **Applications**.
3. The build isn't notarized by Apple, so macOS blocks the first launch. Open **System Settings → Privacy & Security** and choose **Open Anyway**, or run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Pomofocus.app
   ```

Or install it with [Homebrew](https://brew.sh) in one line, which also skips the Open Anyway step:

```sh
brew install --cask cryptochefa/tap/pomofocus
```

After installing, Pomofocus updates itself.

## What works today

- Native SwiftUI macOS app and menu-bar timer with a live progress ring and countdown
- A welcome with your name on launch and a short kind note under it (turn the note off in Settings)
- Names finish as you type, like a search box: in New list and in "What are you working on?", the rest of a list, task or earlier focus shows in grey and Tab takes it; New list shows matching lists, each with a delete button
- Four places: Focus, Tasks, Progress and Settings, in a sidebar that hides until the pointer reaches the window's left edge
- Progress: a Dashboard of stat widgets you drag in from a side panel, move, and resize (small to extra large) by hovering for the size picker or dragging a corner, with as many named dashboards as you like, an Everything dashboard with every widget (including Averages and Records), and Mood, History and Your plan tabs. The board rearranges into fewer columns in a narrow window
- Small, medium and large desktop and sidebar widgets with a live timer, a gold progress band, and buttons to start, pause, resume, skip a break or end a session
- Menu bar looks: the timer chip, three bars that empty as a block runs, your own icon, or Minimal (the time left or a percentage), in the menu bar's colour or any other
- A silent glow around the screen edges when a block or break ends, including over full-screen apps
- Control Center and menu bar buttons (macOS 26 and later): one that starts, pauses, resumes or moves on, whichever fits, and one that ends the session
- Spotlight and Siri: search Spotlight for Pomofocus, or say "Start focus in Pomofocus", to start, pause, resume, skip a break or end a session
- `pomofocus://start`, `pause`, `resume`, `toggle`, `next`, `end` and `skip-break` links for Shortcuts and scripts
- Low CPU: with a timer running, about 4% with the window in view and under 1% when it's hidden; the clock's roll runs in Core Animation, and hidden views stop redrawing
- Default Obsidian look: graphite surfaces and champagne accents
- Themes: Obsidian, Ivory (light), Midnight, Forest, Ember, Sakura, Layla (Tiffany baby pink), Écrin (jewel-box red and gold), Piano, Bespoke, Black Ice and London (Westminster across the Thames on a rainy night, drawn on the graphics chip, with optional rain and storm), Rings (true black, with a dial of three rings for the block, the daily goal and the blocks to a long rest), Match system (follows macOS light/dark), or a custom theme built from a base, a background, a focus colour and a break colour, with readable surfaces worked out for you. Match system, Black Ice, London and Layla are offered in a one-time tip after your first block, and with Rings at the top of Settings; More themes shows the rest
- Split focus workspace with an analog timer dial and a dark daily timeline
- Switch task partway through a focus block: type over what you're working on and press Return, or click Switch task (⇧⌘S, or from the menu bar) to pick what's next, and the timer keeps going. Fixing a typo or adding words only renames it. The time so far stays with the old task and the rest goes to the new one, in History, the day timeline and each task's total. It still counts as one block
- Cinema mode (⇧⌘F): a full-screen clock for wide and ultrawide displays with rolling digits, a minute tape and a drifting glow, plus your next calendar event under the clock ("Up next: … in 25 min, 3:00 PM"); keeps the display awake, Space pauses, → advances, Esc leaves
- Seven-day navigator with focus, break, and live-session blocks
- Break records with planned duration, actual duration, skipped status, and tracked overtime
- Custom focus, short-break, and long-break durations
- Pause, resume, finish early, abandon, automatic breaks, and open-ended overtime
- End session (⌘.) in every state, including breaks and the Next prompt: stops, keeps everything tracked and starts nothing new; Abandon asks before discarding
- Configurable overtime reminder chime, with Next to go to the upcoming break; once a block is 10 minutes over (5 or 15, or off, in Settings) the chime comes every 30 seconds
- Overtime alert: the time, status tag and menu-bar item flash red (steady red with Reduce Motion; can be turned off in Settings)
- Break-complete reminder, with Next to start the next focus block
- Skip break, which starts the next focus session right away
- Keep tasks simple (on by default): Tasks opens on Today with one Up next task and Start focusing, a new task needs only a name, hour totals and colour pickers are hidden, a nudge comes after five minutes of planning, and the day planner folds away while a block runs; turn it off in Settings for the full board
- Bring your work into Tasks: after updating, a one-time offer turns what you've timed (and your lists) into tasks; recent, repeated work is ticked, everything else is left for you to choose
- Updates during a block: the timer keeps counting through an in-app update, and What's New waits until the block ends
- Tasks: a New task button (⇧⌘N) asks what, which list, how long (15m to 3h) and when; or type straight into any list and press Return, and the app asks how long it will take
- All lists board: every list (a class, a project) as a card with its tasks underneath and an add line in each card; click a task to edit it, drag it onto another card to move it
- Today, Upcoming and Completed views, plus your own colour-coded lists with open counts and estimated time; renaming and archiving from the sidebar
- Paste a list: paste or type a whole list in plain text (bullets, checkboxes, and lines like “Chemistry:” that start a list) with a live preview, then add it all at once
- Start a focus block from any task; its focus time counts toward the task (“52m of 1h 40m”), the timer shows what you're working on, and the celebration lists what you checked off
- Lifetime focused hours and session count for every list
- Total focus time, distinct usage days, current streak, and longest streak
- Fourteen-day activity chart and twelve-week consistency heatmap
- Focus score: one number out of 100 for each day (time against your goal, finishing what you start, few pauses, breaks back on time, your longest unbroken stretch), with a 7-day comparison; click it at any size to see how many points each part lost, biggest first, and what would raise it
- Away guard: if a timer runs over and you leave the Mac (no keyboard or mouse for 10 minutes, sleep, lock, or the app closed), it pauses as of when you left, so a forgotten timer doesn't record hours of overtime; "I was here" counts the time anyway; old runaway timers can be trimmed from Progress
- Clickable dashboard metrics with 7, 30 and 90-day detail views: rolling trends, outcome distributions, task allocation, time-of-day patterns and metric definitions
- Insights with a 7, 30, 90-day or all-time range: week-over-week trend, six-month totals, daily goal hit rate, focus by hour and weekday, rating by task and start hour, completion rate, focus-to-break ratio, skipped breaks, and overtime trend
- Read-only calendar overlay on the day timeline through EventKit, so any account added to macOS (Google included) appears behind your sessions, with a per-calendar picker and Start focus from an event
- Intention for each focus block
- Your peak hours in Progress: the best two-hour stretch by blocks finished and how they felt, named only when it's clearly ahead and has at least 6 blocks, and the toughest stretch
- Study together: friends in the same room join one group over encrypted Bluetooth and peer-to-peer Wi-Fi, offline and with no account or server, and everyone's timer follows the host's, breaks included; only the timer and a first name are shared. Friends anywhere can join an online group with its 8-character code instead; it goes through a small relay that can't read what passes through it (see Privacy). The host can send a join link (a page on the Pomofocus site that opens the app with the code ready; the code sits after the #, so the site never receives it) and set a group goal, with everyone's focus in the group added up toward it. When the host ends the session, everyone gets the celebration, and History notes who you studied with
- Awards: 30 medals in four series (hours, streaks, moments and feats), drawn in code, from common silver to legendary opal. Past work counts the first time you open the app. A new award spins in with fireworks after the block that earned it, and the Awards tab in Progress shows every medal, when you earned it, and this month's challenge, set from your last three months
- A short block after time away: after 3 or more full days away, the Focus screen offers a 10 minute first block. It's offered once, and only without a focus plan, which shortens the first blocks back by itself.
- Ranks: a minute of focus is a point, and finishing the block adds 20%. Ten blocks place you (Gold V at most), then you climb Copper, Bronze, Silver, Gold, Platinum, Emerald and Diamond, five divisions each, to Champion. Seasons last four months. Days off cost nothing, and time past 6 hours in a day counts for less, then nothing after 8. Click the emblem on the Focus screen for the full view, which also compares your last four weeks with the study hours 227,524 college students reported in the National Survey of Student Engagement (2024 and 2025). Your crew sees your rank beside your name. The summary at the end of a session shows the points it earned and about how much focus is left to the next rank. Turn ranks off in Settings; packs have their own switch.
- Packs: every 25 minutes of focus is one chance at a pack, starting at 3% and rising 1% with each miss (about one every 4.4 hours on average). Chances come from focused minutes, so short sessions add up to exactly the same as long ones and starting and stopping quickly earns nothing. Time past the planned end and past 8 hours in a day doesn't count. You also get one for your first 25 minutes, for placement, for each new tier and for each monthly challenge. Drag across the top to tear one open. Each holds one of 24 items (8 chimes for the timer, 8 sets of emblem colours, 8 themes), with the odds shown and no repeats. They can't be bought. With packs off in Settings, focus earns none and you keep what you've found. With ranks off, there are no packs for placement or tiers.
- Crews: a standing group of friends, joined once with a code or link, in Study together under the session controls. Starting a session invites the whole crew: each friend gets a Join banner, or a notification if Pomofocus is in the background, and anyone in a session shows Join beside their name. The Focus tab shows who's focusing right now, and the crew list ranks this week's focus hours. You can cheer a friend once every 10 minutes, and they see who cheered. Friends show up while their Pomofocus is open
- Site blocking: list sites in Settings and, during a focus block, Pomofocus turns their tabs away in Safari, Chrome, Arc, Brave, Edge and Vivaldi to a page that says when the block ends. It checks the front tab once a second, only while a browser is in front, and stops on breaks. macOS asks once per browser to let Pomofocus control it. Turn on Strict and, once a focus block starts, blocking can't be turned off and sites can't be removed until it ends
- Study timelapse: turn it on in Settings, and the camera keeps a frame every 5 seconds during focus blocks, written straight into a 1080p HEVC movie. A session with more than 50 minutes of focus is cut to 20 seconds of evenly spaced frames when it ends. While timelapse is on, a camera button on the Focus screen turns it off. Pausing pauses the camera and breaks turn it off; the corner of the video shows focus time, the time of day in 5-minute steps (you can turn it off), and a line that climbs while you focus and runs flat on breaks and pauses, with a dot where each block ended. Ending the session adds a two-second card with the session's numbers, when you started and finished, and your focus quality if you rate it (the video waits up to two minutes for the rating), plays the video in "Your timelapse", and keeps it in Progress → Timelapses, where you can watch, share, save a copy or delete. Videos stay in a private folder only your account can open, older ones can move to the Trash on a schedule (3 months by default), and list names appear on videos only if you turn that on. The camera runs only while a block counts, at 15 frames a second to stay light. If a video call is already using the camera when recording starts, Pomofocus leaves the camera's settings alone, so the call stays smooth.
- One Reset, opened from Drifting? mid-block, the break after a rough block, or the Focus screen: it suggests one option for how it's going (walk, write it out as tasks, a guided breath, settle, ease back in, or rest) and lists the others
- Hours by week in Progress: the last 12 weeks, your weekly average, and this week against the same point last week
- Session rating (Scattered, Restless, Steady, Focused, Flow, or ⌘1 to ⌘5) at the end of a whole session, or after every block if you prefer; it waits for any other sheet to close, sits beside the session in History and feeds Insights
- Focus rebuild plan: eight questions build a research-based plan in four phases (Reset, Build, Extend, Sustain). Blocks climb five minutes per level once you finish 4 full blocks on 2+ days with a 70% completion rate, and step back a level if under 40% are finished. Weekly metrics (completion rate, longest unbroken stretch, pauses per block, start-time spread, active days), house rules from your distractions, a break menu and an end-of-day reward; every recommendation cites peer-reviewed research, with a Sources page and a note on what the science doesn't say
- Collapsible day timeline (⌥⌘T)
- Session celebration: End session shows screen-wide confetti and a breakdown of the whole sitting (every pomodoro, total focus, breaks, pauses, overtime, today vs goal, streak); single pomodoros get none; can be turned off in Settings
- Daily check-in: "How are you feeling today?" once a day (a continuous slider from very unpleasant to very pleasant, like Apple's State of Mind, with a shape that changes from spiky to a bloom; then optional feeling words from a 45-word vocabulary, what's affecting you and a note); Progress → Mood shows the last 30 days with hover details, a five-week mood calendar, the feelings named most, what's been affecting you, and focus on good days versus hard ones. Turn the prompt off in Settings → Experience
- Your week: a look back each Monday (total focus, day bars, best day and time, top list, mood, one suggestion), and Your year in focus: story cards for the year so far, or the whole year in December (hours, biggest month, top lists, rhythm, longest streak, moods) ending in a shareable image that only shows numbers
- Guided resets: three short sessions (one minute; settle a busy mind; coming back after days away) over rain, binaural beats, meditation music, or the voice alone (chosen in Settings); the window clears to the theme's colour and a breathing flower that follows the voice's breath cues; optional captions in Settings
- Three-cycle guided breathing ritual with animated inhale and exhale cues
- Local notifications and a locally generated bell ding for every timer cue
- Local ambient sound: clock ticking, rain, ocean waves and brown noise
- Ambient volume, four-second preview, and automatic pause/resume with the timer
- Configurable daily goal and presence chime
- Searchable history and CSV export
- Timer recovery after quitting or restarting the app
- Human-readable local JSON storage
- Shortcuts that work from any app for start or pause, next, skip break, end session and show the window (Settings → Shortcuts)

## Privacy

Pomofocus has no accounts, telemetry, ads or analytics SDK. It goes online only to check GitHub for a new version, which you can turn off, while you're in an online study group, and while you're in a crew. Study together nearby talks only to Macs in the same room, over an encrypted Multipeer Connectivity link, while you're in a group. An online group goes through Pomofocus's relay, a Cloudflare Worker whose code is in `Relay/`: each message is sealed on your Mac with AES-GCM, using a key made from the group code, and the relay passes it to the others in the room and keeps nothing. The relay sees your IP address and a room number, never the code, names or timer. It sends the timer (block, phase, length, time done) and the first name you enter, never tasks, notes or history. A crew goes through the same relay, sealed the same way with a key made from the crew code. It shares your first name, whether you are focusing, on a break or idle, when your block ends, your focus time this week, and the code of the online session you're in, so your crew can join it. Site blocking reads the address of the front tab in your browser through Apple Events while a focus block runs, and sends it nowhere. A study timelapse is recorded from the camera and saved on your Mac in `~/Library/Application Support/Pomofocus/Timelapses`, a folder only your account can open and Spotlight doesn't index; it is never uploaded. It leaves your Mac only when you share it or save a copy. The movie holds only the picture and the time it was made, with no location or device name. The blocked page on the Pomofocus site gets the site name and end time after the #, so they stay in your browser. The optional calendar overlay reads events macOS already syncs to your Mac. macOS offers only full calendar access or none, so the prompt says "full access", but the app has no code that creates, edits or deletes events. Your data is in:

```text
~/Library/Application Support/Pomofocus/pomofocus-data.json
```

Settings can show this file in Finder. You can back it up, edit it or delete it.

Images attached to past sessions are stored locally beside it in:

```text
~/Library/Application Support/Pomofocus/Images/
```

Existing Pomodoro Nonna data is migrated into these paths automatically on the first Pomofocus launch.

## Run from source

Requirements: macOS 14 or newer and a Swift 6.2 toolchain (Xcode 26 or its Command Line Tools).

```sh
swift run
```

## Build the macOS app

```sh
chmod +x Scripts/build-app.sh
Scripts/build-app.sh
open "outputs/Pomofocus.app"
```

The script makes `outputs/Pomofocus-<version>.zip`, containing a local ad-hoc-signed application and its WidgetKit extension with stable designated requirements, plus an unpacked development copy. Keeping the app requirement stable prevents macOS calendar consent from being lost between local updates. The ZIP is the canonical local release because some file-provider folders attach metadata directly to exposed app bundles. A public release should use an Apple Developer ID and notarization.

It also makes `outputs/Pomofocus-<version>-update.zip`, the same signed app without the sounds listed in `Scripts/update-sounds.sha256`. Publish it as `Pomofocus-update.zip` beside `Pomofocus.zip`: version 0.28.3 and newer downloads it, about 6 MB, and fills in the sounds from the installed copy. If that can't be done, it downloads the full one.

Builds from this script are ad-hoc signed, not notarized. A build you make yourself opens normally; a downloaded one needs the **Open Anyway** step from [Install](#install).

The bundle identifiers (`org.pomodorononna.app` and `org.pomodorononna.app.widget`) live in `Resources/Info.plist`, `Resources/WidgetInfo.plist`, and `Scripts/build-app.sh`. Change all three if you ship your own fork.

## Check the analytics engine

The current command-line Swift installation does not bundle XCTest, so the core analytics checks are intentionally dependency-free:

```sh
mkdir -p .build/checks
swiftc Sources/PomodoroNonna/Models.swift Sources/PomodoroNonna/Awards.swift Sources/PomodoroNonna/Packs.swift Sources/PomofocusShared/PomofocusCountdown.swift Sources/PomodoroNonna/MoodCheckIn.swift Sources/PomodoroNonna/TodoModels.swift Sources/PomodoroNonna/FocusPlan.swift Sources/PomodoroNonna/FocusScience.swift Sources/PomodoroNonna/ThemePalette.swift Sources/PomodoroNonna/Insights.swift Sources/PomodoroNonna/DeepDiveAnalytics.swift Sources/PomodoroNonna/WeeklyTotals.swift Sources/PomodoroNonna/PeakHours.swift Sources/PomodoroNonna/BestStudyTime.swift Sources/PomodoroNonna/FocusScore.swift Sources/PomodoroNonna/FocusSummary.swift Sources/PomodoroNonna/FocusAverages.swift Sources/PomodoroNonna/BreakAdvisor.swift Tests/AnalyticsCheck/main.swift -o .build/checks/analytics-check
.build/checks/analytics-check
swiftc Sources/PomodoroNonna/Models.swift Sources/PomodoroNonna/Awards.swift Sources/PomodoroNonna/Packs.swift Sources/PomofocusShared/PomofocusCountdown.swift Sources/PomodoroNonna/MoodCheckIn.swift Sources/PomodoroNonna/TodoModels.swift Sources/PomodoroNonna/FocusPlan.swift Sources/PomodoroNonna/FocusScience.swift Sources/PomodoroNonna/ThemePalette.swift Sources/PomodoroNonna/WorkImport.swift Sources/PomodoroNonna/PeakHours.swift Sources/PomodoroNonna/BreakAdvisor.swift Tests/FocusPlanCheck/main.swift -o .build/checks/focus-plan-check
.build/checks/focus-plan-check
swiftc Sources/PomodoroNonna/Models.swift Sources/PomodoroNonna/Awards.swift Sources/PomodoroNonna/Packs.swift Sources/PomofocusShared/PomofocusCountdown.swift Sources/PomodoroNonna/MoodCheckIn.swift Sources/PomodoroNonna/TodoModels.swift Sources/PomodoroNonna/FocusPlan.swift Sources/PomodoroNonna/FocusScience.swift Sources/PomodoroNonna/ThemePalette.swift Sources/PomodoroNonna/WorkImport.swift Sources/PomodoroNonna/PeakHours.swift Sources/PomodoroNonna/BreakAdvisor.swift Tests/AdaptiveCheck/main.swift -o .build/checks/adaptive-check
.build/checks/adaptive-check
swiftc Sources/PomodoroNonna/ThemePalette.swift Sources/PomodoroNonna/Packs.swift Sources/PomodoroNonna/Awards.swift Sources/PomodoroNonna/ThemeCodes.swift Tests/ThemeCheck/main.swift -o .build/checks/theme-check
.build/checks/theme-check
swiftc Sources/PomodoroNonna/MoodCheckIn.swift Tests/MoodCheck/main.swift -o .build/checks/mood-check
.build/checks/mood-check
swiftc Sources/PomodoroNonna/MoodCheckIn.swift Sources/PomodoroNonna/WeekSummary.swift Tests/WeekCheck/main.swift -o .build/checks/week-check
.build/checks/week-check
swiftc Sources/PomodoroNonna/MoodCheckIn.swift Sources/PomodoroNonna/WeekSummary.swift Sources/PomodoroNonna/YearReplay.swift Tests/ReplayCheck/main.swift -o .build/checks/replay-check
.build/checks/replay-check
swiftc Sources/PomodoroNonna/TodoModels.swift Tests/TodoCheck/main.swift -o .build/checks/todo-check
.build/checks/todo-check
swiftc Sources/PomofocusShared/PomofocusCountdown.swift Tests/CountdownCheck/main.swift -o .build/checks/countdown-check
.build/checks/countdown-check
swiftc Sources/PomodoroNonna/Models.swift Sources/PomodoroNonna/Awards.swift Sources/PomodoroNonna/Packs.swift Sources/PomofocusShared/PomofocusCountdown.swift Sources/PomodoroNonna/MoodCheckIn.swift Sources/PomodoroNonna/TodoModels.swift Sources/PomodoroNonna/FocusPlan.swift Sources/PomodoroNonna/FocusScience.swift Sources/PomodoroNonna/ThemePalette.swift Sources/PomodoroNonna/GroupSync.swift Sources/PomodoroNonna/PeakHours.swift Sources/PomodoroNonna/BreakAdvisor.swift Tests/GroupCheck/main.swift -o .build/checks/group-check
.build/checks/group-check
swiftc Sources/PomodoroNonna/GroupCode.swift Tests/GroupCodeCheck/main.swift -o .build/checks/group-code-check
.build/checks/group-code-check
swiftc Sources/PomodoroNonna/ListCompletion.swift Tests/ListCompletionCheck/main.swift -o .build/checks/list-completion-check
.build/checks/list-completion-check
swiftc Sources/PomodoroNonna/OvertimeReminder.swift Tests/OvertimeReminderCheck/main.swift -o .build/checks/overtime-reminder-check
.build/checks/overtime-reminder-check
swiftc Sources/PomodoroNonna/Awards.swift Tests/AwardsCheck/main.swift -o .build/checks/awards-check
.build/checks/awards-check
swiftc Sources/PomodoroNonna/Ranks.swift Tests/RanksCheck/main.swift -o .build/checks/ranks-check
.build/checks/ranks-check
swiftc Sources/PomodoroNonna/Packs.swift Sources/PomodoroNonna/Awards.swift Tests/PacksCheck/main.swift -o .build/checks/packs-check
.build/checks/packs-check
swiftc Sources/PomodoroNonna/UpdateDownload.swift Tests/UpdateCheck/main.swift -o .build/checks/update-check
.build/checks/update-check
swiftc Sources/PomodoroNonna/Crew.swift Sources/PomodoroNonna/GroupCode.swift Tests/CrewCheck/main.swift -o .build/checks/crew-check
.build/checks/crew-check
swiftc Sources/PomodoroNonna/SiteBlocking.swift Tests/SiteBlockCheck/main.swift -o .build/checks/site-block-check
.build/checks/site-block-check
swiftc Sources/PomodoroNonna/Models.swift Sources/PomodoroNonna/Awards.swift Sources/PomodoroNonna/Packs.swift Sources/PomofocusShared/PomofocusCountdown.swift Sources/PomodoroNonna/MoodCheckIn.swift Sources/PomodoroNonna/TodoModels.swift Sources/PomodoroNonna/FocusPlan.swift Sources/PomodoroNonna/FocusScience.swift Sources/PomodoroNonna/ThemePalette.swift Sources/PomodoroNonna/FocusScore.swift Sources/PomodoroNonna/PeakHours.swift Sources/PomodoroNonna/BreakAdvisor.swift Tests/FocusScoreCheck/main.swift -o .build/checks/focus-score-check
.build/checks/focus-score-check
swiftc Sources/PomodoroNonna/TimelapseShortener.swift Sources/PomodoroNonna/TimelapseOverlay.swift Tests/TimelapseCheck/main.swift -o .build/checks/timelapse-check
.build/checks/timelapse-check
swiftc Sources/PomodoroNonna/Models.swift Sources/PomodoroNonna/Awards.swift Sources/PomodoroNonna/Packs.swift Sources/PomofocusShared/PomofocusCountdown.swift Sources/PomodoroNonna/MoodCheckIn.swift Sources/PomodoroNonna/TodoModels.swift Sources/PomodoroNonna/FocusPlan.swift Sources/PomodoroNonna/FocusScience.swift Sources/PomodoroNonna/ThemePalette.swift Sources/PomodoroNonna/Insights.swift Sources/PomodoroNonna/DeepDiveAnalytics.swift Sources/PomodoroNonna/WeeklyTotals.swift Sources/PomodoroNonna/PeakHours.swift Sources/PomodoroNonna/FocusAverages.swift Sources/PomodoroNonna/TaskSwitch.swift Sources/PomodoroNonna/BreakAdvisor.swift Tests/TaskSwitchCheck/main.swift -o .build/checks/task-switch-check
.build/checks/task-switch-check
swiftc Sources/PomodoroNonna/WidgetPacking.swift Tests/PackingCheck/main.swift -o .build/checks/packing-check
.build/checks/packing-check
```

## Architecture

- `AppModel.swift`: timer state machine, local session lifecycle, notifications, and sound lifecycle
- `AmbientSoundPlayer.swift`: locally generated, looping ambient soundscapes
- `CueSoundPlayer.swift`: locally generated bell ding for timer cues, and the chimes from packs
- `Models.swift`: persistent records and pure analytics calculations
- `TodoModels.swift`: tasks, due dates, and the quick-add / pasted-notes parser
- `Insights.swift`: pure, range-filtered insight calculations (trends, time of day, quality, breaks)
- `InsightsView.swift`: the Insights section of the dashboard
- `DeepDiveAnalytics.swift`: 7/30/90-day intelligence calculations for dashboard drill-downs
- `MetricDeepDiveView.swift`: interactive metric detail sheets with rich charts and explanations
- `ChartHover.swift`: hover tooltips shared by every chart
- `CalendarStore.swift`: read-only EventKit access for the timeline overlay
- `LocalStore.swift`: atomic JSON persistence in Application Support
- `WidgetSnapshotWriter.swift`: private local timer snapshots and WidgetKit refreshes
- `PomofocusWidget.swift`: small, medium, and large macOS widget layouts
- `YearReplay.swift` and `YearViews.swift`: Your year in focus, the yearly look back as story cards, with a numbers-only image to share
- `WidgetControls.swift`: the widget's buttons, as App Intents that pass each request to the app
- `PomofocusIntents.swift`: the app's Spotlight, Shortcuts and Siri actions and its App Shortcuts
- `ControlCenterControls.swift`: the Control Center buttons, built on the same intents
- `LayerRollingClock.swift`: the big rolling clock, animated by Core Animation so the roll costs the app nothing per frame
- `WeeklyTotals.swift`: focus per calendar week for the Hours by week chart in Progress
- `ScreenGlow.swift`: the silent end-of-block glow around every screen
- `PeakHours.swift`: when you focus best, hour by hour
- `FocusSummary.swift`: your focus in a few plain sentences (checked by Tests/AnalyticsCheck)
- `WidgetPacking.swift`: lays out the Progress board so widgets line up (checked by Tests/PackingCheck)
- `BestStudyTime.swift`: the best weekday, start time and daily amount of focus, and whether each lead is more than luck (checked by Tests/AnalyticsCheck)
- `ListCompletion.swift` and `CompletingField.swift`: finishing a list name as you type (Tab takes it), and the matching lists with a delete button under New list (the pure part is checked by Tests/ListCompletionCheck)
- `OvertimeReminder.swift`: when the overtime chime and glow are due, including the 30-second stage (checked by Tests/OvertimeReminderCheck)
- `FocusAverages.swift`: averages and personal bests for the Averages and Records widgets
- `FocusCoach.swift`: the brain dump
- `ThinScrollBars.swift`: the slim scroll bar used in every scroll view
- `ResetSheet.swift`: the one Reset sheet and the break nudge after a rough block
- `ProgressSectionView.swift`: Progress, its Dashboard and the Mood, History and Your plan tabs
- `ProgressWidgets.swift`: the widget dashboards: sizes, packing, drag, corner resize, the widget panel, the column count for the window's width and saved dashboards
- `GlobalHotkeys.swift`: shortcuts that work from any app, and the recorder in Settings → Shortcuts
- `GroupSync.swift`: what a study group shares, and how a friend's timer follows the host (pure, checked by Tests/GroupCheck)
- `GroupCode.swift`: online group codes, and the room and encryption key made from them (checked by Tests/GroupCodeCheck)
- `Awards.swift`: the awards, worked out from your focus history, including the monthly challenge goal (checked by Tests/AwardsCheck)
- `MedalArt.swift`: the award medals, drawn in code
- `AwardsTab.swift`: the Awards tab in Progress
- `Ranks.swift`: seasons, placement, points and ranks, and the comparison with other students (checked by Tests/RanksCheck)
- `RankArt.swift`: the rank emblems, drawn in code
- `UpdateDownload.swift`: downloads an update with its progress, and completes a small one with the sounds already installed (checked by Tests/UpdateCheck)
- `StaleWidget.swift`: restarts the widgets after an update, when macOS is still running the old ones
- `RankViews.swift`: the rank button, dashboard card and full view
- `DecoScene.swift`: the sunburst and skyline behind the Dark Deco theme
- `SnowCityScene.swift`, `SnowCityArt.swift`: the painted city and falling snow behind the First Snow theme
- `RankGuide.swift`: every rank on a page each, and what it takes
- `Packs.swift`: what packs hold, the odds and how they are earned (checked by Tests/PacksCheck)
- `PackViews.swift`: the pack, tearing it open, and the collection in Awards
- `SessionGainView.swift`: the points and pack chance in the session summary
- `AwardReveal.swift`: the spin and fireworks when you earn an award
- `RelayConnection.swift`: the WebSocket to the relay for an online group or crew, reconnecting on its own
- `Crew.swift`: crew messages and the roster, with who is online and this week's ranking (checked by Tests/CrewCheck)
- `CrewLink.swift`: keeps your crew connected through the relay, sends your status, cheers and session invites
- `CrewViews.swift`: the focusing strip, the crew section of Study together, the invite banner and the cheer toast
- `SiteBlocking.swift`: matches a tab's address against your blocked sites (checked by Tests/SiteBlockCheck)
- `SiteBlocker.swift`: reads the front browser tab during a focus block and turns blocked sites away
- `SiteBlockSettings.swift`: the Site blocking card in Settings
- `Timelapse.swift`: the study timelapse: camera during focus blocks, frames written straight into a movie
- `TaskSwitch.swift`: splits a focus block between the tasks it was spent on (checked by Tests/TaskSwitchCheck)
- `TaskSwitchView.swift`: the Switch task button, its panel and the menu bar version
- `TimelapseShortener.swift`: cuts a long session's video to 20 seconds, and the video settings (checked by Tests/TimelapseCheck)
- `TimelapseOverlay.swift`: the focus line and time in the video's corner, and the end card, drawn into the camera's own frames
- `TimelapsePreview.swift`: the small camera preview on the Focus screen
- `TimelapseGallery.swift`: Progress → Timelapses, the player, "Your timelapse" after a session, and the camera button
- `TimelapseSettings.swift`: the Study timelapse card in Settings
- `StudyGroup.swift`: finds, hosts and joins study groups nearby with Multipeer Connectivity
- `StudyTogetherView.swift`: the Study together sheet and the group banner on the Focus screen
- `WindowVisibility.swift`: tells views whether their window can be seen, so hidden ones stop redrawing
- `AppControl.swift`: runs widget, Shortcuts and `pomofocus://` requests when they fit the timer's state
- `Scripts/appintents-metadata.py`: writes the App Intents metadata (actions and App Shortcuts) for the app and the widget, which Xcode would normally generate
- `FocusView.swift`: main focus ritual and the one-click session rating
- `FocusCanvasView.swift`: local text, pasted images, captions, resizing, and ordering
- `CinematicMode.swift`: full-screen Cinema scene, with Core Animation backdrop and minute tape
- `CelebrationMode.swift`: end-of-sitting confetti and stats breakdown
- `VideoProgress.swift`: the progress bar, time and scrubbing for timelapses
- `FocusQualityScale.swift`: focus quality as one big word over the five-step rating scale
- `BreakAdvisor.swift`: break lengths learned from how the next block goes, reasons for rough blocks, and the hardest task at the best hours (checked by Tests/AdaptiveCheck)
- `BreakViews.swift`: the reason and buttons on a break, and the suggestions after a rough block
- `FocusPlan.swift`: the focus plan engine (ladder, evidence-based levelling, phases, metrics, rules, break menu)
- `FocusScience.swift`: the citations behind the plan and the limits of the evidence
- `FocusPlanView.swift`: Progress → Your plan and its questionnaire
- `ThemePalette.swift`: theme palettes, presets and custom-theme colour derivation
- `ThemePickerView.swift`: the theme picker, custom theme editor, the themes tip and the one-page first-launch setup
- `WeekSummary.swift` and `WeekViews.swift`: the weekly look back (totals, best day and time, top list, mood, one suggestion) and its banner, sheet and Progress row
- `FocusQuiet.swift`: silencing notifications during focus, through two Do Not Disturb shortcuts
- `MoodCheckIn.swift`: daily check-in data, the feeling and influence lists, and the Mood card's summary
- `MoodViews.swift`: the check-in banner, the three-step check-in sheet and the Mood card
- `RingsDial.swift`: the Rings theme's dial and the values behind its three rings
- `LondonScene.swift`: the London theme's Metal scene; its skyline layers are drawn by `Scripts/london/layers.html` and rendered to `Resources/London` with `Scripts/london/render.sh`
- `DashboardView.swift`: the chart cards behind the larger Progress widgets: local charts, lifetime task totals, streaks, and usage days
- `FocusScore.swift`: the daily focus score and runaway-timer trimming (pure, tested); `FocusScoreViews.swift` draws them
- `HistoryView.swift`: searchable session ledger and CSV export
- `TasksView.swift`: Tasks (board, smart views, New task form, Paste a list) and the timer's task link
- `FocusReset.swift`: the guided resets, their recordings, player and breath cues
- `SimpleTasks.swift`: the Keep tasks simple Today view (Up next, planning nudge)
- `WorkImport.swift`: picks past work to offer as tasks after updating (pure, tested); `WorkImportSheet.swift` shows the offer
- `SettingsView.swift`: timer, rhythm, sound, and privacy controls

## Roadmap

The project deliberately starts with a reliable focus and analytics core. Suitable next releases include:

- Local distraction shield for selected macOS apps
- Optional open-source Safari/Chromium website-blocking extension
- Local calendar export
- Editable sessions and JSON import/export
- Task estimates and a lightweight “Today” queue
- Per-task profiles for intervals, sounds, and blocklists
- Additional locally generated ambient soundscapes
- Accessibility audit, localization, and full keyboard navigation
- Universal binary, Developer ID signing, notarization, and packaged releases

See [CONTRIBUTING.md](CONTRIBUTING.md) before proposing a change.

## Updating

Your sessions, tasks and settings stay on your Mac and are kept when you update.

- **Version 0.22.1 or newer:** Pomofocus updates itself. When a new version is out it shows **Pomofocus is ready**; click **Update now**. From 0.28.9 you can turn on **Settings → Updates → Install updates automatically**, and it updates while you're away from the Mac, never during a block, a break or a group session. To check yourself, choose **Pomofocus → Check for Updates** or **Settings → Updates → Update Pomofocus**.
- **Version 0.22.0 or older:** quit Pomofocus, download [Pomofocus.zip](https://github.com/CryptoChefA/pomofocus-mac/releases/latest/download/Pomofocus.zip), unzip it and drag Pomofocus into Applications, choosing **Replace**. From then on it updates itself.
- **Which version do I have?** The top line of **Settings** says.

## Theme codes

Anyone can share a custom theme: **Settings → Appearance → Build your theme → Share this theme** copies a code, and pasting it into **Paste a theme code** adds it.

Rare themes come from codes signed with the developer's private key, which never leaves the developer's Mac (`~/.pomofocus-dev/rare-theme-key`). The app only contains the public key, so it can check a rare code but can't make one. To make one:

```bash
swift Scripts/mint-rare-theme.swift --name "Garden" --note "For a friend" --light --background FBE9EE --accent C96B86 --rest 9E4A64
```

## Sound credits

The focus sounds in `Resources/Sounds` come from Wikimedia Commons, trimmed into seamless loops:

- `clock.m4a`: "Wall clock with weight ticking" by Work With Sounds / Technical Museum of Slovenia, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) ([source](https://commons.wikimedia.org/wiki/File:WWS_Wallclockwithweightticking.ogg)).
- `rain.m4a`: "Rain against the window", public domain ([source](https://commons.wikimedia.org/wiki/File:Rain_against_the_window.ogg)).
- `ocean.m4a`: "Ocean Waves on a Tropical Beach", CC0 ([source](https://commons.wikimedia.org/wiki/File:Ocean_Waves_on_a_Tropical_Beach.ogg)).
- `brown.m4a` and `white.m4a` are generated noise, made for Pomofocus.
- `ambience-binaural.m4a`: a 6 Hz binaural beat (200 Hz left, 206 Hz right), generated for Pomofocus.
- Meditation music in the released app: "Motion" by Liborio Conti ([no-copyright-music.com](https://no-copyright-music.com)), looped. The composer asks that his music isn't given away as files, so it isn't in this repo; `Scripts/build-app.sh` adds it from `Resources/Licensed/` when present, and builds without it simply don't offer that option.
- `reset-one-minute.m4a`, `reset-settle.m4a` and `reset-coming-back.m4a` (guided resets): written for Pomofocus, voice generated with [elevenlabs.io](https://elevenlabs.io) on a free plan, which allows non-commercial use with this credit. These recordings are not covered by the MIT license; don't reuse them commercially.

## Year in Focus credits

- Music in the released app, from [Pixabay](https://pixabay.com/) under the Pixabay Content License: music by [AtlasAudio](https://pixabay.com/users/atlasaudio-54514918/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=519632) from [Pixabay](https://pixabay.com/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=519632), and music by [Monume](https://pixabay.com/users/monume-44679891/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=629782) from [Pixabay](https://pixabay.com/?utm_source=link-attribution&utm_medium=referral&utm_campaign=music&utm_content=629782). The licence doesn't allow sharing the tracks as files, so they live in `Resources/Licensed/` (not in this repo) and ship only inside the app.
- Type: [Big Shoulders](https://github.com/xotypeco/big_shoulders) and [Instrument Sans](https://github.com/Instrument/instrument-sans), both under the SIL Open Font License 1.1. The fonts and their licences are in `Resources/Fonts`.

## License

MIT. Use it, fork it, improve it, and keep focus tools available to everyone.
