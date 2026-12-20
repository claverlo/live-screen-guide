# Live Screen Guide

**AI-guided, step-by-step help on your own screen.** A red arrow points at the next thing to click and a voice reads the step out loud, while Claude watches your screen and works out what comes next.

It was made for people who find written instructions hard to follow: someone who isn't technical, an older relative, a veteran getting set up with online services. **You always do the clicking.** The guide only points and explains, so you stay in control and learn as you go.

## How it works

```
 You click  ──►  guide.ps1 notices the click and saves a fresh screenshot (with a grid)
                     │
                     ▼
            Claude Code reads the screenshot and decides the next step
                     │
                     ▼
            Claude writes target.json  ──►  the red arrow moves there and the step is spoken
```

- **`guide.ps1`**: the watcher. It draws a see-through, click-through overlay with the arrow and watches for clicks and screen changes. It prints one short event line per change (`CLICK`, `CHANGED`, `WATCHING`), which Claude Code's Monitor tool turns into a wake-up.
- **`common.ps1`**: Windows helpers for screen capture, change detection and the arrow overlay window. The overlay is hidden from its own screenshots, so Claude always sees the real screen.
- **`point.ps1`**: moves the arrow by hand (`-X 640 -Y 120 -Label "Click File" -Speak`, or `-Clear`).
- **`screenshot.ps1`**: takes a one-off screenshot with the grid.
- **`session-start.ps1`**: an optional Claude Code SessionStart hook that switches the guide on in every new chat.

## Design choices

- **The person stays in charge.** The tool never clicks, types or signs in for anyone. It only points.
- **Privacy:** screenshots stay on the computer. Clicks and changes inside the chat window itself are ignored, and the guide goes quiet when nobody is using it.
- **Speed:** the arrow moves the moment Claude writes a small JSON file, with no app start-up delay, and it disappears when you click it.
- **Safety:** if the screen changes under the arrow, the arrow is cleared, so it never points at something that's gone.

## Run it (Windows 10/11 with Claude Code)

1. Put this folder anywhere, for example `C:\live-screen-guide`.
2. Add instructions like these to your `~/.claude/CLAUDE.md`:

   > When I ask how to do something on my computer, start the watcher with the Monitor tool:
   > `powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "C:/live-screen-guide/guide.ps1"`
   > On each event, read `screen.png`, then point with
   > `echo '{"ix":<x>,"iy":<y>,"label":"Click File","speak":true}' > C:/live-screen-guide/target.json`.
   > Say each step in one short line. Never click for me.

3. Ask Claude something like *"How do I pin a repository on GitHub?"* and follow the arrow.

## Built with

PowerShell, C# (Windows Forms and Win32 calls, compiled inline), Windows speech, and [Claude Code](https://claude.com/claude-code).
