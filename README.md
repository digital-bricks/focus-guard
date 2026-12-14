# Focus Guard

A tiny macOS menu-bar app that stops windows started by AI coding agents from taking your keyboard and mouse.

If you let [Claude Code](https://claude.com/claude-code) (or a similar agent) run tests on your own Mac, its test
windows keep popping up: Electron apps driven by Playwright, game engines taking screenshots, simulators. Each one
takes focus, and whatever you were typing goes into the wrong window. Focus Guard puts you back where you were.

## How it works

- It listens for every app that comes to the front.
- It walks that app's parent processes. If one of them is a Claude Code process (an executable named `claude`), an agent
  started the window.
- Unless you clicked that window in the last second, it gives focus straight back to the app you were using.
- Apps you open yourself (Dock, Finder, Spotlight) have `launchd` as their parent, so it never touches them.

There's no network access, no telemetry, and the app is a single Swift file you can read in a few minutes.

## Install

Needs macOS 13+ and the Xcode command-line tools (`xcode-select --install`).

```bash
git clone https://github.com/digital-bricks/focus-guard.git
cd focus-guard
./install-login.sh          # builds it and starts it now and at every login
```

When macOS asks, allow **Focus Guard** under System Settings → Privacy & Security → Accessibility. Without it, macOS 14+
often ignores a background app's request to bring another app forward.

Just try it, without the login item: `./build.sh && open "Focus Guard.app"`. Remove the login item: `./install-login.sh --remove`.

## Use

- **◉** in the menu bar: on. **◌**: paused.
- The menu pauses it, and lists the windows it sent back today.
- `touch ~/.focus-guard-paused` pauses it from a script. Delete the file to resume.
- Log: `~/Library/Logs/FocusGuard.log`

## Limits

- An app an agent starts with `open` has `launchd` as its parent, so Focus Guard can't tell it from one you opened yourself.
- A window that floats above everything (`alwaysOnTop`) loses focus but stays visible.
- Switching to a test window with ⌘-Tab counts as not clicking, so Focus Guard sends you back. Pause it first, or click the window.
- Other agents: change the `execName(cur) == "claude"` check in `FocusGuard.swift`.

The real fix is tests that never take focus at all (headless browsers, `--headless` engines, Electron windows shown with
`showInactive`). Focus Guard catches whatever still gets through.

## Licence

MIT
