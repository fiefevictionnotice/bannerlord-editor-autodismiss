# Bannerlord Editor Auto-Dismiss

An AutoHotkey script that clicks away the pop-ups the Mount & Blade II: Bannerlord Modding Kit editor shows while it starts.

Every time the editor loads you get the same handful of dialogs: Safe Mode, content warnings, "Always Ignore?", asserts. This script answers them for you, so you start the editor and come back to a loaded scene editor instead of a stack of windows waiting for a click.

It does not change the game, the editor or any mod. It only presses buttons on dialogs.

## What you need

- Windows
- [AutoHotkey v2](https://www.autohotkey.com/) (v1 will not run it)
- The Bannerlord Modding Kit

## How to use it

1. Download `Bannerlord-Editor-AutoDismiss.ahk` and put it in any folder you can write to.
2. Double-click it. A green "H" icon appears in the system tray.
3. Start the editor the way you normally do (Steam, the launcher, a shortcut) within 2 minutes.

That is all. The script closes itself, so run it again the next time you start the editor.

If you start the editor from a `.cmd` file, you can start the script from the same file, one line before the editor:

```bat
start "" "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" "C:\path\to\Bannerlord-Editor-AutoDismiss.ahk"
```

## What it answers

| Dialog | Answer |
| --- | --- |
| Safe Mode ("enable safe mode?") | No |
| RGL CONTENT WARNING | OK |
| RGL WARNING (for example "Invalid submodule tag") | OK |
| WARNING | OK |
| Always Ignore? | OK |
| ASSERT | Ignore |
| Mod change detected (shader cache is deleted) | OK |
| Crash report prompt, only while the editor is still starting | No |

Anything it does not recognize is left open for you.

Known dialogs are hidden before the button is clicked, so most of the time you never see them. If a click fails twice the dialog is shown again and left to you.

## When it stops

- 5 minutes after you started it, so a real dialog later in your session is never answered for you.
- 2 minutes after you started it, if no editor appeared.
- 90 seconds after the editor closes.

Once the editor's main window ("Edit Mode") has appeared, the crash report prompt is no longer answered. A crash after loading is a real one, and you probably want the dump.

## The log

The script writes `editor-dialogs.log` next to itself. Each line is a dialog it saw, its text, and what was done with it. Unknown dialogs are logged with their button captions. It also lists the editor windows that opened.

The log can contain file paths from the dialog text, which may include your Windows user name. Look it over before you post it anywhere.

## Things to know

- It only touches dialogs that belong to `Bannerlord.exe`, plus the crash report prompt. Other programs are left alone.
- It answers by dialog title and button caption, in English. On a game set to another language some dialogs may be left open.
- Ignoring asserts and warnings hides them. It does not fix what caused them. If the editor then crashes, read the log to see what was ignored.
- Do not use the editor's `/suppress_message_boxes` option in place of this. On my machine it made one assert fire again every few seconds, each time writing a 665 MB dump, and filled 105 GB in six minutes.

## Try it without the editor

```bat
"C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" Bannerlord-Editor-AutoDismiss.ahk test
```

In test mode it accepts dialogs from any program and exits after 60 seconds. Any message box with one of the titles above will be answered.

## Adding a dialog

Open the log, find the line for the dialog that was left open, and add a `case` with its title and the button to press in the `switch title` block of `HandleDialog`.

## Game version

Written and used on Bannerlord v1.4.8 through v1.5.7. It is not tied to a version: if a later update renames a dialog, that dialog is left open and shows up in the log.

## License

[CC BY-NC 4.0](LICENSE.md). Share it and change it, credit Fief Eviction Notice, no commercial use.
