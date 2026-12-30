#Requires AutoHotkey v2.0
; Bannerlord-Editor-AutoDismiss.ahk — answers the Modding Kit editor's startup dialogs so you never click them.
; Every dismissed dialog is appended to editor-dialogs.log next to this script. Run it, then start the editor within 2 minutes; it stops watching 5 min after it was started (startup dialogs are done well before then).
;
; 2026-09-21: dialogs are now caught the moment Windows shows them (SetWinEventHook EVENT_OBJECT_SHOW / EVENT_SYSTEM_FOREGROUND)
; instead of on the next 250 ms poll, and a known dialog is hidden BEFORE its button is clicked so it never gets to paint.
; The click is verified (dialog must really be gone, hidden windows included); if it fails the dialog is shown again, and after
; two failures it is left alone and logged. The poll (now 100 ms) stays as a fallback.
; Test without the editor:  AutoHotkey64.exe Bannerlord-Editor-AutoDismiss.ahk test   (accepts dialogs from any process, exits after 60 s)
#SingleInstance Force
Persistent
SetTitleMatchMode 3
DetectHiddenWindows false
logFile := A_ScriptDir "\editor-dialogs.log"
testMode := (A_Args.Length >= 1 && A_Args[1] = "test")
started := A_TickCount
seenEditor := testMode
loadingDone := false  ; true once the editor's main window ("Edit Mode") has appeared - see the crash prompt rule in HandleDialog
editorGoneAt := 0
seenWin := Map()      ; discovery: hwnds already listed in the log
inflight := Map()     ; hwnd -> true while a click on that dialog is in progress (hook and poll must not both act)
leftOpen := Map()     ; hwnd|title|text -> true for dialogs we decided not to touch (keyed with text because Windows reuses hwnds)
attempts := Map()     ; hwnd|title|text -> failed click attempts

; --- event hook: fires synchronously when any top-level window is shown or comes to the foreground
EVENT_SYSTEM_FOREGROUND := 0x0003, EVENT_OBJECT_SHOW := 0x8002, WINEVENT_OUTOFCONTEXT := 0x0000, WINEVENT_SKIPOWNPROCESS := 0x0002
hookCb := CallbackCreate(OnWinEvent, "F", 7)
hookShow := DllCall("SetWinEventHook", "UInt", EVENT_OBJECT_SHOW, "UInt", EVENT_OBJECT_SHOW, "Ptr", 0, "Ptr", hookCb, "UInt", 0, "UInt", 0, "UInt", WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS, "Ptr")
hookFg := DllCall("SetWinEventHook", "UInt", EVENT_SYSTEM_FOREGROUND, "UInt", EVENT_SYSTEM_FOREGROUND, "Ptr", 0, "Ptr", hookCb, "UInt", 0, "UInt", 0, "UInt", WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS, "Ptr")
OnExit((*) => (DllCall("UnhookWinEvent", "Ptr", hookShow), DllCall("UnhookWinEvent", "Ptr", hookFg)))

SetTimer Poll, 100

OnWinEvent(hHook, event, hwnd, idObject, idChild, tid, time) {
    if (idObject != 0 || idChild != 0 || !hwnd)     ; OBJID_WINDOW only, not child controls / caret / cursor
        return
    try {
        if (WinGetClass(hwnd) != "#32770")
            return
    } catch
        return
    HandleDialog(hwnd, "hook")
}

Poll() {
    global started, logFile, seenEditor, editorGoneAt, testMode, seenWin, loadingDone
    if (A_TickCount - started > (testMode ? 60000 : 300000))
        ExitApp   ; hard stop 5 min after launch (was 45 s until 2026-09-20: with more modules the asserts arrived at +55 s and were missed). Stop watching eventually so a legitimate dialog later in the session is left alone
    if (!testMode && !ProcessExist("Bannerlord.exe")) {
        if (seenEditor && !editorGoneAt)
            editorGoneAt := A_TickCount
        if ((seenEditor && A_TickCount - editorGoneAt > 90000) || (!seenEditor && A_TickCount - started > 120000))
            ExitApp   ; linger 90 s after the editor closes: the crash-report prompt comes from the watchdog after exit
        for hwnd in WinGetList("ahk_class #32770")
            HandleDialog(hwnd, "poll")
        return
    }
    seenEditor := true
    ; --- discovery: record any new visible top-level window (any class) once, so unknown prompts show up in the log
    if !testMode {
        for hwnd in WinGetList("ahk_exe Bannerlord.exe") {
            if seenWin.Has(hwnd)
                continue
            seenWin[hwnd] := true
            cls := WinGetClass(hwnd), ttl := WinGetTitle(hwnd)
            if (!loadingDone && SubStr(ttl, 1, 9) = "Edit Mode") {
                loadingDone := true
                FileAppend Format("{1}  editor finished loading - crash prompts are left for you from here on`n", FormatTime(, "yyyy-MM-dd HH:mm:ss")), logFile
            }
            if (cls != "#32770" && !InStr(ttl, "Mount and Blade II Bannerlord - Singleplayer"))
                FileAppend Format("{1}  [window {2}] {3}`n", FormatTime(, "yyyy-MM-dd HH:mm:ss"), cls, ttl), logFile
        }
    }
    for hwnd in WinGetList("ahk_class #32770")
        HandleDialog(hwnd, "poll")
}

