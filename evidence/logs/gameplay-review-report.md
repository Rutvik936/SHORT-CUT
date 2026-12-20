# Gameplay review provenance

The workspace contains developer playtests and scripted checks. Independent reviewer identity, thread ID, review base (--base), P1/P2 grading and codex exec review output are not verified. No independent review passes could be identified. Commit parents below are historical context only.

| Observation | Source change in public history | Regression evidence |
|---|---|---|
| Closed tea stall collision | 2bb431d following d35f177 changes scenes/chapters/shortcut_tapri.tscn and scripts/chapters/shortcut_tapri.gd | tests/shortcut_tapri_check.gd changed with the patch. See B07 in the [run log](verification.md). |
| Snapshot checks missed post-retry movement | b2cda65 following aacf6f0 updates scripts/chapters/bhakshi_encounter.gd and scripts/player/first_person_controller.gd | tests/bhakshi_encounter_check.gd extended. Local evidence/2026-11-25-build-b08-3.md identifies the separate movement report. |
| Parking loading in WebGL | Local web2 capture timed out. web3 emitted repeated null scene tree diagnostics. | No verified fix. Prefer the Windows release. |

The city comparison in the [release record](../README.md) shows the tradeoff on the same 103 m segment. Draw calls averaged 1,228 then 957. Average FPS fell from 59.2 to 40.5. A stable floor of 30 FPS is not verified.
