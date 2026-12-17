import SwiftUI

/// What changed in each version, shown once after an update and any time from Settings.
/// Written for people, not developers: what you can do now, in a line or two.
enum WhatsNew {
    struct Item: Identifiable {
        let icon: String
        let title: String
        let detail: String
        var id: String { title }
    }

    static let lastSeenKey = "lastSeenVersion"

    /// Newest first. Add an entry with every release.
    static let releases: [(version: String, items: [Item])] = [
        ("0.29.1", [
            Item(icon: "video", title: "Timelapses show how long they are", detail: "When a session ends, its video has a bar and a time underneath. Drag the bar to move through it. In Progress, pointing at a timelapse shows how far along it is."),
            Item(icon: "clock", title: "The time of day on timelapses", detail: "New timelapses show the clock in the corner, so you can watch the day go by. The last two seconds add when you started and finished, and your focus quality if you rate it. The rating now comes first, then the video. Turn the time off in Settings under Study timelapse."),
            Item(icon: "circle.fill", title: "A dot for every block", detail: "The line in the corner of a timelapse gets a white dot where each block ended."),
            Item(icon: "checkmark.circle", title: "One rating counts once", detail: "If you rate a whole session, your answer used to count again for every block in it. One bad session could shorten your focus plan or look like a habit in Progress. It now counts as one rating. Sessions you've already rated stay as they were."),
            Item(icon: "eye.slash", title: "Less to look past", detail: "With ratings off, Progress no longer shows an empty Rating tile or asks you to rate. The Timelapse off link is gone if you've never used timelapse. You can still turn it on in Settings under Study timelapse."),
        ]),
        ("0.29.0", [
            Item(icon: "text.alignleft", title: "Your focus in plain words", detail: "A new Summary at the top of Progress says how long you focused, how often, how your blocks and breaks went, and one thing to try. The charts are still there underneath. Like any widget, you can move or remove it."),
            Item(icon: "clock", title: "Your best time to study", detail: "The summary names the day, time and amount of focus that go best for you, judged by the blocks you finish and how you rate them. Click it to see the numbers behind each one, and whether the lead is clear or could still be luck. It shows after 20 blocks."),
            Item(icon: "dial.medium", title: "How good your focus was", detail: "If you rate your blocks, Progress shows your focus quality in one big word, from Scattered to Flow, with the time you spent in good blocks and how it compares with the week before. It shows after 5 rated blocks."),
            Item(icon: "chart.bar", title: "Best and most are different things", detail: "The Time of day chart was called When you focus best, but it counts minutes. It's now When you focus most, so it no longer seems to disagree with Peak hours."),
            Item(icon: "cup.and.saucer", title: "Breaks explain themselves", detail: "Under the clock, each break says why it's that long, such as 20 min: 15 for the block, 5 extra because you were tired. Use minus and plus to change it. Feeling tired, a rough rating or working 10 minutes past the bell adds 5 minutes. Pausing or stopping early no longer does."),
            Item(icon: "chart.line.uptrend.xyaxis", title: "Break length learns from you", detail: "With a focus plan, Pomofocus compares break lengths by how well your next block goes and how soon it starts, then moves toward what works. It needs 12 breaks first. Turn it off or set the shortest and longest break in Settings."),
            Item(icon: "questionmark.circle", title: "What got in the way?", detail: "Rate a block Scattered or Restless and one more click says why: tired, distracted, too hard or interrupted. Each gets its own response, and an interruption never counts against you. Progress shows which comes up most, and how late you start again after breaks."),
            Item(icon: "sun.horizon", title: "Your day shapes the plan", detail: "An unpleasant mood check-in makes the first block 5 or 10 minutes shorter. Around your best hours, Focus suggests starting with your hardest task."),
            Item(icon: "square.grid.2x2", title: "Widgets line up", detail: "Cards side by side on Progress now end on the same line, with no thin gaps between them. Widgets only move while you're editing, and they no longer jump around as you drag one past another. The widget panel is solid, and chart labels don't run together."),
            Item(icon: "sidebar.right", title: "The timeline bar reaches the top", detail: "The folded timeline used to stop short under the title bar."),
            Item(icon: "circle.circle", title: "Full rings close cleanly", detail: "In the Rings theme, a ring at or near 100% had a hard edge at the top."),
        ]),
        ("0.28.9", [
            Item(icon: "person.2", title: "Group goals add up correctly", detail: "A friend whose connection dropped and came back had their focus counted again each time, so a group could reach its goal hours early. Everyone now counts once, and only from when they joined. The leader's Mac does the adding, so the leader needs this version."),
            Item(icon: "arrow.down.circle", title: "Updates can install themselves", detail: "Turn on Install updates automatically in Settings under Updates. Pomofocus then updates while you're away from the Mac, and never during a block, a break or a group session. It also checks for updates every day while it stays open. Before, it only checked when you opened it."),
        ]),
        ("0.28.8", [
            Item(icon: "circle.circle", title: "The rings tell you their numbers", detail: "In the Rings theme, point at the dial to see this block, today's goal and the blocks to your next long rest, each in its ring's colour. The ring under the pointer stays bright. It works in the menu bar panel too."),
        ]),
        ("0.28.7", [
            Item(icon: "circle.circle", title: "New theme: Rings", detail: "Three rings on black. The outside ring is the block on the timer, the middle one is today's goal, and the inside one counts blocks toward a long rest. The menu bar panel has them too. Pick it in Settings under Appearance."),
            Item(icon: "arrow.up.right", title: "Arrows on the big tiles too", detail: "Peak hours, Daily focus, Hours by week, Consistency, the insight charts and the rest of the data tiles now have an arrow in the corner that opens more detail. The arrows are larger and easier to see."),
            Item(icon: "cursorarrow.click", title: "Click anywhere to open a section", detail: "House rules, Break menu and the Settings sections open from anywhere on the card, edges included."),
        ]),
        ("0.28.6", [
            Item(icon: "gift", title: "A better pack opening", detail: "The pack rises into place and the tear follows your pointer smoothly, finishing or falling back on its own when you let go. Light builds inside, white at first so the rarity stays a surprise, then it bursts in the rarity's colour. Rarer packs hold the moment longer, with beams and a glint across what you found. Next pack moves straight on to the next one."),
        ]),
        ("0.28.5", [
            Item(icon: "clock", title: "Peak hours you can trust", detail: "A stretch now needs at least 6 blocks, and it's only called your best when it's clearly ahead. If no two hours stand out, the card says so and shows your weakest stretch instead. It says how many blocks you finished, and darker bars mean that hour went better."),
            Item(icon: "record.circle", title: "Timelapses survive a sudden quit", detail: "A timelapse cut off by an update, a crash or a power cut could fail to open. Pomofocus now saves it in pieces every few minutes, so it plays up to where it stopped, and it closes the movie properly before updating."),
            Item(icon: "arrow.up.right", title: "Tiles show what opens", detail: "Progress tiles that open more detail have a small arrow in the corner. Today, This week, the small charts and Peak hours open their details too."),
            Item(icon: "rectangle.expand.vertical", title: "Smoother sections", detail: "House rules, the Break menu and the Settings sections fold open more smoothly. In House rules and the Break menu, each line arrives in turn."),
        ]),
        ("0.28.4", [
            Item(icon: "gauge.with.dots.needle.67percent", title: "See why your focus score isn't 100", detail: "Click your focus score in Progress, at any size. It shows how many points each part lost, biggest first, with what happened and what would raise it."),
        ]),
        ("0.28.3", [
            Item(icon: "square.grid.2x2", title: "Widgets keep working after an update", detail: "The desktop widgets could freeze after Pomofocus updated, because macOS kept running the old version of them. Pomofocus now restarts its widgets the first time it opens after an update."),
            Item(icon: "arrow.down.circle", title: "Smaller updates", detail: "From the next update on, Pomofocus downloads only what changed and keeps the sounds you already have. That's about 6 MB instead of 27. The update window shows how far the download is, and you can cancel it. If the connection drops, it carries on from where it stopped."),
            Item(icon: "switch.2", title: "Ranks and packs are separate", detail: "Settings has a switch for each, so you can use one without the other. If you had them turned off, both stay off."),
        ]),
        ("0.28.2", [
            Item(icon: "figure.walk", title: "A short block after time away", detail: "After 3 or more days away, the Focus screen offers a 10 minute first block. One click sets it, and the block after it is your usual length. You can turn the offer off in Settings. If you have a focus plan, it already shortens your first blocks back."),
        ]),
        ("0.28.1", [
            Item(icon: "hand.draw", title: "Packs open from either side", detail: "Dragging across a pack now works when you start at its edge or anywhere beside it, from the left or the right."),
            Item(icon: "rectangle.portrait.on.rectangle.portrait.angled", title: "See every rank", detail: "Click your emblem, then How it works. Swipe or drag through the ranks to see how many hours a week each one takes and the points where it starts."),
            Item(icon: "building.2", title: "Two themes to find in packs", detail: "Dark Deco is Rare: black and brass, with a sunburst behind a stepped skyline. First Snow is Epic: a painted city at dusk in red and gold, with a lit tree and falling snow."),
        ]),
        ("0.28.0", [
            Item(icon: "shield.lefthalf.filled", title: "Ranks", detail: "Every minute of focus earns points. Ten blocks place you, then you climb from Copper to Champion over a four month season. This season's focus already counts. Your emblem is at the top of the Focus screen. Click it for your points, the next rank and how your week compares with other students. You can turn ranks off in Settings."),
            Item(icon: "shippingbox", title: "Packs", detail: "Every 25 minutes of focus is a chance at a pack, and the chance goes up until you get one. Drag across the top to tear it open. Inside is a chime for the timer, colours for your emblem or a theme. Your first pack is waiting at the top of the Focus screen. Everything you've found is in Progress, under Awards."),
            Item(icon: "chart.bar.fill", title: "What a session earned", detail: "The summary at the end of a session now shows the points you gained in blue, and about how much focus is left until your next rank."),
            Item(icon: "capsule", title: "New tabs in Progress", detail: "Progress has a new tab bar, with a highlight that slides to the page you pick."),
        ]),
        ("0.27.0", [
            Item(icon: "arrow.triangle.swap", title: "Switch task mid-block", detail: "Moved on to something else 20 minutes in? Type over what you're working on and press Return, or click Switch task to pick from your tasks. The timer keeps going. The time so far stays with the first task, the rest goes to the new one, and it still counts as one block. It's in the menu bar too."),
        ]),
        ("0.26.4", [
            Item(icon: "video", title: "Shorter timelapses", detail: "However long you study, the video plays in about 20 seconds, then shows the session's numbers. Videos you already have keep their length."),
            Item(icon: "eye.slash", title: "Camera button only when it's on", detail: "The camera button shows on the Focus screen only while Study timelapse is on. If you turn it off partway through a session, it stays until the session ends so you can turn it back on. After that, turn it on in Settings."),
        ]),
        ("0.26.3", [
            Item(icon: "video", title: "Study timelapse", detail: "Turn it on in Settings, under Study timelapse. During focus blocks the camera keeps a frame every 5 seconds, with your focus time in the corner. Pausing pauses the camera. End the session and your video plays, with the session's numbers at the end."),
            Item(icon: "lock", title: "Your videos stay on this Mac", detail: "Pomofocus never uploads them. They're in Progress under Timelapses, where you can watch, share or delete them. Videos older than 3 months move to the Trash, which you can change in Settings."),
            Item(icon: "medal", title: "11 new awards", detail: "Comeback, Workweek, Full Set, Three Subjects, Morning Routine, Personal Best, Study Buddy, 100 Blocks, and 50, 250 and 2,500 Hours. Your past work counts. See them in Progress under Awards."),
        ]),
        ("0.26.2", [
            Item(icon: "person.2", title: "Invite your crew to study", detail: "Study together and your crew are now one sheet, opened from the people button on the Focus screen. Start a session and your whole crew gets an invite to join your timer. A friend who's in a session shows Join beside their name."),
            Item(icon: "timer", title: "Your block length wins", detail: "Focus duration in Settings now sets how long blocks are, even with a focus plan. Longer blocks still count toward the plan's next level."),
            Item(icon: "arrow.down.circle", title: "Group awards", detail: "When you lead a session, you see which friends need to update Pomofocus to get group awards."),
        ]),
        ("0.26.1", [
            Item(icon: "lock", title: "Strict site blocking", detail: "In Settings, under Site blocking, turn on Strict. Once a focus block starts, you can't turn blocking off or remove sites until it ends."),
        ]),
        ("0.26.0", [
            Item(icon: "person.3", title: "Crews", detail: "Start a crew from the people button on the Focus screen and send the link to a few friends. You see who's focusing right now and everyone's hours this week. Click the clap to cheer a friend on. Your crew sees your first name, your timer and your hours, never your tasks or notes."),
            Item(icon: "hand.raised", title: "Site blocking", detail: "In Settings, under Site blocking, list the sites that pull you away. During a focus block, Pomofocus turns them away in Safari, Chrome, Arc, Brave, Edge and Vivaldi. macOS asks once for each browser."),
            Item(icon: "medal", title: "Awards", detail: "Nineteen medals for hours, streaks, early starts, long days and more. Your past work counts. A new one spins in after the block that earned it. See them all, and this month's challenge, in Progress under Awards."),
            Item(icon: "globe", title: "Study groups online", detail: "Friends anywhere can join your study group with its 8-character code or a link. Everything is encrypted on your Mac before it leaves."),
            Item(icon: "flag.checkered", title: "A group goal", detail: "The host can set a goal, like 4 hours, and everyone's focus in the group adds up toward it."),
        ]),
        ("0.25.3", [
            Item(icon: "bell.badge", title: "Reminders come faster", detail: "Once a block is 10 minutes over, the overtime chime plays every 30 seconds. The glow stays once a minute. Change it or turn it off in Settings, under Remind every 30s."),
        ]),
        ("0.25.2", [
            Item(icon: "text.cursor", title: "Names finish as you type", detail: "In New list, type the start of a list you already have, like Hist, and the rest shows in grey. Press Tab to take it, then Return to use that list instead of making a copy. Lists that match show underneath, with an x to delete one."),
            Item(icon: "pencil.line", title: "The focus box finishes too", detail: "In What are you working on?, the rest of a task, a list or something you focused on before shows in grey. Tab takes it: a task gets linked, and a list is picked for the block."),
        ]),
        ("0.25.1", [
            Item(icon: "sparkles", title: "Your year, full screen", detail: "Your Year in Focus now fills the screen and dims everything behind it. Episodes cut on the beat of the music, and fireworks go off for the big moments."),
        ]),
        ("0.25.0", [
            Item(icon: "play.rectangle.fill", title: "Your year, ready to watch", detail: "Your Year in Focus is rebuilt. Pick a profile, each with its own soundtrack, then watch your year as episodes: your hours, your days, your best month, your top lists and your focus type. Save a poster of it to share. In December you'll get a notification when it's ready."),
            Item(icon: "calendar.badge.clock", title: "Countdowns", detail: "Add exams, deadlines and trips to the new Countdowns card in Progress. Each shows the days left and when it's due, and on the last day it counts down to the second. It takes the colours of your theme."),
            Item(icon: "rectangle.on.rectangle", title: "A Countdowns widget", detail: "Add it from Edit Widgets on your desktop or in Notification Center. It shows your next dates in your theme's colours."),
        ]),
        ("0.24.2", [
            Item(icon: "opticaldisc", title: "Your year on DVD", detail: "Your Year in Focus now plays like an old DVD. Load the disc, then watch your year as chapters with music, or pick a scene. Special Features has a quiz, deleted scenes, the credits and a DVD cover to share."),
        ]),
        ("0.24.1", [
            Item(icon: "square.grid.2x2", title: "Easier widgets", detail: "In Edit widgets, drag a widget in from the side panel. Hover over a widget to pick its size, or drag a corner and it snaps to the nearest size."),
            Item(icon: "chart.bar.doc.horizontal", title: "A dashboard with everything", detail: "The Everything dashboard has every widget, laid out in order. Two are new: Averages shows your typical day and block, and Records shows your best day, week and block. Make another from the dashboard menu."),
            Item(icon: "rectangle.split.2x1", title: "Half-screen windows", detail: "The dashboard rearranges into fewer columns when the window is narrow."),
            Item(icon: "text.quote", title: "A kind note", detail: "When the app opens, a short note shows under your welcome. Turn it off in Settings, under your name."),
            Item(icon: "person.2", title: "Group study", detail: "When the host ends a group session, everyone gets the celebration. History shows who you studied with."),
        ]),
        ("0.24.0", [
            Item(icon: "square.grid.2x2", title: "Widgets in Progress", detail: "The Dashboard is now a board of widgets. Drag one to move it, right-click to pick small, medium, large or extra large, and use Edit widgets to add or remove them. Click the dashboard's name to make another one. In depth has everything that was under See more."),
            Item(icon: "keyboard", title: "Shortcuts from any app", detail: "In Settings → Shortcuts, set keys to start or pause, go to the next block or break, skip a break, end the session or show the window. They work while you're in another app, so after the bell you can start your break without switching back."),
        ]),
        ("0.23.0", [
            Item(icon: "sidebar.left", title: "A shorter sidebar", detail: "Four places instead of seven: Focus, Tasks, Progress and Settings. The sidebar hides until you move the pointer to the window's left edge."),
            Item(icon: "chart.bar.xaxis", title: "Progress", detail: "The Dashboard, History, your plan and your mood are now in Progress. Overview shows your week, plan, peak hours and recaps, and See more at the bottom has the full details."),
            Item(icon: "wind", title: "One Reset", detail: "When you're drifting mid-block or after a rough block, Reset suggests one thing: a walk, writing it out, a guided breath or a proper rest, and you can pick another. Choose what plays during it in Settings."),
            Item(icon: "paintpalette", title: "Four themes up front", detail: "Match system, Black Ice, London and Layla are listed first. More themes in Settings has the rest."),
            Item(icon: "checklist", title: "A shorter setup", detail: "First launch asks how you like to work, then starts your first block."),
            Item(icon: "text.alignleft", title: "Plainer words", detail: "Text across the app is shorter and says only what you need."),
            Item(icon: "scroll", title: "Slim scroll bars", detail: "Scroll bars are a thin line with no track, even with a mouse connected."),
        ]),
        ("0.22.15", [
            Item(icon: "wind", title: "Breathe together", detail: "When a study group's leader starts a block with the opening breaths, everyone breathes in step and the block starts for all of you at once."),
            Item(icon: "person.2", title: "Group timers follow reliably", detail: "A friend's timer now follows the group even when your Macs' clocks disagree. The Together window shows the leader's timer and when you last heard from it."),
        ]),
        ("0.22.14", [
            Item(icon: "person.2", title: "Joining a group fixed", detail: "Before, every attempt to join a study group failed. If two of you start a group by mistake, the one nobody joined shows the other group to join instead."),
        ]),
        ("0.22.13", [
            Item(icon: "person.2", title: "Study together", detail: "One of you starts a group from Together on the Focus screen, friends in the same room join, and everyone's timer runs the same blocks and breaks. It uses Bluetooth and Wi-Fi, not the internet, and shares only the timer and your first name."),
            Item(icon: "figure.walk", title: "Help when focus slips", detail: "After a rough block, your break suggests a walk if you felt restless, a brain dump or guided reset if you felt scattered, or a proper rest after two tough blocks in a row. Mid-block, Drifting? offers a one-minute reset, a place to park what's on your mind, or ten more minutes to finish small."),
            Item(icon: "clock", title: "Your peak hours", detail: "The Dashboard shows your best two hours, where you finish the most blocks and rate them highest, and your toughest stretch."),
            Item(icon: "chart.line.downtrend.xyaxis", title: "The plan waits for your rating", detail: "Two Restless or Scattered blocks in a row step your plan back a level, and it won't climb right after a rough one. Click a shorter bar on the ladder to step down yourself."),
            Item(icon: "rectangle.on.rectangle", title: "Look before you switch", detail: "Clicking Short rest or Long rest while a block runs no longer stops it. The timer keeps going until you press Start short break or Start long break."),
        ]),
        ("0.22.12", [
            Item(icon: "light.max", title: "A glow when time's up", detail: "When a block or break ends, and at each overtime reminder, the edges of your screen glow, even over a full-screen app and with the sound off. Try it or turn it off in Settings. Notifications also no longer stop when a block runs into overtime."),
            Item(icon: "menubar.rectangle", title: "Menu bar styles", detail: "In Settings → Menu bar, swap the timer chip for three bars that empty as the block runs, your own picture, or Minimal (the time left or a percentage), in the menu bar's colour or any other. You can also hide Pomofocus from the menu bar there."),
            Item(icon: "book", title: "Study away from the screen", detail: "If your Mac locks or sleeps while you work on paper, the block keeps counting to the bell instead of pausing. If you're away past the bell, Pomofocus asks whether you were still focusing, and Count it adds that time."),
            Item(icon: "sun.max", title: "Today includes the block you're in", detail: "The Today total on the Focus screen now counts the running block, as the menu bar and Cinema already did."),
        ]),
        ("0.22.11", [
            Item(icon: "magnifyingglass", title: "Pomofocus in Spotlight", detail: "Search Spotlight for Pomofocus to start a block, pause, resume, skip a break or end a session. Siri knows them too: say \"Start focus in Pomofocus\"."),
            Item(icon: "menubar.rectangle", title: "A lighter menu bar timer", detail: "The clock in the menu bar panel now uses almost no power, like the big clock on the Focus screen."),
        ]),
        ("0.22.10", [
            Item(icon: "rectangle.stack", title: "Your year in focus", detail: "A few cards on your year: hours, biggest month, where the time went, rhythm, longest streak and how it felt, ending with a shareable image that shows only numbers. Open it from the Dashboard, and in December it's offered to you."),
            Item(icon: "playpause", title: "Buttons on the widget and in Control Center", detail: "Start, pause, resume, skip a break or end a session from the desktop widget, or add the buttons to Control Center or the menu bar. The same actions work in Shortcuts and as links like pomofocus://pause."),
            Item(icon: "chart.bar", title: "Hours by week", detail: "A Dashboard chart of your focus hours for each of the last 12 weeks, with your weekly average and this week against the same point last week. Total focus time now shows how much ran past the bell, and Completed sessions shows how many blocks you ended early."),
            Item(icon: "leaf", title: "Lighter on your Mac", detail: "A running timer uses about a third of the power it did while the window is in view, and almost nothing when it's hidden. The menu bar and widget now tick on the same second."),
            Item(icon: "calendar", title: "Your week", detail: "Each week starts with a look back at your focus, best day and time, top list and mood, plus one suggestion for the week ahead. Open it from the Dashboard."),
            Item(icon: "moon", title: "Do Not Disturb during focus", detail: "Turn on Silence notifications during focus in Settings → Experience and Do Not Disturb comes on with each block, then off for your break."),
            Item(icon: "checklist", title: "A short setup", detail: "First launch asks how you like to work, your daily goal, a theme, a sound and a few extras, all optional. Run it again from Settings → Experience."),
            Item(icon: "clock", title: "The time of day", detail: "A clock at the top of the timer shows the current time. Turn it off in Settings → Experience."),
        ]),
        ("0.22.9", [
            Item(icon: "heart.text.square", title: "Daily mood check-in", detail: "Like State of Mind on iPhone: slide to how today feels, then add a word or two, what's behind it and a note. The Dashboard shows your mood over 30 days and five weeks, and it stays on this Mac."),
        ]),
        ("0.22.8", [
            Item(icon: "building.columns", title: "Skyline in Cinema", detail: "With a dark theme, press Skyline (or S) in Cinema to put Westminster at night along the bottom of the screen."),
            Item(icon: "square.on.square.dashed", title: "Glass", detail: "The Glass slider in Settings → Appearance turns the timer, cards and panels from solid to see-through."),
            Item(icon: "cloud.rain", title: "London", detail: "A theme of Westminster across the Thames on a rainy night, with Big Ben at the real time and the Eye turning at its real speed. Turn on rain or a storm in Settings."),
            Item(icon: "wind", title: "Focus reset", detail: "Short guided sessions over rain, binaural beats, meditation music or the voice alone. The window clears to a breathing flower that follows the voice."),
            Item(icon: "captions.bubble", title: "Captions", detail: "Turn on Focus reset captions in Settings to follow along without sound."),
            Item(icon: "calendar", title: "Up next in Cinema", detail: "Under the clock, Cinema shows your next calendar event, how soon it starts and when."),
            Item(icon: "chevron.down.circle", title: "Settings fold up", detail: "Each section folds to its heading and a summary, like your timer lengths."),
            Item(icon: "calendar.day.timeline.left", title: "Fewer blocks on the timeline", detail: "The running block shows where it ends with lined shading, and extra blocks no longer stack underneath."),
        ]),
        ("0.22.7", [
            Item(icon: "calendar.day.timeline.left", title: "Timeline during focus", detail: "The timeline stays open while you focus and shows your next break and block."),
        ]),
        ("0.22.6", [
            Item(icon: "figure.stairs", title: "Easing back in", detail: "After a few days off, blocks start shorter and add five minutes each time you finish one, until you're back at your level."),
            Item(icon: "arrow.down.right", title: "Shorter after a tough block", detail: "Give up on a block, cut it short or rate it Scattered, and the next one is five minutes shorter. A good block puts it back."),
            Item(icon: "circle.inset.filled", title: "Your rating counts", detail: "Flow blocks count twice toward your next level. Scattered or Restless ones don't count as held."),
            Item(icon: "cup.and.saucer", title: "Breaks that fit the block", detail: "After a block full of pauses, or one you kept going long past the end, the break is five minutes longer."),
        ]),
        ("0.22.5", [
            Item(icon: "arrow.down.app", title: "Updates from protected folders", detail: "If Pomofocus is in a folder it can't change, your Mac asks for its password instead of sending you to the website."),
            Item(icon: "hand.point.up.left", title: "Click away to close", detail: "Your focus score, the dashboard details and the plan's sources close when you click outside them."),
            Item(icon: "tv", title: "Cinema labels", detail: "Cinema's small labels no longer use wide letter spacing."),
        ]),
        ("0.22.4", [
            Item(icon: "tray.and.arrow.down", title: "Turn past work into tasks", detail: "Pomofocus offers to turn what you've been focusing on, and your lists, into tasks. You pick which."),
            Item(icon: "circle.inset.filled", title: "Quick session rating", detail: "When you end a session, pick how it felt, from Scattered to Flow."),
            Item(icon: "rectangle.on.rectangle", title: "The widget is back", detail: "Pomofocus shows up in Edit Widgets again, with your timer in three sizes."),
            Item(icon: "timer", title: "Update mid-pomodoro", detail: "Your timer keeps running through an update, and nothing pops up until the block ends."),
            Item(icon: "snowflake", title: "Black Ice, lighter", detail: "The frost now runs on the graphics chip instead of the processor."),
        ]),
        ("0.22.3", [
            Item(icon: "leaf", title: "Simpler Tasks", detail: "Tasks opens on one task with a Start button, and the rest of today is folded away."),
            Item(icon: "text.cursor", title: "Add a task by name", detail: "Type it and press Return. Length, colour and list are optional."),
            Item(icon: "play.circle", title: "A nudge to begin", detail: "After a few minutes of planning, Pomofocus suggests a task to start with. Not yet puts it away."),
            Item(icon: "slider.horizontal.3", title: "The full board", detail: "Turn off Keep tasks simple in Settings for the full board, stats and planning tools."),
        ]),
        ("0.22.2", [
            Item(icon: "circle.fill", title: "Update banner", detail: "When a new version is out, Settings shows a red dot and a banner with Update now."),
            Item(icon: "textformat", title: "Bespoke greeting", detail: "Bespoke now greets you with only your handwritten note."),
        ]),
        ("0.22.1", [
            Item(icon: "calendar.day.timeline.left", title: "Plan your day", detail: "Drag tasks onto the timeline, or press Plan my day to fit them into your free time."),
            Item(icon: "checklist", title: "Steps inside tasks", detail: "Break a task into steps, and the next one shows on the timer while you work."),
            Item(icon: "moon.stars", title: "Wrap up the day", detail: "See what got done and move the rest to tomorrow."),
            Item(icon: "figure.stairs", title: "Warm-up after time off", detail: "After time off you start with shorter warm-up blocks, and a missed day shrinks the goal to one block."),
            Item(icon: "person.crop.circle", title: "Greeting by name", detail: "Tell Pomofocus your name and it greets you when you open it."),
            Item(icon: "arrow.down.circle", title: "In-app updates", detail: "Pomofocus tells you when a new version is out and installs it."),
            Item(icon: "pencil", title: "Edit a session", detail: "Click any session in History to rename it or move it to another list."),
            Item(icon: "arrow.triangle.branch", title: "Switch lists mid-block", detail: "Change list part-way through and the time is split between the two."),
            Item(icon: "star.leadinghalf.filled", title: "Rate once per session", detail: "By default you rate your focus when you end a session, not after every block. Change it in Settings."),
            Item(icon: "calendar.badge.plus", title: "Faster task adding", detail: "Set a task's date, length and list as you type it."),
            Item(icon: "paintpalette", title: "List colours", detail: "Pick any colour for a list. It's used everywhere, including the dashboard."),
            Item(icon: "arrow.up.arrow.down", title: "Arrange the sidebar", detail: "Drag the icons into the order you like. Settings now lives at the bottom."),
            Item(icon: "questionmark.circle", title: "What the numbers mean", detail: "Click the ? next to any dashboard number for an explanation."),
            Item(icon: "waveform", title: "Recorded sounds", detail: "Recordings of a wall clock, rain on a window and ocean waves, plus softer brown and white noise, all looping seamlessly."),
            Item(icon: "camera.macro", title: "Breathing flower", detail: "The breaths before a block show a flower that opens and closes in your theme's colours."),
            Item(icon: "text.cursor", title: "Your intention carries over", detail: "What you're working on stays for the next block until you change it."),
        ]),
    ]

