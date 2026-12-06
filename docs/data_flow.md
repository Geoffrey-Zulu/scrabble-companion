# Data Flow

## Overview

```
UI event → Riverpod Notifier → Domain service / Repository → Drift / Assets
                ↓
           state emit
                ↓
           UI rebuild (narrow selects)
```

No network I/O on the product’s critical paths.

---

## App start

```
main()
  → WidgetsFlutterBinding
  → open Drift database
  → load Settings
  → runApp(ProviderScope → ScrabbleApp)
  → splash (~1150 ms) then shell
  → lexicon warm in background (default NWL)
```

Failure to open DB → blocking error screen with retry (rare).

---

## Settings

```
User toggles theme
  → SettingsNotifier.updateTheme
  → SettingsRepository.save
  → Drift settings row upsert
  → ThemeMode rebuild via watch
```

Sound mode similarly updates `SoundService` configuration immediately and
persists asynchronously.

---

## Timer

```
toggle (TimerScreen, MiniTimerBar, Home card)
  → TimerNotifier.resumeOrStart / pause
  → HapticsService (medium on start, light on pause; if enabled)
  → Stopwatch start/stop; 50 ms ticker → _applyRemaining
  → keepScreenOnProvider held while running (core wake lock applies it)

remaining ≤ 10 s (first crossing only; fixed, not read from settings)
  → SoundService.playWarning once (assets/audio/sound1.mp3, ~13 s;
    the same clip for every sound mode, silent when sound is off)
  → HapticsService.medium
  → per-second selection haptics while still in the warn window

remaining == 0
  → state = expired
  → SoundService.stop (the warning clip is cut, never restarted)
  → HapticsService.expiryPulse

pause / resume
  → pause samples the stopwatch through _applyRemaining (so a clock that
    already hit zero expires instead of pausing at 0:00)
  → SoundService.pausePlayback; resume continues a mid-warning clip

reset / new duration / player change
  → SoundService.stop (pause + rewind; the clip stays loaded)
```

Sound policy: one chime per turn, started at the 10 s warning and stopped at
expiry or reset. There is no separate expiry chime; expiry is a haptic pulse.
Urgency between the two is carried by ring colour + haptics. The sound service
is created when the timer is first built, so the clip is loaded before the
first warning.

Player switch / duration change:

```
switchPlayer (next turn)
  → playerIndex = next
  → remaining = duration
  → keeps running if it was running

selectPlayer (chip tap)
  → playerIndex = index, remaining = duration, idle

setDuration (wheel; only while not running)
  → keeps playerIndex
  → remaining = new duration, idle (a paused turn starts over)
  → same duration again is a no-op
```

Background:

```
AppLifecycleState.hidden / paused
  → AppLifecycleListener owned by TimerNotifier (works on any screen)
  → TimerNotifier.pauseForBackground()  # v1 policy: pause
```

Screen reader: the countdown is read on focus only. A live region announces
just the status changes (started, paused, under 10 s left, time's up).

---

## Dictionary lookup

```
onQuery changed (debounced)
  → normalize A–Z uppercase
  → DictionaryController.setQuery
  → if length ≥ 1: Lexicon.suggest(prefix, 5)

onCheck / Enter / suggestion tap
  → Lexicon.isValid(word)
  → Lexicon.definition(word)  # may enrich via ospd-defs
  → Lexicon.points(word)
  → push RecentLookup repository
  → emit Result(valid, def, pos, pts, …)
  → light haptic (success/error)
```

Lexicon switch:

```
Settings.dictionaryLocale = csw
  → LexiconLoader.activate(csw)
  → dispose previous HashSet when idle
  → toast “British word list ready”
```

---

## Score keeper

### Start game

```
New Game sheet → Start
  → GameRepository.create(players)
  → GameNotifier.setActive(game)
  → navigate /game
```

### Add turn

```
Add → sheet open
  → keypad builds points string
  → optional word
  → submit
  → GameRepository.addTurn(...)
  → update player score
  → close sheet
  → haptic medium
```

### Undo

```
Undo
  → pop last turn
  → subtract points
  → persist
```

### End game

```
End Game
  → mark finished, endedAt
  → compute winner + stats
  → persist GameSummary for Home recent
  → update aggregate Stats
  → show winner route/overlay
  → confetti (if motion allowed)
```

### Delete recent

```
Swipe → delete
  → GameRepository.deleteSummary(id)
  → animate height collapse
```

---

## Persistence map

| User-facing data | Table(s) |
| --- | --- |
| Settings | `settings` |
| Active + finished games | `games`, `players`, `turns` |
| Home recent list | derived from finished `games` |
| Favorites | `favorite_words` |
| Recent lookups | `recent_lookups` |
| Lifetime stats | `stats` |
| Cached definitions | optional `lexicon_entries` |

---

## Error propagation

Repositories throw typed errors or return `Result`. Notifiers catch and expose
`AsyncValue` / explicit `errorMessage` for toasts. Dictionary parse skips bad
lines; load still succeeds if coverage remains high.
