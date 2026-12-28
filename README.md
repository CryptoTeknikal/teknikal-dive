# Teknikal Dive

Say what you want and watch your Mac or Windows PC do it: open apps, click, type, scroll. It runs on the Claude
plan you already have, through your own Claude Code. By Crypto Teknikal.

## What you need

- A Mac with macOS 14 or later, or a PC with Windows 11.
- [Claude Code](https://code.claude.com/docs/en/setup), signed in: run `claude` once.
- A speech key. [Groq](https://console.groq.com/keys) is the default and has a free tier. ElevenLabs
  and OpenAI work too, and are paid.

## Install on a Mac

1. Download `Teknikal-Dive.dmg` from [Releases](https://github.com/CryptoTeknikal/teknikal-dive/releases/latest),
   open it, and drag Teknikal Dive to Applications.
2. Open it. macOS stops it the first time, because it is not notarized by Apple: press Done, then go to
   System Settings > Privacy & Security, scroll down and press Open Anyway.

The settings window opens by itself and shows what is still missing: Claude, three permissions, and
the speech key. The app then lives in the menu bar. macOS asks once in a while whether it may still
record the screen: that is macOS's own reminder.

## Install on Windows

1. Download `Teknikal-Dive-Setup.exe` from [Releases](https://github.com/CryptoTeknikal/teknikal-dive/releases/latest)
   and run it. It installs for you only and needs no admin rights.
2. Windows shows "Windows protected your PC", because it is not signed: press More info, then Run anyway. A PC
   with Smart App Control on can block it outright.

The settings window opens by itself and shows what is still missing: Claude and the speech key. The app then
lives in the notification area, next to the clock. It works like it does on a Mac, with these differences:

- The hotkey is Control Alt D, and the text size is Control + and Control -.
- An app that runs as administrator takes no clicks or keys from it.
- [Your brain](#your-brain), [your assistant](#your-assistant) and your own hotkeys are not on Windows yet.
- Your keys stay in Windows Credential Manager.

## Use

The hotkey is Control Option D, from any app. You can change it in Settings.

| | |
|---|---|
| Tap the hotkey, or the mic in the bar | It listens until you tap again. Just talk: every pause sends what you said |
| Hold the hotkey | It listens while you hold it and sends when you let go |
| Type in the bar | The same, without speaking |
| Talk while it works | It changes course |
| Move the mouse, or type somewhere else | It waits. Talk or press play to go on |
| Press the hand in the bar | It asks before it sends, deletes or pays (blue), or does everything at once |
| Press the speaker in the bar | It reads replies and questions aloud (blue), or stays quiet, at once |
| Drag the bar, from anywhere on it | It moves, and stays where you put it |
| Esc twice | It stops, also when it is reading a reply aloud |
| Command + and Command - | Bigger and smaller text, after a click in the bar's text field or in Settings |

It also knows your own hotkeys, when you make them with
[Karabiner-Elements](https://karabiner-elements.pqrs.org): it reads what each one does from its rule's
description, and presses them for you, by name ("open Agent Support") or by keys ("caps lock F").

It works with a cursor of its own: a blue arrow that glides to each spot, with a label saying what it is
doing. The Mac has only one real cursor, so yours jumps there for the click and then goes back to where
you left it.

Before it sends, posts, deletes, pays or submits, it asks. Press Allow or No, or say yes or no. It
finds these by the name of the button, by where Return is pressed, and by Claude saying so itself. A
button with no name, or an unusual one, can slip through, so keep an eye on it. It never types into
password fields.

It answers in the bar. Press the speaker there, or turn on "Read replies and questions aloud" in
Settings, to also hear it, and what it asks before you press Allow or No, in a voice you pick
from your ElevenLabs account. While it is listening, start talking during a reply and it goes quiet at
once and takes what you say. macOS's own echo canceller, the one calls use, keeps it from hearing
itself. During a question the mic does not listen, so an echo can never say yes for you: press Allow or
No, or tap the hotkey to cut in.

If you would rather watch than press Allow, press the hand in the bar, or turn off "Ask before it
sends, deletes or pays" in Settings. Everything then runs at once, also what cannot be undone. Moving the mouse still holds it,
Esc twice still stops it, and password fields stay off limits.

### Your brain

If you keep notes about yourself on a site of your own, Dive can read them: who you are, the words you
use, where your things are, what you usually ask your agents. Put the site's address in Settings, sign
in with Google, and it knows them from the first request. It can also search the rest of what your site
knows while it works, and send back what you asked and what it did, so your site can learn from it. The
switch "Learn from what you ask it" turns that off. The site needs these pages:

| | |
|---|---|
| `GET /auth/login?app=<challenge>` | Signs the user in and goes to `ctagents://signed-in/?code=<code>`. The challenge is the base64url SHA-256 of a secret Dive keeps |
| `POST /auth/app-token` | Takes `{"code", "verifier"}`, answers `{"token"}` |
| `GET /api/brain` | With the cookie `aw_session=<token>`, answers the notes as Markdown |
| `POST /api/brain/recall` | Takes `{"question"}`, answers the pieces of your notes that fit, as text |
| `GET /api/brain/asks` | Answers `{"orders": [...]}` as soon as there is one, or an empty list after 25 seconds. For the assistant, below |
| `POST /api/brain/asks/<id>` | Takes `{"state", "text", "question", "did"}`: how an ask is going |
| `POST /api/brain/topics` | Takes `{"about"}`, answers `{"topics": [{"id", "title", "agent", "state"}]}`, the ones whose name fits |
| `GET /api/brain/topics/<id>` | How that topic stands, `{"id", "title", "agent", "state", "finished", "last"}`, and `answer` and `files` once it is finished. With `wait=1` it answers when it finishes, or after 25 seconds. `after=<last>` waits for a newer answer |
| `POST /api/brain/turns` | Takes `{"turns": [{"id", "at", "app", "said", "did", "answer", "outcome"}]}`, one per request. 200 when kept |

### When a topic is done

The agents on that site work in topics, and an answer can take a while. Say "once the topic edit recipe is done,
cut the clip in CapCut", and Dive waits for it, gets the answer and does the job by itself, without you saying it
again.

- The bar shows what it waits for. Press the x there, or say so, to call it off.
- It starts once you leave the mouse and keyboard alone for 3 seconds, and waits while the Mac is locked or its
  screen is off. Moving the mouse holds it and Esc twice stops it, as always.
- It asks before it sends, deletes or pays as you set it for your own requests, and gives you 10 minutes to answer.
- When the answer only asks you something, it says so and waits for the next one.
- It keeps waiting after a restart, for a day at most. Your assistant cannot have it wait for a topic.

### Your assistant

When an assistant of yours runs next to that site, it can have Dive do things on this Mac: turn on "Let your
assistant ask it" in Settings, off at first. Dive then keeps a line open to your site and takes one ask at a
time. The bar shows what was asked, and the steps and the answer go back.

- It waits until you leave the mouse and keyboard alone for 3 seconds, and gives up after 2 minutes.
- Before it sends, posts, deletes, pays or submits, it always asks, also when "Ask before it sends, deletes or
  pays" is off. You can press Allow or No, or your assistant answers for you. After 10 minutes it is a no.
- Moving the mouse still holds it and Esc twice still stops it. It never types into password fields.
- A locked Mac takes no asks.

An order is `{"id", "do": "ask", "from", "said"}`, `{"id", "do": "answer", "question", "yes"}` or
`{"id", "do": "stop"}`. An answer counts only for the question with that number. The states are `working`,
`holding`, `asking`, and at the end `done`, `failed`, `stopped` or `refused`.

## What goes where

- **Your screen** goes to Claude, through Claude Code on your own account: the names and contents of
  what is in the front window, and a picture of the display when that is not enough. Only while you
  have a request running.
- **Your voice** goes to the speech service you chose, only when it hears someone talking and the mic
  is on.
- **Its replies** go to ElevenLabs when you have them read aloud. That uses your ElevenLabs credits.
- **Your hotkeys and brain**, when you have them, go to Claude with every session. The brain comes from
  the site you gave and is kept in memory only; its sign-in is in the Keychain.
- **What you ask it** goes to that same site when you are signed in and "Learn from what you ask it" is
  on: your words, the app in front, the steps it took and its answer. Not the screen, not a picture.
  What it could not send yet waits in `~/Library/Application Support/Teknikal Dive`.
- **The topics you have it wait for** come from that site, and their answers go to Claude. What it waits for is
  kept in `~/Library/Application Support/Teknikal Dive`.
- **What your assistant asks** comes from that site too, when you let it. The steps, questions and answer go
  back there. Not the screen, not a picture.
- **Your keys** stay in the macOS Keychain. Nothing goes to Crypto Teknikal.

It counts against your Claude plan's limits. Claude sees still pictures, not live video, so games and
fast moving screens are not for it.

## Develop

On a Mac, `./build.sh` builds it from the source, puts it in `~/Applications` and opens it. It needs Xcode or its
command line tools (`xcode-select --install`).

On Windows, `windows/build.ps1` makes the installer. It needs Swift 6.2, Visual Studio's C++ tools and
[Inno Setup](https://jrsoftware.org/isinfo.php).

The version is major.minor.patch, in `VERSION`. A merge to `main` that changes that file publishes a
release with the disk image and the installer. Running the release job by hand adds a file that the release of
this version does not have yet.

`swift test` runs the core's tests, on Linux too. `ci/e2e.sh` drives the real app on a CI Mac, with a
scripted Claude, and `ci/windows_check.ps1` does the same on Windows. How it is put together:
[the spec](docs/specs/teknikal-dive.md) and [the one for Windows](docs/specs/windows.md).

Teknikal Dive is not made or endorsed by Anthropic. MIT license.