    @MainActor static var current: [Item] {
        let version = Updater.shared.currentVersion
        return releases.first { $0.version == version }?.items ?? releases.first?.items ?? []
    }
}

struct WhatsNewSheet: View {
    @AppStorage("displayName") private var displayName = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    /// Decided once when the sheet opens, so the field stays put while the name is typed.
    @State private var asksForName = (UserDefaults.standard.string(forKey: "displayName") ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    let onDone: () -> Void

    private var name: String { displayName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("What's new in \(Updater.shared.currentVersion)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(NonnaTheme.terracotta)
                Text(name.isEmpty ? "What's new" : "What's new, \(name)")
                    .font(.system(size: 32, weight: .regular, design: .serif))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(WhatsNew.current.enumerated()), id: \.element.id) { index, item in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: item.icon)
                                .font(.system(size: 15))
                                .foregroundStyle(NonnaTheme.terracotta)
                                .frame(width: 30, height: 30)
                                .background(NonnaTheme.terracotta.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.system(size: 13, weight: .semibold))
                                Text(item.detail)
                                    .font(.system(size: 12))
                                    .foregroundStyle(NonnaTheme.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared || reduceMotion ? 0 : 8)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.4).delay(0.05 * Double(index)), value: appeared)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 380)

            if asksForName {
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle")
                        .foregroundStyle(NonnaTheme.terracotta)
                    TextField("What should we call you? (optional)", text: $displayName)
                        .textFieldStyle(.roundedBorder)
                }
            }

            HStack {
                Spacer()
                Button("Done", action: onDone)
                    .buttonStyle(NonnaButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(30)
        .frame(width: 520)
        .background(NonnaTheme.cream)
        .foregroundStyle(NonnaTheme.ink)
        .preferredColorScheme(NonnaTheme.colorScheme)
        .onAppear { appeared = true }
    }
}

