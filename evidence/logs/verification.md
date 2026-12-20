# Fresh verification output

Separate from the historical release record. Console editor 4.7.2.stable.official.ed1daf0bf. Commands run from the asset-complete development workspace with APPDATA and LOCALAPPDATA set to dedicated test directories. Selected verbatim results below.

## tests

```powershell
& .godot/stage2-runtime/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd
```

tests exit not verified

```text
RESULT [b01]: 10 passed, 0 failed.
RESULT [b02]: 28 passed, 0 failed.
RESULT [b04]: 39 passed, 0 failed.
RESULT [b05]: 68 passed, 0 failed.
FAIL [b06] Incoming ringtone defaults to five seconds
FAIL [b06] All four notifications display separately with exact copy and no duplicates
FAIL [b06] Message sequence uses the requested 0.0, 0.7, 1.1 and 1.6 second offsets
FAIL [b06] Callback prompt appears while the parking exit remains gated
FAIL [b06] Attempting to leave before callback displays the exact reminder and repeats the prompt
FAIL [b06] P starts the Sister callback while the player remains mounted and the bike stays running
FAIL [b06] Movement remains responsive during the Sister conversation
FAIL [b06] Conversation completion records the emergency and opens the parking exit
FAIL [b06] Parking exit opens after the required conversation
RESULT [b06]: 54 passed, 9 failed.
RESULT [b07]: 109 passed, 0 failed.
RESULT [b08_1]: 17 passed, 0 failed.
FAIL [b08_2] Held throttle reaches first exhaustion in 45â€“60 simulated seconds (60.0)
FAIL [b08_2] Case ended before completing its checks
RESULT [b08_2]: 7 passed, 2 failed.
RESULT [b08_3]: 87 passed, 0 failed.
RESULT [b08_4]: 68 passed, 0 failed.
FAIL [b08_5] Normal input ride reaches the one-time cracking tree in 90â€“120 simulated seconds
FAIL [b08_5] Route locations advance drizzle, lightning, pursuit and heavy rain in order
FAIL [b08_5] Case ended before completing its checks
RESULT [b08_5]: 23 passed, 3 failed.
```

## first-view

```powershell
& .godot/stage2-runtime/Godot_v4.7.2-stable_win64_console.exe --headless --max-fps 60 --main-pack .godot/ship/windows/ShortCut.pck --script (Resolve-Path .godot/ship/source/evidence/verify.gd).Path -- --first-view
```

first-view exit 0

```text
STARTUP_INTRO_COMPLETED passed=47 failed=0
WARNING: 56 ObjectDB instances were leaked at exit (run with `--verbose` for details).
```

## replay

```powershell
& .godot/stage2-runtime/Godot_v4.7.2-stable_win64_console.exe --headless --max-fps 60 --main-pack .godot/ship/windows/ShortCut.pck --script (Resolve-Path .godot/ship/source/evidence/verify.gd).Path -- --replay --skip-comics --phone-follow
```

replay exit 0

```text
SCRIPT ERROR: Cannot call method 'save_png' on a null value.
SCRIPT ERROR: Cannot call method 'save_png' on a null value.
SCRIPT ERROR: Cannot call method 'save_png' on a null value.
STARTUP_INTRO_COMPLETED passed=22 failed=0
WARNING: 56 ObjectDB instances were leaked at exit (run with `--verbose` for details).
```

Headless replay produced screenshot capture diagnostics in evidence/verify.gd. No visual validation inferred from these checks. The startup run reported an ObjectDB leak at shutdown.