; Decide what a #32770 dialog is and answer it. Called from the event hook (instantly) and from the poll (fallback).
HandleDialog(hwnd, via) {
    global logFile, inflight, leftOpen, attempts, testMode, loadingDone
    if inflight.Has(hwnd)
        return
    try {
        if (WinGetPID(hwnd) = ProcessExist())     ; never touch this script's own windows
            return
    }
    title := "", text := "", exe := "?"
    try title := WinGetTitle(hwnd)
    try text := ControlGetText("Static2", hwnd)
    if (text = "")
        try text := ControlGetText("Static1", hwnd)
    try exe := WinGetProcessName(hwnd)
    key := hwnd "|" title "|" SubStr(text, 1, 80)
    if leftOpen.Has(key)
        return
    crashPrompt := (title = "*_*" || InStr(text, "faced a problem") || InStr(text, "upload these files"))   ; shown by the watchdog/uploader, not Bannerlord.exe, also after the editor exited
    if (!testMode && !crashPrompt && exe != "Bannerlord.exe")
        return                                   ; other programs' dialogs are none of our business
    labels := []
    ; 2026-11-12: the crash prompt ("collect necessary files") is only auto-answered No while the editor is still STARTING.
    ; Once its main window has appeared, a crash is a real one and the dump is wanted: two crashes on 2026-11-12 could only be
    ; diagnosed from logs because this script had answered No. After loading, the prompt is left open and logged.
    if (crashPrompt && loadingDone) {
        leftOpen[key] := true
        try FileAppend Format("{1}  [{2}] (exe {3}) {4}  -> left for you (crash after loading; answer Yes to write the dump)`n", FormatTime(, "yyyy-MM-dd HH:mm:ss"), title, exe, Flat(text)), logFile
        return
    }
    if crashPrompt
        labels := ["&No", "No"]
    else if InStr(text, "enable safe mode")
        labels := ["&No", "No"]
    else switch title {
        case "Safe Mode":            labels := ["&No"]
        case "Always Ignore?":       labels := ["OK"]
        case "RGL CONTENT WARNING":  labels := ["OK"]
        case "RGL WARNING":          labels := ["OK", "Ignore", "Continue"]   ; 2026-10-03: ModuleManager "Invalid submodule tag" (was left open twice per launch)
        case "Mod change detected":  labels := ["OK", "Yes", "Continue"]     ; 2026-10-03: "deleting the runtime shader cache" after the active mod set changed
        case "ASSERT":               labels := ["Ignore"]
        case "WARNING":              labels := ["OK", "Ignore", "Continue"]
        default:                     labels := []   ; unknown dialog: leave it for the user, but log it once
    }
    if (labels.Length = 0) {
        leftOpen[key] := true
        try FileAppend Format("{1}  [{2}] (exe {3}) {4}  -> left open (buttons: {5})`n", FormatTime(, "yyyy-MM-dd HH:mm:ss"), title, exe, Flat(text), ButtonCaptions(hwnd)), logFile
        return
    }
    inflight[hwnd] := true
    try {
        ; hide first so the dialog never paints, then click; if that fails, show it again and let the poll retry once
        hid := false
        try WinHide(hwnd), hid := true
        action := ClickButton(hwnd, labels*)
        if (action = "") {
            if hid
                try WinShow(hwnd)
            attempts[key] := attempts.Get(key, 0) + 1
            if (attempts[key] >= 2) {      ; twice hidden-and-failed: stop touching it, leave it visible for the user
                leftOpen[key] := true
                try FileAppend Format("{1}  [{2}] (exe {3}) {4}  -> left open (click failed twice)`n", FormatTime(, "yyyy-MM-dd HH:mm:ss"), title, exe, Flat(text)), logFile
            }
            return
        }
        try FileAppend Format("{1}  [{2}] (exe {3}) {4}  -> {5} ({6}{7})`n", FormatTime(, "yyyy-MM-dd HH:mm:ss"), title, exe, Flat(text), action, via, hid ? ", hidden first" : ""), logFile
    } finally {
        inflight.Delete(hwnd)
    }
}

Flat(s) => StrReplace(StrReplace(s, "`r", " "), "`n", " ")

; Captions of a dialog's buttons, "OK / Cancel" style - logged for unknown dialogs so adding a case needs no guesswork.
ButtonCaptions(hwnd) {
    out := ""
    try {
        for ctl in WinGetControls(hwnd) {
            if !InStr(ctl, "Button")
                continue
            cap := ""
            try cap := ControlGetText(ctl, hwnd)
            if (cap != "")
                out .= (out = "" ? "" : " / ") cap
        }
    }
    return out = "" ? "none found" : out
}

; Click the first button whose caption matches one of the labels and confirm the dialog is really gone (hidden windows count as present).
; BM_CLICK is posted to the button itself (works while the dialog is hidden); ControlClick is the fallback.
ClickButton(hwnd, labels*) {
    DetectHiddenWindows true
    try {
        for label in labels {
            for ctl in WinGetControls(hwnd) {
                if !InStr(ctl, "Button")
                    continue
                try {
                    if (StrReplace(ControlGetText(ctl, hwnd), "&") != StrReplace(label, "&"))
                        continue
                    try PostMessage(0x00F5, 0, 0, ctl, hwnd)      ; BM_CLICK
                    if WinWaitClose(hwnd, , 0.5)
                        return "clicked " label
                    try ControlClick(ctl, hwnd)
                    if WinWaitClose(hwnd, , 0.5)
                        return "clicked " label " (ControlClick)"
                    return ""                                     ; button found but the dialog is still up: caller shows it again
                }
            }
        }
        return ""
    } finally {
        DetectHiddenWindows false
    }
}