/// "Welcome back, Sam": the app opens on a calm card in the theme's colour. The greeting
/// sharpens out of a soft blur and settles, a fine accent line draws beneath it, and then
/// the whole card dissolves to reveal the app. It never blocks a click.
struct LaunchGreeting: View {
    @AppStorage("displayName") private var displayName = ""
    @AppStorage(KindNotes.enabledKey) private var showsNote = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0 hidden, 1 greeting in, 2 dissolving away.
    @State private var stage = 0
    @State private var veil = true
    @State private var noteShown = false
    @State private var note = ""
    /// Once per launch, however many windows open.
    @MainActor private static var shown = false

    var body: some View {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        ZStack {
            if veil, !name.isEmpty {
                NonnaTheme.cream
                    .overlay {
                        RadialGradient(colors: [NonnaTheme.terracotta.opacity(0.10), .clear], center: .center, startRadius: 10, endRadius: 520)
                    }
                    .opacity(stage == 2 ? 0 : 1)
                VStack(spacing: 14) {
                    Text(Self.salutation)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .opacity(stage == 1 ? 1 : 0)
                        .offset(y: stage == 0 ? 6 : 0)
                    Text("Welcome back, \(name).")
                        .font(.system(size: 48, weight: .regular, design: .serif))
                        .tracking(-0.8)
                        .foregroundStyle(NonnaTheme.ink)
                        .opacity(stage == 1 ? 1 : 0)
                        .blur(radius: stage == 1 ? 0 : 10)
                        .scaleEffect(stage == 0 ? 0.985 : (stage == 2 ? 1.015 : 1))
                    Capsule()
                        .fill(NonnaTheme.terracotta)
                        .frame(width: stage == 1 ? 120 : 0, height: 1.5)
                        .opacity(stage == 1 ? 0.9 : 0)
                    if !note.isEmpty {
                        Text(note)
                            .font(.system(size: 18, weight: .regular, design: .serif).italic())
                            .foregroundStyle(NonnaTheme.secondaryInk)
                            .multilineTextAlignment(.center)
                            .padding(.top, 6)
                            .opacity(noteShown && stage == 1 ? 1 : 0)
                            .offset(y: noteShown ? 0 : 6)
                            .blur(radius: noteShown ? 0 : 4)
                    }
                }
                .compositingGroup()
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task {
            guard !Self.shown, !displayName.isEmpty else { veil = false; return }
            Self.shown = true
            if showsNote { note = KindNotes.next() }
            // A note to read keeps the card up a little longer.
            let hold: Double = note.isEmpty ? 2.1 : 3.4
            if reduceMotion {
                stage = 1
                noteShown = true
                try? await Task.sleep(for: .seconds(hold - 0.5))
                stage = 2
                veil = false
                return
            }
            // Let the window finish its first layout so nothing competes with the motion.
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 1.1)) { stage = 1 }
            // The note comes in once the greeting has settled.
            try? await Task.sleep(for: .seconds(0.7))
            withAnimation(.easeOut(duration: 0.9)) { noteShown = true }
            try? await Task.sleep(for: .seconds(hold - 0.7))
            withAnimation(.timingCurve(0.65, 0, 0.35, 1, duration: 0.9)) { stage = 2 }
            try? await Task.sleep(for: .seconds(0.95))
            veil = false
        }
    }

