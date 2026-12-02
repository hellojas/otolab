# Otolab for iPhone & iPad

A native, single-user jazz practice app built from the research deep dive
(`Jazz_Practice_App_Deep_Dive.html`, requirements JPR-01…26). Universal
iPhone + iPad, iOS 17+, SwiftUI + SwiftData, no accounts, no social layer,
no paywall.

```
ios/
├── JazzCore/        Swift package — all musical + scheduling logic (tested on Linux and in Xcode)
├── Otolab/          the app: project.yml (XcodeGen) + Otolab/ sources
└── README.md
```

## Build

You need a Mac with Xcode 15.3 or newer and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

```bash
cd ios/Otolab
xcodegen generate          # writes Otolab.xcodeproj from project.yml
open Otolab.xcodeproj
```

In Xcode: pick your team under *Signing & Capabilities*, choose an iPhone or
iPad (device or simulator), run. The mic and the generated backing both work in
the simulator; latency and the headphone/speaker routing rules only mean
something on a device.

To run the core tests without Xcode:

```bash
cd ios/JazzCore && swift test      # 49 tests: theory, targets, pitch, progression, safety, planner, imports
```

### iCloud sync (optional, "Should")

The SwiftData store is CloudKit-ready (every property has a default, no unique
constraints). To turn sync on: add the *iCloud → CloudKit* capability with a
container such as `iCloud.app.otolab.practice`, add *Background Modes → Remote
notifications*, and define `ICLOUD_SYNC` in `SWIFT_ACTIVE_COMPILATION_CONDITIONS`
(a commented line in `project.yml`). Without it, data stays on the device.

## What's in it (mapped to the PRD)

| Area | Where |
|---|---|
| Three-mode player: Demo / Practice (never advances on the clock) / Play along | `State/PlayerModel.swift`, `Views/Player/` |
| Computed targets for any chart: guide tones, guide line, arpeggios (7/9), 1-2-3-5 family, enclosures, chord scales, Barry Harris 6th-dim + descending dominant, pentatonics, upper structures, triad pairs, walking bass | `JazzCore/Targets.swift` |
| Tap-a-bar start, section / bar looping, Focus mode, count-in, swing/bossa/ballad/waltz/latin/straight comp | `Views/Player/PlayerView.swift`, `JazzCore/Accompaniment.swift`, `Audio/SynthEngine.swift` |
| Monophonic mic check (voice, horn, one piano hand pedal up), tolerance per instrument, onset gate, no live trace by default, feedback after the take per bar | `Audio/MicAnalyzer.swift`, `JazzCore/PitchDetector.swift`, `TakeSummaryView` |
| Audio-session rules: `.playback` with mic off, `.playAndRecord` + `.measurement` with mic on, mic closes on the built-in speaker, Bluetooth latency disclosure, interruption/route handling | `Audio/AudioSessionManager.swift` |
| Mic permission asked in context (first "check my notes"), never at launch | `TransportBar`, `OnboardingView` |
| Failed-take recovery in order (hear again → sing → half tempo → one bar) + cause log | `PlayerModel.recover`, `TakeSummaryView` |
| One-variable progression, triggers (twice in a row → next key; 3 keys clean → next concept; clean at tempo → +4 BPM), one new key per concept per day, no tempo increase on a red day, transparent change log (old → new, trigger, why) | `JazzCore/Progression.swift`, `Views/Progress/` |
| Key matrix 12 × clean, clean tempo per key, tempo history | `JazzCore/KeyMatrix.swift`, `KeyMatrixView` |
| Spaced review 1·3·7·14·30 by chunk, max 60 d, due-never-failed, editable, labelled provisional | `JazzCore/SpacedReview.swift`, `ReviewListView`, Settings |
| Safety gates as logic: check-in routes the session (full / light / listening-only / stop), escalation screen for red flags, 45/20-min hand breaks, 60-min headphone reminder, 90-min voice cap, 90-min session ceiling, ≤60 % default volume, NIOSH table | `JazzCore/Safety.swift`, `AppModel`, `EscalationView`, `BreakView` |
| Scheduling engine: weekly spine, one rest day, light class day with no new concept, one new concept per week, performance week, swap days, constraint checker, missed day = rest | `JazzCore/Planner.swift`, `Views/Plan/` |
| Onboarding: two questions → five-step assessment (sing-back 3/4, guide-tone cycle furthest clean key, 80 BPM floor, tune, time) → first plan; re-assessment every 4–8 weeks | `JazzCore/Assessment.swift`, `Views/Onboarding/` |
| Sing-first gate and away-from-instrument (sing-only minutes counted separately) | `PlannedBlock.singFirst`, `AppModel.singOnly` |
| Honest backing label ("Generated synth backing"), no recorded sound packs | player header, Controls, Settings |
| Imports: iReal Pro `irealb://` / `irealbook://` links and HTML playlist exports (user's own export; nothing bundled), MusicXML `<harmony>` chord symbols, pasted changes; open-in-place / Files picker / URL scheme | `JazzCore/IRealParser.swift`, `MusicXMLParser.swift`, `Views/Library/` |
| Transposing display (E♭ / B♭ / bass) with concert pitch in brackets | `PlayerModel.written`, `TargetPillsView` |
| Adaptive layout: iPad sidebar + detail, iPhone tabs, collapses with size class; hardware keyboard: space, ←/→ tempo, D/P/A modes, L loop, F focus, M mic | `RootView`, `PlayerView` |
| Thresholds labelled [V]/[S]/[I] and editable; minutes and streaks shown but never used for adaptation | `Settings`, `ProgressHomeView` |

### Must-nots honoured
No streak shaming or "behind" states · minutes/streaks never drive adaptation ·
no live pitch trace by default · no two-handed piano checking · no diagnosis
(escalation copy says so) · no invented taper/plateau rules presented as
sourced (everything inferred is labelled [I]) · no mic prompt at launch ·
Practice mode never advances on the clock · safety gates are code paths with
tests (`SafetyTests.swift`), not copy.

## What is stubbed or best-effort

- **Backing** is a small on-device synth (additive "piano", triangle bass,
  noise click). It is honest about being generated; there are no recorded
  sound packs.
- **iReal Pro import** parses the community-documented format (unscramble,
  bar/section/time tokens, repeats, N.C., alternate chords skipped). Complex
  charts with codas/segnos import as linear bars; unrecognised tokens are
  skipped rather than failing.
- **MusicXML** reads chord symbols only; compressed `.mxl` is not supported yet.
- **Standards** ship as chord changes only (no melodies, no lyrics).
- **Take recording** writes the mic (when open) or the mix (when not) to
  `Files › Otolab › Takes` as `.caf`; there is no in-app player for old takes yet.
- **iPad multi-window** is declared but not specially designed for.
- The SwiftUI/AVFoundation layer was written without access to a Mac, so the
  first Xcode build may surface small API mismatches; `JazzCore` is compiled
  and tested.
