# widget-pill

A small floating macOS sidebar pill inspired by the iPhone Dynamic Island.

There are already plenty of Dynamic Island clones for Mac, but none of them fit the specific set of things I check and touch every day. I built this to keep a few small controls on the right edge of my screen so I do not have to keep switching apps, revealing the Dock, or opening Control Center while working.

It is one morphing native Cocoa panel (`hud/GeminiHUD.m`) with zero third-party dependencies. Two-finger swipe left or right on the trackpad (or click the dots at the bottom) to move between widgets.

## What is in it

- **Gemini Tracker:** Shows 5-hour quota, weekly quota, active session context, and prefix cache hit rate.
- **Spotify:** Displays the current track and artist with previous, play/pause, and next buttons. Uses local AppleScript and `com.spotify.client.PlaybackStateChanged`, so there are no API keys or OAuth setup.
- **Firefox:** Quick launcher using the classic Mac OS X Firefox icon. Brings the existing window to the front or launches Firefox if it is closed.
- **Live Clock:** A wider horizontal retro 7-segment clock displaying live macOS time (`HH:MM` collapsed, `HH:MM:SS` with date and AM/PM expanded). Click to open Clock.app.

## Build and run

Requirements: macOS and Command Line Tools (`clang`).

```bash
clang -fobjc-arc -framework Cocoa -O2 hud/GeminiHUD.m -o bin/gemini-hud-bin
./bin/gemini-hud start
```

Other daemon commands:

```bash
./bin/gemini-hud restart
./bin/gemini-hud stop
./bin/gemini-hud status
./bin/gemini-hud autostart-on
./bin/gemini-hud autostart-off
```

The first time you control Spotify, macOS will ask once for permission to let `gemini-hud-bin` control Spotify.

## Notes

- Spotify, Firefox, and Live Clock work locally on any Mac.
- The Gemini Tracker reads from `bin/statusline.py` and degrades gracefully if the Antigravity CLI is not present.
- Runtime state and personal telemetry live in `state/` and are ignored by git.
- New widgets can be added as additional pages in `hud/GeminiHUD.m`.
