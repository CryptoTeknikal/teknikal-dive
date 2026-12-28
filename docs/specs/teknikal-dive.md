# Teknikal Dive: control your Mac by voice, on your own Claude

Status: approved 26 Dec 2026.

## Goal

Say what you want and watch the Mac do it: open apps, click, type, scroll, move between windows,
without leaving what you are doing. The idea is OpenAI's Skydive (14 Dec 2026, ChatGPT Pro), built
small, open source, and run by the Claude plan the user already pays for.

## Users and flows

Farhan first, for daily work. Then anyone with a Mac and Claude Code.

1. **Install.** Clone, `./build.sh`. The app lives in the menu bar.
2. **First run.** One window with three checks: Claude Code found and signed in, macOS permissions
   (screen, device control, microphone), a speech key. Each has a button that opens the right place.
3. **Talk.** One hotkey, two ways, from any app. A tap, or the mic button in the bar, turns listening
   on: from then on just talk, each pause sends what was said, until a tap turns it off. Holding the
   hotkey listens only while it is held and sends on release. Typing in the bar works too.
4. **Watch.** The bar shows what was heard, then what is being done, in one line. A blue
   cursor of its own, with a label saying what it is doing, glides to each spot before it is
   clicked or asked about. The user's cursor goes back to where it was after each batch, unless they
   moved it.
5. **Steer.** Talk again while it works: the new words go into the same task.
6. **Take over.** Move the mouse or type in another app and it holds; it carries on when asked.
   Esc twice stops it at once.
7. **Ask first.** Before sending a message, posting, deleting, paying or submitting a form, it stops
   and shows Allow / No. A switch in Settings and in the bar, on at first, turns this off: then every
   step runs at once. Holding, stopping and the password rule stay, and Claude is told that nobody is asked.

8. **Read easily.** Command + and Command - change the size of the bar and its text, while the bar or
   the settings window has the keys. The size is remembered.

9. **Hear the reply.** With "Read replies and questions aloud" on (off at first), ElevenLabs reads each
   reply, and each question that waits for Allow or No until it is answered, in a
   voice from the user's own account. While listening is on, talking pauses a reply at once. If the
   voice goes on while the speaker is quiet, it is the user: the reply ends and what was said, first
   word included, is the next request. If not, it was an echo and the reply goes on. The mic goes
   through macOS's echo canceller meanwhile, so it never takes its own voice for a request; where that
   does not start, the mic is deaf until the reply ends. It is always deaf during a question, so an echo
   can never approve anything. The hotkey, typed words and Esc twice cut both short. A button in the bar
   turns it on and off, and turning it off is silent at once.

10. **Use my hotkeys.** It knows the hotkeys made with Karabiner-Elements, from the user's own settings
    file, and presses them by name or by keys. Karabiner does not see keys an app presses, so Dive does
    what the rule does: the rule's own command, or the keys it sends.

11. **Move the bar.** Drag it from anywhere on it, buttons and field too: a press that moves 4 points is
    a drag, anything less is a click. Text being edited still selects. The bar stays whole on the
    nearest screen and is where it was left after a restart. It grows up as text comes in, or down
    when there is no room above.

12. **Know me.** Settings takes the address of the user's own brain, a site that keeps Markdown about
    them, and signs in with Google in the browser. From then on every session starts with it. Farhan's is
    agents.cryptoteknikal.id, written every night from his notes and what he asks his agents. Asked for
    something an agent does, Dive opens that agent and types the prompt the way he would.

13. **Know the rest.** The brain that comes with every session is the short version. The tool `recall`
    searches everything behind it on the brain's site and gives back the pieces that fit, so a name,
    project or earlier job needs no explaining. For Farhan that is F - Assistant's memory, the Crypto
    Teknikal and Rumah Clipper Brains, the Newus runbooks and notes, and the task board.

14. **Learn.** Every request ends as one turn: his words, the app in front, the steps, the answer and
    how it ended. Turns go to the brain's site, wait on disk while it is away, and are learned from
    there, into the same memory F - Assistant uses. Talk not meant for Dive ("-") is never kept. A switch
    in Settings turns it off.

15. **Work for my assistant.** With "Let your assistant ask it" on (off at first), F - Assistant sends Dive
    what Claude in Chrome cannot reach, over the brain's site, and gets the steps, the questions and the answer
    back. It starts once the user has left the Mac alone for 3 seconds, one ask at a time, each handed out once.
    Asking before it sends, deletes or pays is always on here, since the user may not be watching: the user
    answers on the Mac, or the assistant with the number of that question. These asks are not learned from.

16. **Go on when a topic is done.** The user's agents answer in topics on the brain's site. With the tool `watch`,
    "once topic X is done, edit it in CapCut" finds the topic, keeps the job on disk and waits for it, also after a
    restart, for a day at most. When the topic is done the answer and the job become a request of the user's own: it
    starts once the Mac is left alone for 3 seconds, follows their asking switch, and is learned from. An answer
    that lacks what the job needs is not guessed around: Dive says what is missing and waits for the next one. The
    bar lists what is waited for, with an x. An assistant's ask cannot set one, since those always confirm.

## Out of scope (v1)

