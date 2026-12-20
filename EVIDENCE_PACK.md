# SHORT CUT | Codex engineering evidence

[Public repository](https://github.com/Rutvik936/SHORT-CUT) · [Windows release](https://github.com/Rutvik936/SHORT-CUT/releases/tag/v1.0.0) · [Browser preview](https://rutvik936.github.io/SHORT-CUT/)

The public origin is `https://github.com/Rutvik936/SHORT-CUT.git`. This audit covers the filtered source up to `f761b28b7ec6f5c1413aa76817aeb96a82c9fb6c`. The asset-complete development checkout has separate history and no configured remote. No root license file verified. Existing rights and bundled Notices remain unchanged. Codex CLI version not verified.

**Run locally** — Extract SHORT-CUT-Windows-x64.zip intact. In the extracted folder run `.\ShortCut.exe`. Choose Start Game and press Enter at each prompt. The public checkout excludes licensed media and cannot independently export the game. See the [release instructions](README.md).

## 1. Problem worth solving and architecture

A phone decision in an office car park has to survive mounting, road choices, combat and checkpoint retries. A single scene preview cannot establish that the same rider, inventory and consequences survive these handoffs. The [Godot project](project.godot) starts at the [menu](scripts/ui/main_menu.gd). [Shared state](scripts/state/run_state.gd) and [chapter fixtures](tests/run_tests.gd) separate progression from replaceable visuals. The Compatibility renderer targets integrated graphics. The [crossing controller](scripts/forest5/final/crossing.gd) selects the short competition ending. Later branches remain in source.

[Agent rules](AGENTS.md) require reading design notes, preserving story approvals and withholding private data. The audit read the local specs without editing gameplay. [Microphone settings](scripts/chapters/haveli_chalisa_microphone.gd) include a local preference file and calibration. [Pages automation](.github/workflows/pages.yml) disables persisted checkout credentials and verifies archive and game pack hashes. Raw session logs are excluded.

## 2. Lifecycle and engineering discipline

Public author dates span 2026-11-23T23:25:30+05:30 through 2026-12-20T23:33:30+05:30. A single distinct author name in this filtered history cannot prove individual authorship or eligibility. The workshop date reported is 21 November 2026. The internal 11 December target predates publication. Official cutoff not verified.

| Stage | Scope | Model | Effort | Sandbox | Thread ID | Commit | Stage Record |
|---|---|---|---|---|---|---|---|
| Understand | Project baseline | not verified | not verified | not verified | not verified | `77cb49e` | [Record](evidence/stages/01-project-baseline.md) |
| Plan | Design gates | not verified | not verified | not verified | not verified | `726dcb0` local | [Record](evidence/stages/02-design-gates.md) |
| Build | Movement and props | not verified | not verified | not verified | not verified | `987d3ca` | [Record](evidence/stages/03-movement-and-props.md) |
| Test | Scene fixtures | not verified | not verified | not verified | not verified | `1d4655b` | [Record](evidence/stages/04-scene-fixtures.md) |
| Build | Run state and motorcycle | not verified | not verified | not verified | not verified | `7e4d935` | [Record](evidence/stages/05-run-state-and-motorcycle.md) |
| Build | Office and roadside UI | not verified | not verified | not verified | not verified | `d1e48c5` | [Record](evidence/stages/06-office-and-roadside-ui.md) |
| Build | Jungle entry and stall repair | not verified | not verified | not verified | not verified | `aacf6f0` | [Record](evidence/stages/07-jungle-entry-and-stall-repair.md) |
| Review | Checkpoint movement fix | not verified | not verified | not verified | not verified | `b2cda65` | [Record](evidence/stages/08-checkpoint-movement-fix.md) |
| Build | Pursuit and temple discovery | not verified | not verified | not verified | not verified | `9cf3313` | [Record](evidence/stages/09-pursuit-and-temple-discovery.md) |
| Build | Sanctuary and Haveli | not verified | not verified | not verified | not verified | `9f569bb` | [Record](evidence/stages/10-sanctuary-and-haveli.md) |
| Test | Later chapter fixtures | not verified | not verified | not verified | not verified | `5b6e2aa` | [Record](evidence/stages/11-later-chapter-fixtures.md) |
| Build | Bike menu and comics | not verified | not verified | not verified | not verified | `39ce345` | [Record](evidence/stages/12-bike-menu-and-comics.md) |
| Review | Urban environment iterations | not verified | not verified | not verified | not verified | `1ab0d78` | [Record](evidence/stages/13-urban-environment-iterations.md) |
| Build | City checkpoint | not verified | not verified | not verified | not verified | `5a0e166` | [Record](evidence/stages/14-city-checkpoint.md) |
| Ship | Windows competition route | GPT-6 (release record) | not verified | not verified | not verified | `4831e5f` | [Record](evidence/stages/15-windows-competition-route.md) |
| Automate | Browser deployment | not verified | not verified | not verified | not verified | `38d8f25` | [Record](evidence/stages/16-browser-deployment.md) |
| Document | Release evidence sync | not verified | not verified | not verified | not verified | `f761b28` | [Record](evidence/stages/17-release-evidence-sync.md) |

## 3. Agent capability use and review impact

[Preserved prompts](evidence/logs/prompts.md) and [release evidence](evidence/README.md) document developer direction, PowerShell and Git inspection, asset checks, Godot captures, Python packaging and GitHub CLI. The initialization note identifies the GPT-6 family only. Earlier specific model entries apply solely to the tasks named in their records. Complete responses, session timestamps, token usage, CLI flags, skills and scheduled jobs are not verified from local session logs. This audit used an isolated release checkout and separate game preference directories.

[Review attribution and fixes](evidence/logs/gameplay-review-report.md) covers the closed stall collision in `scripts/chapters/shortcut_tapri.gd` at `2bb431d` and post-retry control in `scripts/chapters/bhakshi_encounter.gd` at `b2cda65`. No independent diff review, P1/P2 labels or corresponding base and thread IDs verified.

## 4. Verified results after gameplay edits

[Fresh verification log](evidence/logs/verification.md) includes failures. Unfinished runs have no inferred totals. B06 phone expectations and B08.2 fuel exhaustion failed in development fixtures. Whether these failures reproduce in the packaged game is not verified. [Historical release output](evidence/results.txt) is separate. No package.json or TypeScript pipeline was found. Type check, separate lint, clean export duration, security audit and uninterrupted end-to-end performance are not verified. No gameplay or build configuration was changed for this audit.

The repository, release, evidence directory, ZIP and Pages launcher returned HTTP 200. Browser parking stalled. Windows archive `builds/SHORT-CUT-Windows-x64.zip` measured 299386462 bytes. Local SHA-256 from Python hashlib matched the Pages workflow, `235a71b7b514f05b58585cea6e6d47faf919dc1d4a8fa9f43a707c255a521d91`.


## tests

```powershell
& .godot/stage2-runtime/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd
```

tests exit not verified

- RESULT [b01]: 10 passed, 0 failed.
- RESULT [b02]: 28 passed, 0 failed.
- RESULT [b04]: 39 passed, 0 failed.
- RESULT [b05]: 68 passed, 0 failed.
- RESULT [b06]: 54 passed, 9 failed.
- RESULT [b07]: 109 passed, 0 failed.
- RESULT [b08_1]: 17 passed, 0 failed.
- RESULT [b08_2]: 7 passed, 2 failed.
- RESULT [b08_3]: 87 passed, 0 failed.
- RESULT [b08_4]: 68 passed, 0 failed.
- RESULT [b08_5]: 23 passed, 3 failed.

## first-view

```powershell
& .godot/stage2-runtime/Godot_v4.7.2-stable_win64_console.exe --headless --max-fps 60 --main-pack .godot/ship/windows/ShortCut.pck --script (Resolve-Path .godot/ship/source/evidence/verify.gd).Path -- --first-view
```

first-view exit 0

- STARTUP_INTRO_COMPLETED passed=47 failed=0

## replay

```powershell
& .godot/stage2-runtime/Godot_v4.7.2-stable_win64_console.exe --headless --max-fps 60 --main-pack .godot/ship/windows/ShortCut.pck --script (Resolve-Path .godot/ship/source/evidence/verify.gd).Path -- --replay --skip-comics --phone-follow
```

replay exit 0

- STARTUP_INTRO_COMPLETED passed=22 failed=0
