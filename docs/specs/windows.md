# Teknikal Dive on Windows

Status: approved 28 Dec 2026. Builds on [the first spec](teknikal-dive.md).

## Goal

Someone with a Windows PC downloads one .exe from GitHub Releases, runs it, and uses Teknikal Dive the
way it works on a Mac: talk, watch it click and type, say yes or no before it sends, deletes or pays.

## Flows

1. **Install.** `Teknikal-Dive-Setup.exe` from Releases. Installs for this user only, no admin rights,
   with a Start menu entry and a normal uninstall. Nothing else to install but Claude Code.
2. **First run.** One window: Claude Code found and signed in, the microphone allowed, a speech key.
   Windows needs no permission for seeing the screen or for clicking and typing.
3. **Everything daily is the same.** Tap the hotkey to listen, hold it to talk, type in the bar, steer
   while it works, move the mouse to hold it, Esc twice to stop it, Allow / No, the two switches in the
   bar, replies read aloud, its own blue cursor, drag the bar, Ctrl + and Ctrl - for the text size.
   The hotkey starts as Ctrl Alt D. The app lives in the notification area.

## Out of scope at first

- The brain, learning, asks from an assistant, and the user's own hotkeys (Karabiner is Mac only). They
  come after the first Windows release, on the same core.
- Windows 10, which Microsoft stopped supporting in October 2025. It may run there, but is not tested.
- A native ARM build: ARM PCs run the x64 one through Windows' own emulation, which CI tries.
- Microsoft Store and auto update.

## Constraints

- **One core.** `DiveCore` (the Claude session, steps, ask-first rules, speech, talk detection) stays one
  Swift package for both systems. Dive took 24 pull requests in its first two days; two copies would drift apart.
- **Ask first must be as strict as on the Mac.** Today it knows apps by their Mac names and Command Return.
  Windows needs its own list (whatsapp.exe, telegram.exe, slack.exe, olk.exe, chrome.exe...), Ctrl Enter,
  and Delete in Explorer. No Windows build goes out before these have tests of their own.
- **Windows it cannot control.** An app run as administrator ignores clicks and keys from a normal app.
  Dive says so instead of failing in silence.
- Password fields are never read or typed into: Windows marks them, like the Mac does.
- Keys go in Windows Credential Manager. Claude Code stays the user's own, unmodified.
- **Not signed.** Windows shows "Windows protected your PC" and the user presses More info, Run anyway. PCs
  with Smart App Control on can block it outright. Microsoft's own signing service (from 9.99 dollars a
  month) does not take companies or developers in Indonesia. Signed later through the Microsoft Store or a
  certificate from another seller.

## Tried on a real Windows machine, 27 Dec 2026

On GitHub's Windows Server 2025 machine, with a throwaway program. Not a normal PC, and no microphone.

- The core compiles as it is, but for the socket to Claude. Of its 100 tests, 93 passed, 6 need real keys and were
  skipped, and 1 failed because it runs a bash script, which Windows does not have.
- Claude Code installs and starts there, in `%USERPROFILE%\.local\bin\claude.exe`.
- The bridge that takes Claude's calls to the app answered over a private socket.
- Typing into Notepad arrived whole, Japanese included. Reading its 27 elements took 46 ms the first time, then
  16 ms or less. A picture of the screen worked.
- One thing to fix: a request to a server that is not there gave up only after 300 s on Windows. Speech needs a time
  limit of its own.
- Not tried: the microphone, echo, the bar, the blue cursor, big apps like Edge or WhatsApp, a request to real Claude.

## Done when

- [ ] On a clean Windows 11 PC: download, run, first request works, without opening a terminal except for Claude Code.
- [ ] Hotkey, "buka Notepad, tulis beli kopi", and the text is there.
- [ ] Listening left on: three requests in a row by voice, no key pressed between them.
- [ ] A task over two apps: copy from a page in Edge into Notepad.
- [ ] A message in WhatsApp stops at Allow / No, and No sends nothing.
- [ ] Moving the mouse holds it, Esc twice stops it within 0.3 s.
- [ ] A reply read aloud stops when the user talks over it, on laptop speakers.
- [ ] CI drives the real app on Windows on every pull request, like it does on the Mac.
- [ ] The release holds the .dmg and the .exe, under the same version.
- [ ] Nothing changes on the Mac: its CI stays green through every step.

## Plan

- `DiveCore`, shared: what is Mac only in it today moves behind one description of the system (its name in the
  prompt, its keys, its messengers and browsers). The bridge to Claude is the app itself in place of `nc`.
- `CWindows`, a small C++ part: reading the screen (UI Automation), clicks and keys (SendInput), pictures,
  the hotkey, the notification area.
- `TeknikalDiveWindows`, Swift: the same flow as the Mac's Model. The bar and settings are drawn with WebView2,
  which comes with Windows 11. The bar's page also holds the microphone and the speaker, with the echo canceller
  browsers use for calls. The blue cursor is a see-through window that clicks pass through.
- Inno Setup, already on GitHub's Windows machines, makes the installer. It carries Swift's own files, because
  Swift cannot yet put them inside one program on Windows, and fetches WebView2 when a PC lacks it. The release job
  builds both files and publishes only when both passed.

## Tasks, one pull request each

1. The core builds and passes its tests on Windows, in CI.
2. System descriptions: prompt, keys, ask-first rules for Windows, with tests.
3. Reading the screen and acting, proven on Notepad and a page in Edge in CI.
4. Bar, settings, notification area, hotkey, hold and stop.
5. Microphone, speech keys, replies read aloud, talking over them.
6. The blue cursor and its label.
7. Installer, and the .exe in the release. CI installs it on Windows 11 for ARM too, the Windows a Mac runs in a
   virtual machine.

## Version

Windows starts at 1.0.0 as well: its .exe joins the 1.0.0 release that already holds the .dmg. `VERSION` stays where
it is until then. After that both files are built and published together, under one number.

## Decided, 28 Dec 2026

1. The first Windows release goes without the brain, learning, asks from an assistant and the user's own hotkeys.
2. It is tried first in Windows 11 in a virtual machine on Farhan's Mac, later on a real laptop. The parts only a
   real PC can prove, its microphone and its speakers, stay open in "Done when" until then.
