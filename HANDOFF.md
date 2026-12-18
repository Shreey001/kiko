# Kiko — Session Handoff

_Last updated: 2026-12-17. Owner is switching assistants; this file summarizes everything built in the preceding chat sessions so work can continue seamlessly._

## Project

- **Kiko**: a macOS menu-bar desktop pet (red panda). Swift, AppKit + some SwiftUI windows. No external packages. Minimum macOS 13.
- **Location:** `Desktop/kiko/KikoApp` (the user's whole Desktop is an outer git repo — KikoApp is its own nested repo).
- **GitHub:** https://github.com/Shreey001/kiko (private, `main`, latest commit `2c414c0` "Add Kiko Home dashboard window"). Push with `git push origin main` (HTTPS credential is in the macOS keychain).
- **Build/run:** `cd kiko/KikoApp && swift build -c release && bash make-app.sh && open Kiko.app`. Debug: `swift run Kiko`. Bundle id (packaged): `np.shreejan.kiko`; debug: `Kiko`.
- **Key files:** `Sources/Kiko/Pet.swift` (the big brain: modes, behaviour, tick loop), `PetView.swift` (drawing, pose cross-fades, facing turns, contact shadow), `NotchBar.swift` (fullscreen notch + mini Kiko + clicked card), `FrameDriver.swift` (CADisplayLink), `Sprites.swift` + `Sprites/sprites.json` (manifest: w/h in "Kiko units", base, stalk/hold/stickY), `AppDelegate.swift` (menu/test lab), `Preferences.swift`, `WelcomeWindow.swift`, `HomeWindow.swift`, `SettingsWindow.swift`, `Theme.swift`, `ButterflyGame.swift`, `LaserGame.swift`, `LeafGame.swift`, `TugGame.swift`, `Food.swift`, `Bamboo.swift`, `MediaUse.swift`, `AgentInbox.swift`, `Weather.swift`, `Moments.swift`, `Power.swift`, `Facts.swift`, `Reminders.swift`.

## Core architecture (important invariants)

- **Notch is slim and interior:** idle island 236×42 (user insisted: "even if kiko need to be small"), radius 14, pure black, hard edge. Mini Kiko (32pt) lives *fully inside*, clipped to island path; nothing hangs below. Expanded alert card 384×118; clicked card 420×150. Panel is click-through everywhere except exactly over the island (toggled per-frame by mouse position), and the clicked card closes on any outside click (global+local mouse monitors).
- **Animation smoothness system:** display-link driven (real refresh rate) for pet and notch. `PetView` cross-fades sprite swaps (adaptive duration based on how long the previous pose was held) and turns through a brief edge-on squash instead of instant mirroring. Signed walk velocity (smooth reversals), `pursue()` steering for chases, damped lift/tilt/shake, spring squash & stretch. **Global Animation pace setting** (Calm 0.7 / Normal 1.0 / Bouncy 1.4, `KikoPace` in Pet.swift, `kiko.pace` defaults) multiplies pose-cycle rates in pet + notch; movement speeds unchanged.
- **Pose rates were deliberately slowed** after user feedback ("poses changing quite fast = unnatural"): walk ~5.2fps, run 7fps, acts 1.25–2.6fps, etc.
- **Sprite calibration rule (learned the hard way):** when integrating generated frames, calibrate scale by *sitting/body height vs `desk_sit`*, place all frames of a set on a shared bottom-aligned canvas, identical units per set. Eye-size calibration failed for run frames (pulsing). Manifest entries are measured, not guessed.

## Features implemented (in the order they were built)

1. **Interior-mini notch** (replaced an earlier hanging design): mini Kiko inside the island; idle/look/wave/eat/hide (ears peek)/nap/music/call states; bubbles + notes inside; alert cards unfold; snack stats callback to real pet. Slimmed 60pt → 46pt → **42pt** at user request.
2. **Notch sharp border:** removed fake drop shadow + outline; clean hard black edge.
3. **Notch activities expanded:** walking, running (direction-flipping), peeking, hiding, sleeping — wander steering with acceleration, stride tied to distance.
4. **Notch improvements:** hop, groom, stretch, startled (wake from hide/nap), heart particles on greet, snack crumbs, floating "z" during naps, random peek positions, cursor-proximity island "wake" growth, warm floor light pool, wake-up chain nap→yawn→stretch.
5. **Notch clicking:** island is clickable (pass-through elsewhere); click opens a bigger card with large Kiko, live stat bars (energy/joy/hungry), bamboo/snack/step counters, and **Apple/Bamboo feed buttons** that apply real feeding effects. Alerts take precedence; card closes on outside click.
6. **Notch controls:** music transport (prev/play-pause/next via AppleScript to Spotify/Music) shown in the mini island while music plays; 25-min **focus timer** ring + countdown in the island (click ring to toggle; finish posts an alert). Also a Focus toggle on the outer menu.
7. **Desktop smoothness pass:** pose cross-fades, smooth turns, signed walk velocity, velocity-based leaf/laser/butterfly chases, eased hop arc, velocity-based fall poses, distance-tied climb phase, contact shadow on the ground.
8. **Idle life pass:** layered breathing (rate/depth by look: charged/low/tired/sleep), cursor-excitement breathing, natural blinks (incl. double-blinks), sway, fidgets (ear twitch/glance/weight shift), micro-actions during sits, shorter settles. Later rebalanced: mid-leg reaction-stop removed, breather settles 45% × 4–7s so idle ≈40% of her day.
9. **20-frame idle sequencer** (user's `idle sheets.jpeg`, 5×4): anchor-based recipes exactly as user specified — micro-fidgets every 2–4s (ear twitches 02/03, sniff 04, paw taps 08/09, tilts 11/12, shift 17), breathing/drowsy every 8–15s (soft blink 05 → calm sigh 16; heavy nod 06 → alert snap 07), rare behavioral every 20–30s (satisfied yawn 06→19→16, ear-scratch 11→18→20, tail hug 10→14→20). Always returns to neutral anchor `idle20_01`. Runs for every battery look while sitting in `desk_sit` (desktop + sitting acts), and as a ~14s loop timeline in the notch. This *replaced* the earlier random idle-pose cycle.
10. **Generated-frame animations wired in** (user generates sheets in Nano Banana/Gemini; assistant slices, keys gray backgrounds to transparent, aligns, calibrates, adds manifest entries, wires cycles):
    - `dizzi_1/2` — dizzy wobble after tail-spin, ball uncurl, and fall landings (fall landing changed from "phew!" to dizzy).
    - `wave_1..6` — 6-frame hello wave (desktop act + notch).
    - `yawn_1..4`, `scratch_1..4`, `stretch_1..4`, `purr_1..4` — habit cycles replacing single static poses.
    - `dance_0..3` — looping dance (sway-left → center bounce → sway-right → hop); desktop dance mode + notch music. Hop frame's off-ground height preserved in processing.
    - `peek_new_0..3` — sneak → pop-up → curious-tilt hold → happy-duck; used in window peek-over (by peekSmooth/cycle phase) and notch peek loop.
    - `typing_0..3` — laptop typing (ready → right/left taps → deep focus). Activated by **real keystrokes** via a listen-only global CGEvent tap (counts key-downs only, never reads text) on desktop (new `.typing` mode from idle/act/sleep) and notch (priority below music/meeting). Deep-focus frame at ≥8 keys/sec. Needs Input Monitoring permission; Test Lab has a simulated typing demo.
    - Reactions (`sneeze/shock/laugh/grumpy/sleepy` ×4 each, from one combined 5×4 sheet): sneeze = idle micro-action; shock = charge-zap + wake-from-away moments; laugh = joyful idle micro + leaf-game win; grumpy = hungry moments; sleepy = doze-off sequence before naps + low-energy idle. All five are in Test Lab → REACTIONS.
    - Earlier 9-frame idle set (`idle_inhale/exhale/blink/look_left/look_right/tilt/tail/ear`) still used by notch blink/lean and some paths; desktop idle now primarily uses the 20-frame sequencer.
11. **Run 8-frame attempt was reverted:** generated in-betweens were ~20% smaller, different mouth/style (open vs closed), and one pose in wrong gait phase → pulsing/flicker. Cycle restored to original consistent 4 frames (`run_1..4`, 7fps). Files `run_12/23/34/41.png` remain in Sprites/ unused. A retry would need stricter prompts (same size as `run_1`, closed-mouth matte style) and body-length calibration.
12. **Butterfly toy** (`ButterflyGame.swift`): fluttering blue-violet butterfly orbits your moving cursor, wanders on its own when the mouse rests, and Kiko stalks along her ledge, crouches, and pounces (hop) while it darts away. Also **appears randomly** (~7% per decide roll while roaming). Butterfly drawn at 0.6× scale. New `butterflyCatches` counter (stats card row added).
13. **Window ledges fixed:** high windows were rejected by a 1.2×-unit top margin — relaxed (top margin removed; bottom 0.45×), hop arc apex cap raised to physical screen top with guaranteed reach-to-target, and her window level rises above the menu bar while on/jumping to a high ledge. Hop arc also capped earlier to stop her vanishing off the top of the screen mid-jump (that bug is fixed; apex now reaches the window).
14. **Fullscreen return fix:** restore uses direct alpha (animator fades dropped during Space transitions stranded her invisible), re-fronts, restarts frame driver, re-validates ledge/foot into the current screen, plus a self-heal watchdog in the 30Hz fullscreen checker.
15. **Extra Small size** (70pt) added to Size menu (Extra Small/Small/Medium/Large, persisted `kiko.size`).
16. **Snow is opt-in:** new Settings toggle "Snow effects ❄️" (outer menu), **default off**, persisted `kiko.snow`. Automatic winter snow removed; real-weather snow gated behind the toggle. Explicit Test Lab snow still works. Turning it off clears falling snow particles.
17. **Animation pace** setting (see architecture above), outer-menu submenu.
18. **Important settings on outer menu:** Snow, Focus timer, Size, Animation pace live on the main menu (not buried in Settings). Rest (wander, windows, festivals, music, notch, calls, city, agent alerts) remain in Settings submenu.
19. **Idle-here mode:** outer-menu toggle "Idle here 🎋" (`stayIdle`, persisted `kiko.stayIdle`): she stops in place / stays wherever you drop her and just sits reacting (sequencer etc.); drag-and-drop her anywhere and she stays there. Toggle off resumes roaming.
20. **Welcome onboarding** (`WelcomeWindow.swift`): 5-step first-launch guide (welcome → desktop/notch → play/feed → call-behavior picker + Claude hooks copy → launch-at-login via SMAppService + Red Panda Network credit). Auto-shows once (`kiko.onboardingCompleted`); reopen via outer-menu "Welcome guide 🎋" or Test Lab → LIFE. **Bug found & fixed:** invalid `collectionBehavior [.canJoinAllSpaces, .moveToActiveSpace]` combo threw in init (window never appeared) — now just `.canJoinAllSpaces`; plus hosting-view sizing pin.
21. **Kiko Home dashboard** (`HomeWindow.swift`): live stat bars (energy/joy/fullness, 0.8s refresh), Active/Hidden badge (click toggles show/hide), care buttons (Feed Bamboo/Apple/Nap/Dance), quick games (Laser/Butterfly toggles, Tug, Leaves), behavior toggles (Notch/Music/Windows) + Call Mode picker, all synced to Pet/UserDefaults. Entry: outer menu "Kiko Home…", and automatically after finishing onboarding. 600×660, same hosting-view fixes as Welcome.
22. **GitHub:** repo created and kept in sync (see top). Latest commit `2c414c0`.

## Sprite generation workflow (how user + assistant collaborate)

- User generates sheets in Nano Banana/Gemini from prompts the assistant writes (single-image grids, reference sheet uploads first). Sheets land in `Desktop/he/kiko/` (also `Desktop/kiko/`).
- Assistant slices grids (divider detection via gray-profile peaks), flood-fills gray backgrounds to transparent (fuzz 15%, corner seeds; special-case enclosed pockets / black ledge bars), aligns frames bottom-center on shared canvases, calibrates scale against the original pose's apparent size (desk_sit 342px-in-360px measure), writes manifest entries, wires cycles, verifies with offscreen renders, builds/packages/releases, pushes to GitHub.
- **Not yet generated (prompts already given in chat):** Priority B sheets — sleep curl/branch breathing, moods (charged paw-wave bounce, tired nod, hungry beg, startled recover, turn-front head turns, play_up reach), dangle leg-swing, hang kicks, tug pull phases, peek bobbing (superseded by new peek sheet — done), pickup in-betweens, climb in-betweens, eat/apple cycles (user said not needed). Run 8-frame retry also pending (see #11).

## Permissions & platform notes

- **Input Monitoring** needed for real typing detection (Privacy & Security → Input Monitoring → enable Kiko). Without it the tap silently fails and only the simulated Test Lab typing works. Keystrokes are counted only — text is never read/stored.
- **Automation** permission may be prompted once for AppleScript music control (Spotify/Music only; browser audio not controllable).
- **Launch at Login** uses SMAppService; fails gracefully under `swift run`.
- No other permissions required. Weather is keyless (Open-Meteo), city stored in defaults.

## Verification practices used

- Offscreen renders for notch/panel/welcome/home layouts via temporary preview hooks (added then removed; `main.swift` must stay clean of them).
- Window-list checks (`CGWindowListCopyWindowInfo`) to confirm windows appear at expected sizes/positions.
- Runtime tracing with temporary file logs + `sample` when a bug was elusive (welcome window bug found this way — always remove temp logs/hooks before final build).
- `screencapture` is unavailable in this environment; GUI verification is by window list / offscreen renders / process sampling.

## Suggested next steps (user's own roadmap)

1. Kiko's Diary (narrative daily recap from existing counters) — was the recommended next feature before the wrap-up.
2. Focus Grove (Pomodoro growing bamboo) — focus timer already exists in notch/menu as a foundation.
3. Generate Priority B sheets above + run retry, then wire them the same way.
4. Notch music controls are done; a focus timer ring already exists — a fuller "control center" notch (volume, timer presets) is possible.

## Current defaults (fresh install)

Size Medium (130) · Animation pace Normal · Snow OFF · Festivals/music/notch/wander/windows ON · Call behavior: quiet · StayIdle OFF · Onboarding not completed (welcome shows once).


## UI refresh (17 Dec)

- **Folders:** code split into `App/`, `Pet/`, `Games/`, `Features/`, `UI/`; sprites grouped into subfolders by action. `Sprites.swift` now indexes every file under `Sprites/` by name, so subfolders don't matter to callers.
- **Theme:** `UI/Theme.swift` holds every colour (adaptive light/dark), radii, fonts, plus shared views `KikoSprite`, `KikoMeter`, `KikoSectionTitle` and modifiers `.kikoCard()` / `.kikoWindowBackground()`. Home, Welcome, Settings and the menu card all read it.
- **Settings window (⌘,):** `UI/SettingsWindow.swift`, tabs General (size, pace, launch at login, welcome guide), Behaviour (wander, windows, notch, music, calls), Effects (snow, festivals, weather city), Agent alerts. All settings go through `App/Preferences.swift` (`KikoPrefs`), same UserDefaults keys as before.
- **Kiko Home:** two tabs, Overview (needs, care, games) and Today (the old "Kiko's day" card, now SwiftUI). `StatsWindow.swift` is gone; "Her day" in the menu opens Home on Today.
- **Menu:** status card (`UI/StatusCardView.swift`) with bars, then Feed bamboo, Do something ›, Play ›, Focus and reminders ›, Stay here, Hide, Home, Her day, Settings…, Help red pandas, Quit. No emoji in menu titles. **Test lab only appears when you hold Option** while opening the menu.
- **CI:** `.github/workflows/build.yml` builds on a macOS runner on every push.

## Movement pass (17 Dec)

- **Settings → Movement** (`KikoMovement` in `App/Preferences.swift`): Energy (Calm 0.6 / Normal 1 / Playful 1.5) scales reaction gaps, run chance, butterflies, play; Window visits (Sometimes 4–8 min / Often 2–4 min); Chattiness (Silent/Quiet/Normal/Chatty) filters optional lines via `KikoMovement.chatter` (alerts, reminders, game text unaffected); per-behaviour toggles (climbing, slipping, tail play, butterflies, edge peek, cursor); Bedtime (Early bird 21–6, Normal 23–6, Night owl 1–9); Reduce motion (also follows macOS) scales tilt/lift/shake/squash to 0.3.
- **One-shot animations** (`actAnim(..., once: true)`): yawn, stretch, sneeze, shock, sleepy, grumpy play once and hold the last frame instead of restarting.
- **Removed stacked wobble:** wave rocking, scratch 15 Hz shake, most purr squash/tilt; dizzy wobble halved; charged idle no longer bounces nonstop; idle tilt drift halved; facing-change squash halved; shiver is now short bursts every 7–14 s instead of a constant 40 Hz buzz; tail-chase spin flips slower.
- **Look around** (`habit_look`) now uses `idle_look_left → idle_blink → idle_look_right → idle_tail` (once) instead of mirroring the whole body.
- **Idle sequencer** now uses `idle20_03` (ear twitch), `idle20_15` (happy tail-up) and `idle20_13` (grumpy paw, when hungry).
- **Repetition:** forced window trips every 75 s → every 4–8 min (Sometimes) / 2–4 min (Often); ground decisions weighted (window 5%/14%); butterflies ≥10–15 min apart; running 15% (30% charged) × energy; moments prefer ones not used for 90 s; tail chase/roll at most every 4 min; sitting reactions every 30–50 s; cursor reaction every 25 s with more lines; dance changes routine every 8 beats.
- **Bug fixes:** charged "wheee!" did a held mid-air `hop_3` on the ground → now a real hop in place. Top-of-bamboo hold 2.2 → 1.3 s; edge peek 4–6 → 2.5–3.8 s.
- **Sleep:** `nap()` dozes (sleepy frames) → curls up → wakes with yawn then stretch. Guarded by `fallingAsleep` so the away-nap check can't restart it.
- **No more pop-teleport:** when `wake()` must put her back on the ground (bamboo, mid-hop, hiding), she fades in over 0.3 s, stepped per frame in tick (no alpha animator, which can get dropped).
- **Still needs art:** talking (replace static `turn_front`), being held, 8-frame run (in-betweens were off-model), trot cycle (`desk_trot` is one frame), lie down / wake up, sniff walk, sleeping twitches, window leg swing, edge peek.

## Menu and small fixes (17 Dec, later)

- **Menu order:** status card → **Kiko Home | Her day** as two side-by-side buttons (`MenuButtonRow` in `UI/StatusCardView.swift`, closes the menu then opens the window) → Feed bamboo, Do something ›, Play ›, Focus and reminders › → **Come home**, **Wander on her own** (toggle), **Hide Kiko ›** (15 min / 30 min / 1 h / 2 h / until I bring her back, ⌘K) → Settings…, **Test lab** (always visible again), Help real red pandas, Quit.
- **Come home** (`Pet.comeHome()`): from anywhere (window, hidden, mid-anything) she runs to the middle of the bottom of the screen, her spawn spot, and waves. "Stay where I put her" moved to Settings → Behaviour.
- **Charging look** only lasts 60 s after plugging in (`chargeStartedAt`), and Settings → Effects → Charging sparkle turns it off (`KikoPrefs.chargeEffect`, `kiko.chargeEffect`). Launching while already charging shows no effect.
- **Leaf game:** leaves are caught by touching them with the pointer (slightly wider radius); the game window never takes clicks now, so nothing on the desktop gets clicked by accident.

## Notch upgrade (17 Dec, evening) — Kiko is now GPL-3.0

- **Licence:** Kiko is GPL-3.0 (`LICENSE`), because it now adapts code from boring.notch and DynamicNotch (both GPL-3.0). Credits in `THIRD_PARTY_NOTICES`; files with adapted code say so at the top. `Vendor/` holds MediaRemoteAdapter.framework + `mediaremote-adapter.pl` (BSD-3, from boring.notch); `make-app.sh` copies them into `Kiko.app/Contents/Frameworks` and `Resources` along with LICENSE/NOTICES, and adds calendar/Bluetooth/AppleEvents usage strings to Info.plist.
- **Settings → Notch** (`KikoNotch` in `App/Preferences.swift`): Show the island = Off / Full screen only / Always (`kiko.notchMode`, migrates old `kiko.notch`); Open when you hover; Now Playing; Next event (asks for calendar access); alerts for charging/battery, headphones/Bluetooth (opt-in, macOS asks), internet.
- **Always mode:** on the notched screen (`NSScreen.kikoNotchScreen`), the island sits flush with the hardware notch (`NSScreen.notchSize`, from DynamicNotch) while desktop Kiko is out (`setCollapsedIdle`), and grows for live activities (music, timer, event within 30 min, alert, hover). When desktop Kiko hides or an app goes full screen, mini Kiko moves into the island as before. No notch: tucked away (0 height) with an 8 pt hover strip.
- **Springy morph:** island width/height follow damped springs (`stepSpring`, width response 0.42 / damping 0.68, height 0.5 / 0.76, critically damped with Reduce motion) toward `targetSize()`. Content fades still use `expanded`.
- **Hover:** 0.22 s over the island opens the card; leaving for 0.35 s closes it; a click inside pins it.
- **Now Playing** (`NowPlaying` in `Features/NotchServices.swift`, adapted from boring.notch): perl + MediaRemoteAdapter `stream`, JSON lines → `Track` (title, artist, artwork, duration, position, playing, app). Commands via `MRMediaRemoteSendCommand` (2 toggle, 4 next, 5 prev). Music buttons use it when available, else AppleScript. A playing song counts as music (mini Kiko dances). Small island shows artwork at left + controls at right; card (470×178) shows artwork, title/artist, progress with times, prev/play-pause/next.
- **Card bottom row:** Apple / Bamboo feed buttons + **5m / 15m / 25m timer chips** (`NotchBar.startTimer(minutes:)`; the focus ring shows any running timer).
- **Calendar** (`KikoCalendar`, EventKit, adapted from boring.notch): next timed event within 12 h, refreshed each minute and on store changes; chip in the small island when ≤30 min away ("Standup · 12m" with the calendar's colour dot); heads-up 5 min before (notch post, or desktop Kiko delivers it if the notch isn't showing). Card note line shows the next event.
- **System alerts** (`SystemEvents`): IOBluetooth connect/disconnect (headphones → Kiko dances), NWPathMonitor offline/online; power: charging, low battery, fully charged. `Pet.systemNotice` posts to the notch with a mini reaction (`NotchBar.react`: hop / wave / startled / dance) or, if the notch isn't showing, desktop Kiko says it.

## Call / mic detection removed (17 Dec, night)

At the user's request, Kiko no longer watches the microphone or camera at all: the detection block in `Pet.checkMedia` is gone, `callBehavior` is always `.off` (`KikoPrefs.load`), and the "During calls" setting, the welcome guide's call card, the Today tab's Calls row and the test lab call buttons are removed. (It had been triggering falsely: web-engine music players open the mic alongside the speakers.) `meeting` stays false; the old meeting code paths are dormant. Now Playing diagnostics still log to `~/.kiko/nowplaying.log`.

## Notch card redesign (17 Dec, night)

When nothing is playing, the opened notch card no longer shows stat bars. Instead: big animated Kiko on the left (hello wave for 1.8 s on open, then the 20-frame idle routine; still dances/eats as before), a time-of-day greeting with date/time (or "nom nom"/"thank you" while feeding), a gear button that opens Settings on the Notch tab, and three tiles: **next event** (or "Set up ›" → Settings → Notch), **weather** from Kiko's city (or "Set city ›" → Settings → Effects), **battery** (or today's steps on desktops). Bottom row (feed buttons + 5/15/25 m timers) unchanged. Data comes from `Pet.notchInfo()` via `NotchBar.infoProvider`; `NotchBar.onOpenSettings` → `AppDelegate.openSettings(_:)`; Settings can open on a tab (`SettingsModel`, `SettingsWindow.present(tab:)`).

## Notch wings (17 Dec, night)

The small island no longer stretches or shows play/pause/skip buttons. Live activities show as **wings** either side of the hardware notch (`NotchView.Wing`, `drawWing`), at notch height, 40 pt each side: **music** = album art left, tiny Kiko dancing right (sitting while paused); **timer** = progress ring left, time left right; **upcoming event** = calendar colour dot left, "12m"/"now" right. Priority music > timer > event. Mini Kiko is hidden while wings show. Any click or hover opens the card, which has the full controls.

## Music wing v2 (17 Dec, night)

Music wings: left = poster + song title (truncated to at most half the notch's width; `musicWingWidth`), right mirrors that width so the island stays centred and is Kiko's dance floor: she dance-walks back and forth across it (sine path, facing the way she moves; sits while paused). Warm music sparks (♪ ♫ ✦ ✧) float up from wing Kiko, and from the big Kiko in the open card while music plays (`Spark`, `updateSparks`, `drawSparks`, clipped to the island; off with Reduce motion).

## Music wing v3 (17 Dec, night)

Back to small wings: music wings are a fixed 50 pt each side (was 70) of the notch (`musicWingWidth`). Left = poster + the song's elapsed time (ticking, dimmed while paused); no title. Right = Kiko dance-walking across the whole wing (sits while paused), with sparks.

## Timer controls (17 Dec, night)

Timers can now be paused, extended and stopped everywhere. Menu → "Timers and reminders" (shows "Timer · 12:34" while one is on): when idle, Focus 25 / Timer 15 / Timer 5 minutes; when active, Pause/Resume (time left), Add 5 minutes, Stop timer. Notch card bottom-right chips: 5m / 15m / 25m when idle; ⏸/▶, Stop (red), +5m when a timer is on. `NotchBar.timerActive`, `stopTimer()`, `addToTimer(minutes:)`.

## New animation art wired in (17 Dec, night)

Cut from the user's Nano Banana sheets (`Art/talk.jpeg`, `held.jpeg`, `run.jpeg`, `sleepwake.jpeg`, magenta-keyed, shared canvas per family, 360 px tall, padded 10 px). Scale: talk and sleep/wake = average of head-width match and sitting-height match against `idle20_01`; held = talk scale × head-width ratio; run = mean content height of old `run_1..4`. Cutter: `/tmp/new/cut.py` in the cloud workspace (not in repo).
- `Talk/talk_1..4`: `act("turn_front", …)` now plays 1-2-3-2-1-4 at 3 fps (all the talking moments). Direct `pose = "turn_front"` spots are unchanged.
- `Held/held_1..4`: grabbing hangs her by the scruff under the cursor; held_1 surprised (0.45 s), held_2/3 kicking while dragged, held_1 again just after, held_4 calm after 1.4 s still; gentle sway.
- `Moving/run8_1..8`: `Sprites.run` is the 8-frame gallop when present; `Sprites.runFrame(phase)` keeps the same stride timing (phase counts 4 per stride).
- `Sleep/sw_1..6`: nap = sw_1→sw_2 (doze) → sleep pose sw_3 with sw_4 ear twitch for 0.7 s every 6–11 s → wake sw_5→sw_6 (lift head, rub eye) → stretch. Clicking her asleep shows sw_5 "five more minutes…".

## Typing reactions fixed (17 Dec, night)

The key listener silently never started: Kiko never asked for Input Monitoring, only tried once at launch, didn't re-enable the tap when macOS disabled it (timeout), and every ad-hoc rebuild changed the code signature so macOS forgot the grant. Now: `Pet.syncTypingMonitor()` (launch + every ~3 s while off) asks once via `CGRequestListenEventAccess()` and starts the tap as soon as `CGPreflightListenEventAccess()` allows; the callback re-enables on `tapDisabledByTimeout/UserInput`; Settings → Behaviour → Typing has "Type along with you" (`kiko.typing`) plus a "Needs Input Monitoring → Open Settings" row while not allowed. `make-app.sh` signs with a fixed designated requirement (`identifier "np.shreejan.kiko"`) so permissions survive rebuilds. Notch typing uses the same feed (`notch.noteTyping`).

## 12 dance moves, Dance buttons, typing → "working" (17 Dec, night)

- **Dance moves:** 3 sheets (`Art/dance_moves 1.jpeg`, `dance_moves2.jpeg`, `dance_moves 3.jpeg`, 4×4 grids) cut into `Sprites/Dance/dm_<move>_1..4` for shuffle, roof, twirl, point, robot, floss, moonwalk, breakdance, baton, headphones, conga, wiggle (cutter `/tmp/new/dance.py`; scale = head-width match × 0.9336 × 1.25 so standing heads match sitting ones). `Sprites.danceMoves` (shuffled per launch), `danceMove(beat:)`, `danceFrame(beat:)`: new move every 8 beats, never the same twice in a row. Desktop dance uses them; moonwalk/conga travel (0.4 / 0.55 units/s, turn at edges, moonwalk faces away from travel); light bounce, none during breakdance. Notch mini, wing and card Kiko use the same moves. Falls back to `dance_0..3` if the art is missing.
- **Dance buttons:** top level of the menu ("Dance" / "Stop dancing", removed from Do something); ♪ button left of the gear in the notch card (orange with a stop icon while dancing). Both start/stop desktop Kiko and notch Kiko together (`Pet.dance()/stopDance()`, `NotchBar.setDancing`, `onDance`); notch dance lasts 30 s.
- **Typing feature removed** (Input Monitoring never worked reliably): no key tap, no permission prompt, no setting. The typing animation is now a bored "work" moment (`Pet.startWorking()`): simulated keystrokes in bursts and pauses for 6–12 s, which drives the existing `.typing` mode and notch mini typing. Desktop idle moments include "work" (on the ground); in full screen, notch Kiko starts working about every 90 s on average. Test lab → "Working on her laptop".

## Housekeeping (17 Dec, night)

Now Playing / notch diagnostics (`NowPlaying.log` → `~/.kiko/nowplaying.log`) are off by default; turn on with `defaults write np.shreejan.kiko kiko.debugLog -bool true`. All of today's work merged to `main` and pushed to GitHub.

## Batch 2 art: trot, sniff, leg swing, edge peek, app + menu bar icons (17 Dec, night)

- Source: `Art/trot.jpeg` (4×4 sheet), `Art/iconss.jpeg`. Cutter `/tmp/b2/cut2.py` (grid version of cut.py), icons `/tmp/b2/icons.py`.
- `Sprites/Moving/trot_1..4`, `sniff_1..4` (scale = mean walk height); `Sprites/Window/swing_1..4` (head match to dangle_1, base 0.15 = seat line); `Sprites/Edge/peek_1..4` (pad 0 so the left edge is the cut; ×0.78 to match her sitting head).
- **Trot:** `walk(to:)` trots for non-running walks longer than 2.5 units (not when low on battery), 1.7× walk speed, 6 fps, more bounce.
- **Sniff:** new ground idle moment ("sniff"): sniff 1-2-3-2-3 then "found it" frame 4 with a line. Test lab → Sniff the ground / Trot across the screen.
- **Window leg swing:** `dangle_1` pose now loops `swing_1..4` at 2.6 fps.
- **Edge peek:** `peekFromScreenEdge` uses `peek_1..4` timed (ears 0.8 s → head → wave + "peekaboo!" → smile), 3.6–4.6 s.
- **App icon:** `AppIcon-1024.png` replaced (squircle at 824 px on a 1024 canvas, macOS grid).
- **Menu bar icon:** `Sprites/Menu/menubar_{kiko,sleep,dance,work}(.png, @2x.png)`, template images (black ink → opaque, white → clear). `Sprites.menuBarIcon(mood)`; AppDelegate polls `pet.menuBarMood` once a second (sleep / dance / typing → work).

## Fix: Kiko vanishing after swiping desktops (17 Dec, night)

User: swipe to another desktop → desktop Kiko gone until restart, even after swiping back. The old self-heal only caught alpha < 0.99 / view hidden. Now:
- `NSWorkspace.activeSpaceDidChangeNotification` → `reassertAfterSpaceChange()` at +0.35 s and +1.2 s (re-check fullscreen, alpha 1, unhide, place, orderFrontRegardless, restart FrameDriver).
- Self-heal also fires when `!window.isVisible` or the display link stalled (no frame for 0.6 s; `lastFrameWall` set in `tick`). Throttled to once a second.
- Going quiet needs a screen-sized window for 0.4 s (`fullscreenSeenAt`), so a swipe's transient window list can't hide her.
- Space changes and self-heals are written to the debug log (`kiko.debugLog`).

## Agents, notifications, recap, read aloud, sounds (17 Dec, night) — Doki-style "keeps you posted"

- **Agents** (`Features/AgentConnect.swift`, Settings → Agents): detects Claude Code / Gemini CLI / Codex by their folders (~/.claude, ~/.gemini, ~/.codex). Connect edits their config (JSON merge for Claude/Gemini, top-level `notify` line for Codex), first keeping a `.kiko-backup` copy, and removes older Kiko hooks (incl. the old copy-paste `~/.kiko/inbox` ones). The hooks only save the agent's own JSON report into `~/.kiko/events/<agent>-<done|needs>-*.json` (atomic tmp + mv); `AgentConnect.poll()` reads and deletes them: Claude `last_assistant_message`, Gemini `prompt_response`, Codex `last-assistant-message`, `cwd` → project name. Claude `idle_prompt` notifications skipped. Gemini hooks echo `{}` (it needs JSON on stdout). Codex refuses if the user already has their own `notify`. Old `~/.kiko/inbox` lines still work. Welcome window button now connects instead of copying.
- **Other apps' notifications** (`Features/AppNotifications.swift`): Accessibility (AXIsProcessTrusted). Polls com.apple.notificationcenterui's AX tree every second for groups whose subrole contains "Notification"; title/body from static texts (`title`/`body` identifiers, else order), app name from the group's description. First scan and >3 at once (Notification Center opened) are remembered, not told. Per-app toggles (`KikoUpdates.knownApps/mutedApps`). Text in memory only.
- **News, summaries, recap** (`Features/News.swift`): `NewsItem`, `KikoNews.shared` (recent 30, unread). `Summarizer.short/recap` uses Apple FoundationModels (`#if canImport`, macOS 26+, `SystemLanguageModel.default`) else first sentence ≤110 chars. Pet: `incoming()` → summarize → queue → `flushNews()` (one at a time, recap when ≥3 queued). Coming back after >2 min idle with unread → recap. ⌥P anywhere → `recapNow()` spoken. `KikoVoice` (AVSpeechSynthesizer, voice picker). Read aloud off → alert squeak.
- **Sounds** (`Features/Sounds.swift`, `Sprites/Sounds/*.m4a`, ElevenLabs SFX v3, trimmed + peak-normalised): chirp (wave/laugh/talk sometimes), alert, purr (purr/hug), munch (eating), snore (every 10–18 s asleep), yawn, startled. Silent while she's hidden or in full screen. ⌥M anywhere mutes. Volume in Settings → Sound.
- **HotKeys** (`Features/HotKeys.swift`): Carbon RegisterEventHotKey, no permission needed. Note ⌥P/⌥M take over π and µ typing.
- Settings window is now 680×540 with 8 tabs: …, Agents, Notifications, Sound. Prefs in `KikoUpdates`.

## Fix: dancing to system sounds; dance stints (17 Dec, night)

- Music now means a real song from Now Playing (`songIsPlaying`: track playing, not Kiko's own bundle, 2.5 s blip smoothing). System sounds, notification dings, her own noises and the speech voice no longer count. Fallback when the Now Playing helper isn't running: CoreAudio output users minus SystemSoundServer/coreaudiod/notification/speech processes.
- While a song plays, desktop Kiko dances in stints of 25–45 s, then lives normally for 25–50 s, roughly half and half (`danceStintEnds`, `nextMusicDanceAt`). The manual Dance button still dances until stopped.

## Fix: ⌥P did nothing (17 Dec, night)

Doki (running alongside) already owns ⌥P and ⌥M, so `RegisterEventHotKey` failed silently. `HotKeys.register` now returns whether it worked; AppDelegate falls back to ⌥⌘P / ⌥⌘M and Settings shows whichever is active (`HotKeys.recapLabel/muteLabel`). With nothing unread, the recap now says "no new notifications 🎋" instead of re-reading old ones.
- Follow-up: defaults are now ⌥⌘P / ⌥⌘M (fallback ⌃⌥⌘). Test lab → UPDATES: recap, pretend agent update, pretend app notification, "Check my shortcuts" (registered ✓/✗ and how many presses reached Kiko; presses also go to the debug log). ⌥⌘M says "sounds on/off".

## ⌥⌘R recap, start-up brief, sound button (17 Dec, night)

- Recap shortcut is now ⌥⌘R (keyCode 15), mute ⌥⌘M; fallback ⌃⌥⌘. Doki was uninstalled.
- `Pet.brief(waking:)`: 9 s after launch (Kiko opens at login), and 6 s after waking from a sleep longer than 20 min: "good morning! 🎋 · 12° in London · next: Standup at 10:00 · 2 updates for you", then a recap of what's waiting (incl. agent reports that arrived while Kiko was off; the hooks keep writing to ~/.kiko/events). Setting: Notifications → "Brief when you start your Mac" (`KikoUpdates.startupBrief`, default on).
- Speaker button at the top right of the menu's status card toggles sounds; posts `.kikoSoundsChanged` so Settings → Sound stays in sync.

## Welcome guide redesign + sprite name fix (17 Dec, night)

- `UI/WelcomeWindow.swift`: 600×540, 6 steps: Hi I'm Kiko → Her little life (6 tiles: trot, window swing, dance, snacks, games, naps) → She moves into your notch (mock music island + notes) → She keeps you posted (live Connect buttons per agent, Accessibility Allow with live status) → How she tells you (Summaries, Read aloud, Morning brief, Her sounds toggles + ⌥⌘R / ⌥⌘M keycaps) → Kiko is ready (menu bar face mock, open at login, Nepal note). Old "Zero Permissions"/leaf/copy-hooks copy gone.
- Bug fix: the batch-2 edge-peek frames were named peek_1..4 and collided with the older notch peek_1..3 art (Sprites indexes by file name). Renamed to `Edge/edgepeek_1..4`; restored the original peek_1..3 entries in sprites.json. Keep sprite file names unique across folders.

## Release 1.0.0 (17 Dec, night)

- `VERSION` (1.0.0) feeds CFBundleShortVersionString; CFBundleVersion = commit count. `make-dmg.sh` → `dist/Kiko-<version>.dmg` (app + Applications link, volume icon when SetFile exists).
- CI: `build.yml` moved to `macos-latest` (macos-14 was retired; every run had been failing instantly). `release.yml`: push a `v*` tag → builds the dmg on GitHub and publishes a release with `docs/release-notes/<version>.md`.
- README rewritten (install, features, privacy, build, credits) with `docs/hero.png` (icon + poses from the real art).
- Next release: bump `VERSION`, add release notes, `git tag vX.Y.Z && git push --tags`.

## Speech without emoji; welcome guide on first launch (17 Dec, night)

- `KikoVoice.speakable` strips emoji before speaking (the voice read 🎋 as "tanabata tree"); brief greetings have no emoji.
- Welcome guide key is now `kiko.onboardingCompleted.v2`, so everyone sees the redesigned guide once on next launch, and every new install starts with it. The start-up brief waits until the guide is done.

## Entrance after the welcome guide (17 Dec, night)

Finishing the guide opens Kiko Home, then `Pet.entrance(from:)` puts Kiko on top of the Home window (its ledge, so she rides along if it moves) with sparkles and a chirp: "hi! this is my home 🏡" → "see you down there!" → hops down to the ground → "wheee! 🎋". Skipped in full screen. The guide no longer calls `wave()` itself.
- During the entrance, Kiko Home's picture swaps to `Art/scene_bamboo.png` (her empty bamboo spot, composed from decor_corner_left + decor_grass + decor_sprig) and fades back to her picture when she lands (`KikoPresence.shared.outOfHome`, 12 s safety reset). Placeholder for an animated Kiko in Home later.
- Entrance now starts exactly at the Home picture: HomeWindow reports the picture's frame (GeometryReader → `KikoPresence.pictureFrame`, converted with `pictureOnScreen(in:)`), and Kiko stands at its bottom centre (10% up) on a temporary window-less ledge, then hops down. Falls back to the top of the window if the frame isn't known.

## Bigger mini Kiko in the notch (18 Dec)

She was drawn at 32 pt around the island's centre, i.e. mostly behind the camera cutout, so only her lower part showed. With a hardware notch: the idle island is notch width + 2 × 72 pt "ears" (same height), mini Kiko is 1.3× (~42 pt) and lives in the ears. Her wander (−62…62) is spread across the whole island, resting spots are in the ears (|wander| 52–62), crossing to the other ear means walking behind the notch. Music spot = right ear; peeks and dashes land in the ears; reset starts her in the right ear. Macs without a notch keep the old layout.
- No-notch Macs (the user's MacBook Air M1): idle island 256 × 47 (+5 on wake), mini Kiko 1.25× (~40 pt). Released as 1.0.2.
- Fix: notch vanished when switching between full-screen apps. Leaving "quiet" now needs no full-screen window for 0.9 s (`fullscreenGoneAt`), Space changes while quiet re-run `syncNotch()`, and `NotchBar.show` re-fronts an already-visible panel that a Space switch ordered out.

## Cursor visits; Dock awareness (18 Dec)

- Idle on any ledge: when the cursor comes to rest (0.7–4 s still) 1.3–6 units away on her level, she walks/trots over, stops just short, faces it and looks/waves ("hm? what's this?"). Once per resting spot, at most every 20 s, not while tired.
- `slowChecks`: if the ground (visibleFrame bottom) moved while she's on the ground (Dock shown/hidden, display change) she hops up onto it or drops down, and the bamboo stalk is re-laid out. Works for an always-visible Dock; an auto-hiding Dock doesn't change visibleFrame, so she stays at the bottom.
- Fix: speech started while Kiko was still running over and the caption appeared later. `deliver(…, onShow:)` now calls back when the bubble (or notch message) actually appears, and `tell` speaks/squeaks from there.

## Website (18 Dec)

`website/`: static site (index.html, style.css, kiko.js, assets/). Hero is a live Mac screen: headline on the wallpaper, notch island cycling music/timer/AirPods with mini Kiko dancing, and the real Kiko (92 webp frames from the app's sprites, `assets/kiko/frames.json` holds w/h/base) wandering, trotting, sniffing, dancing (8 moves), napping, eating, peeking from the edge; "Try her" buttons; pointer-rest visit; click to pet. Sections: her life, notch, keeps you posted (typed Claude Code terminal → Kiko bubble → recap), hear her (real sounds), Made in Nepal, install steps + FAQ. Palette "Himalayan mist" (mist #E4EBE2, forest #1E3A2C, rust #C24E1C, belly #FBF4E6, moss #86A872, bark #2B2320); type Bricolage Grotesque + Figtree.
Deploy: Vercel project `kiko`, root `website`, build `sh build.sh` (downloads the latest release .dmg from GitHub into `download/` and fills in version + size; falls back to linking GitHub Releases). So publishing a new GitHub release and redeploying updates the site's download.

- Website redesign (18 Dec, after feedback "colours dull, laptop not good"): warm sunset palette from the user's reference (cream #FFF6EE, peach, orange #F2642A, ink #3B2317, lavender), Fredoka + Nunito, floating pill nav. Hero = realistic MacBook (dark bezel, silver base) like meetdoki.app with Kiko peeking over the lid (`assets/lid_peek_1..3.webp` from Hanging/peek_1..3: ducks, peeks, waves; "Say hi" button), sunset SVG wallpaper, menu bar, notch island with dancing mini Kiko, a Terminal where a Claude Code session types out and desktop Kiko runs over with the result, a Dock she walks above. Feature cards use the app's painted icons; real changelog timeline; FAQ; footer scene with sleeping Kiko. No testimonials or invented numbers.
- Website update (18 Dec): lid Kiko is now the user's peek video (`Art/kiko video .mp4`, magenta keyed with slice.py `key()`, 15 fps, cropped, → `assets/lid_kiko.webp` animated, 2.3 MB, works in Safari too). Changelog section removed (footer links to CHANGELOG.md). "Made in Nepal" replaced by "Meet the real red pandas" (3 Wikimedia Commons photos with credits: Sayanrony9563 CC BY-SA 4.0, Mathias Appel CC0, Lisa Cyr CC BY 2.0; stats: <10,000 wild, ~50% lost in under 20 years, IUCN Endangered, 500–1,000 in Nepal mostly outside protected areas; range, original panda, threats, Forest Guardians) and a last "Help the real Kikos" support card (Red Panda Network, WWF, small ways). Footer slogan "Little paws need big forests."
- Lid fix: `.lid-kiko` is clipped (overflow hidden) at the bezel line and the animation is shifted down 7.5% (the empty rows under her paws), so while she climbs up nothing overlaps the screen and her paws rest on the edge. Laptop restyled as a MacBook Pro 14 in CSS (aluminium rim, thin bezel, "MacBook Pro" chin, hinge, base with finger notch, glass reflection). The user's Figma mockup (MacBook Pro 14 realistic, community file) needs the Figma connector to pull exactly.

## Website: illustrated footer (Dec 18)
- Footer rebuilt from Shreejan's reference: vine divider, brand + "A little friend for your big ideas." + GitHub / Red Panda Network icons, Product / Red pandas / Community link columns, a painted valley (SVG mountains + art from `Art/no bg assets.png`) with `Art/sleep panda footer.png` asleep in the middle, fireflies and a butterfly, and a dark credit bar.
- Slogan quote removed as asked. Pieces live in `website/assets/foot/`.
- Follow-up: link columns and vines removed. The footer is now the "Little paws need big forests." slogan with Support Red Panda Network / Get Kiko for macOS buttons, a soft rule, centred Kiko brand + tagline, and a smaller sleeping-panda scene.

## Website: Figma MacBook Pro 14 (Dec 18)
- Hero laptop is now the "MacBook Pro 14 — Realistic Mockup (Community)" Figma frame (node 601:318), exported at 2x with the white page background and the display area cut out: `website/assets/macbook_frame.webp`. It sits over the live `.screen`, which is placed in the display hole (left 10.24%, top 2.45%, 79.52% x 85.5%).
- The CSS lid/hinge/base were removed. Lid Kiko is clipped at the top of the display (bottom: 97.6%).
- Swapped to the "laptop mockup (Community)" Figma file (node 3:3): exported, lavender page background and display (314,97 1920x1178 of 2548x1421) cut out. `.lid` sits at left 12.32%, top 6.82%, 75.35% x 82.9%.
- Lid Kiko is now clipped at the lid's top edge (bottom: calc(100% - 3px), img translateY(13%)), so she rises from behind the laptop and her flat-cut body never shows over the black bezel.