    private static var salutation: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
    }
}

/// Short kind lines for the launch greeting. One a launch, never the same one twice in a row.
enum KindNotes {
    static let enabledKey = "launchKindNote"
    private static let lastKey = "launchKindNoteLast"

    static let all = [
        "Don't forget to smile.",
        "Drink some water.",
        "You've done hard things before.",
        "Small steps still count.",
        "Be kind to yourself today.",
        "One block at a time.",
        "Unclench your jaw. Drop your shoulders.",
        "It's okay to start small.",
        "Progress over perfection.",
        "Take a deep breath first.",
        "Your future self will thank you.",
        "Rest is part of the work.",
        "Proud of you for showing up.",
        "Today is a fresh page.",
        "You've got this.",
        "Go easy on yourself.",
        "Done is better than perfect.",
        "A little every day adds up.",
        "Stretch, then start.",
        "Celebrate the small wins.",
        "Remember why you started.",
        "Focus on what you can control.",
        "Good things take time.",
        "You're doing better than you think.",
        "Sit up straight and smile.",
        "It's okay to ask for help.",
        "Every expert was a beginner once.",
        "Start where you are.",
        "Keep going.",
        "Make today a good one.",
    ]

    static func next() -> String {
        let defaults = UserDefaults.standard
        let last = defaults.object(forKey: lastKey) as? Int
        let choices = all.indices.filter { $0 != last }
        let index = choices.randomElement() ?? 0
        defaults.set(index, forKey: lastKey)
        return all[index]
    }
}
