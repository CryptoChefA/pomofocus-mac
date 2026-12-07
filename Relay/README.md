# Pomofocus relay

The Cloudflare Worker that online study groups and crews talk through. It passes each message to
everyone else in the same room and keeps nothing. Messages are sealed on the Mac with
AES-GCM, using a key made from the group code (`Sources/PomodoroNonna/GroupCode.swift`), so
the relay can't read them. A room takes up to 8 people. Crews send "ping" every 50 seconds to keep their line open; Cloudflare answers "pong" without waking the room.

Run it locally:

    npx wrangler dev

then point a test copy of the app at it:

    defaults write org.pomodorononna.app groupRelay ws://127.0.0.1:8787

Deploy:

    npx wrangler deploy