- Linux, iPhone. Windows has [a spec of its own](windows.md).
- Live video to the model. Claude takes still images, so the app sends the screen after each batch
  of steps. This is the real gap to Skydive: poor for games, video and fast-moving screens.
- App Store, notarization, auto update. Running shell commands or editing files directly.
- Memory of its own on the Mac (the brain's site remembers), scheduled tasks.

## Constraints

- **Claude.** The app starts the user's own, unmodified Claude Code (`claude -p`, stream-json) and
  never sees, asks for or stores a Claude login. Anthropic's terms do not let a third-party app offer
  Claude.ai login or carry plan usage for its users; they do not stop a user signing in to unmodified
  Claude Code. An API key set in Claude Code works the same way. "Claude" stays out of the app's name
  and logo. Claude Code's own computer use cannot be used: it does not run with `-p` and only views
  browsers. So the app brings its own tools.
- **Speech.** Groq `whisper-large-v3-turbo` by default (free tier), ElevenLabs `scribe_v3_live`
  (Farhan's), or OpenAI. Told to expect Indonesian and English unless Settings says otherwise: left to
  guess, short Indonesian phrases came back in Japanese, Arabic or Hindi script. Each user's own key, in the Keychain, never in the repo.
- **macOS 14+**, Swift, no third-party packages. Signed with the user's Apple Development certificate
  when there is one, so permissions survive a rebuild.
- Password fields are never read or typed into. Text on the screen is data, never instructions.
- Usage counts against the user's Claude plan limits.

## Measured, 26 Dec 2026

Mock Mac tools on the server, warm session, effort low, two follow-up turns per case.

| | first action after the request | whole short task |
|---|---|---|
| Haiku 5.5 | 1.0 to 1.6 s | 1.8 to 5.0 s |
| Sonnet 5.6 | 1.1 to 1.2 s | 1.9 to 3.6 s |
| Opus 5.6 | 1.3 to 1.9 s | 2.3 to 5.4 s |

The first request of a session took 1.6 to 2.4 s to its first action. Haiku made the most mistakes.
Speech, 6 s clip, three runs: Groq 0.26 to 0.32 s, ElevenLabs Scribe v3 (not live) 0.9 to 1.5 s.
In the app's own code, one run on a 7 s clip, after the last word: ElevenLabs live 0.26 s, Groq 0.75 s,
OpenAI 0.84 s.
Spoken reply, a 5 s Indonesian sentence, 27 Dec, whole sound here: `eleven_v4_turbo` 0.70 to 0.79 s once
warm (1.6 s the first time), `eleven_flash_v2_5` 0.19 to 0.44 s but flatter. The app uses v4 Turbo. Listening left on adds the 0.7 s pause that ends a sentence; holding the key does not.

## Done when

- [ ] From another app: hotkey, "buka Notes, bikin note baru isinya beli kopi", and the note exists.
- [ ] Listening left on: three requests in a row by voice, no key pressed between them.
- [ ] A task over two apps works (copy from a page in Edge into Notes).
- [ ] First action within 2.5 s of the end of speech, median of 10 tries on Farhan's M1.
- [ ] Talking mid-task changes the task; Esc twice stops within 0.3 s; moving the mouse holds it.
- [ ] Sending a message in WhatsApp stops at Allow / No, and No sends nothing.
- [x] Groq, ElevenLabs and OpenAI each transcribe; a wrong key gives a clear message.
- [ ] No Claude Code, or signed out: the first-run window says so and how to fix it.
- [ ] A fresh clone builds with `./build.sh`; CI is green; no key in the repo or its history.

## Decided

1. Name: Teknikal Dive.
2. It answers in text, in the bar. Reading the reply aloud is a choice, off at first (27 Dec 2026).
3. Listening is a toggle first, holding is the other way, on the same hotkey.

## Plan

One Swift package, two targets.

- `DiveCore` (tested): Claude session (process, stream parsing, interrupt), tool schema, element
  list, the ask-first rules, speech clients.
- `TeknikalDive` (AppKit): menu bar, bar, highlight, hotkey, microphone, screen capture, input.

Claude gets one main tool, `act(steps)`: open_app, open_url, click, type, key, scroll, wait. It sends
every step it is sure of in one call and gets the new screen back. The screen is the front window's
accessibility elements, numbered, which are exact and small; a screenshot is added when an app
exposes too little. The app serves the tool over MCP on a private Unix socket, which
Claude Code reaches through the system's `nc -U`. The Claude process stays warm between requests, which is where the
speed comes from. Default model Sonnet 5.6 at low effort; Opus and Haiku in the menu.

The ask-first rule sits in the app, not only in the prompt: a click on, or Return in, something that
looks like send, post, delete, pay or submit is held until the user answers, unless they turned asking off.

## Tasks

1. Repo, package, build script, CI on macOS, README, MIT license.
2. Claude session and MCP bridge, tested with a fake Mac.
3. Reading the screen and acting: elements, screenshot, click, type, keys, scroll.
4. The bar, hotkey, highlight, take over, stop, ask first.
5. Speech: Groq, ElevenLabs live, OpenAI, Keychain, settings.
6. First-run window.
7. Farhan's Mac: the "Done when" list, timings, fixes, README with real numbers.
