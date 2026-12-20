# Build / Office and roadside UI

Phone choices, physical route selection, motorcycle recovery, roadside interactions and HUD changes.

Milestone commit `d1e48c53806f6f30214e2bd3ecc84c24ebf8af88`. Model not verified. Reasoning effort, sandbox mode and thread ID not verified. Historical command exit codes not verified unless quoted.

## Build B06 office departure and traffic

2026-11-24T13:24:49+05:30 · `ff3460920641d11f5fd835518b313e7fc7b82f87`

```text
git diff-tree --root --no-commit-id -r --name-status ff3460920641d11f5fd835518b313e7fc7b82f87
A	scenes/chapters/office_traffic.tscn
A	scripts/chapters/office_traffic.gd
A	scripts/chapters/office_traffic.gd.uid
A	tests/office_traffic_check.gd
A	tests/office_traffic_check.gd.uid
M	tests/run_tests.gd
```

## Refine B06 phone, road choices and bike recovery

2026-11-24T15:47:09+05:30 · `9800efc8a76e6707b8ce54081f4d1a1ad6327a07`

```text
git diff-tree --root --no-commit-id -r --name-status 9800efc8a76e6707b8ce54081f4d1a1ad6327a07
M	project.godot
M	scenes/chapters/office_traffic.tscn
M	scenes/vehicles/motorcycle.tscn
M	scripts/chapters/office_traffic.gd
M	scripts/player/first_person_controller.gd
M	scripts/player/player_interaction.gd
M	scripts/vehicles/motorcycle.gd
M	tests/interaction_room_check.gd
M	tests/motorcycle_check.gd
M	tests/office_traffic_check.gd
```

## Add backward motorcycle pulling and optional subtitle

2026-11-24T16:34:29+05:30 · `a9d7369fcc01557a290e27c0affe592d3965a047`

```text
git diff-tree --root --no-commit-id -r --name-status a9d7369fcc01557a290e27c0affe592d3965a047
M	scenes/chapters/office_traffic.tscn
M	scenes/prototypes/motorcycle_test.tscn
A	scenes/prototypes/optional_subtitle.tscn
M	scripts/chapters/office_traffic.gd
M	scripts/prototypes/motorcycle_test_hud.gd
A	scripts/prototypes/optional_subtitle.gd
A	scripts/prototypes/optional_subtitle.gd.uid
M	scripts/state/run_state.gd
M	scripts/vehicles/motorcycle.gd
M	tests/motorcycle_check.gd
M	tests/office_traffic_check.gd
```

## Build B07 shortcut and chai tapri

2026-11-24T23:33:41+05:30 · `f61d0978b6bd0e1c623d90902dece9259a7af971`

```text
git diff-tree --root --no-commit-id -r --name-status f61d0978b6bd0e1c623d90902dece9259a7af971
A	scenes/chapters/office_to_tapri.tscn
A	scenes/chapters/shortcut_mirror.tscn
A	scenes/chapters/shortcut_tapri.tscn
A	scripts/chapters/shortcut_tapri.gd
A	scripts/chapters/shortcut_tapri.gd.uid
A	scripts/chapters/tapri_station.gd
A	scripts/chapters/tapri_station.gd.uid
M	tests/run_tests.gd
A	tests/shortcut_tapri_check.gd
A	tests/shortcut_tapri_check.gd.uid
```

## Refine B07 tea seller interactions

2026-11-25T00:13:45+05:30 · `0d2976c5c62855508971f59eda16aa0211bd5c96`

```text
git diff-tree --root --no-commit-id -r --name-status 0d2976c5c62855508971f59eda16aa0211bd5c96
M	scripts/chapters/shortcut_tapri.gd
M	scripts/chapters/tapri_station.gd
M	scripts/player/first_person_controller.gd
M	scripts/player/player_interaction.gd
M	tests/shortcut_tapri_check.gd
```

## Improve B07 HUD, interaction and shortcut lighting

2026-11-25T01:00:56+05:30 · `d1e48c53806f6f30214e2bd3ecc84c24ebf8af88`

```text
git diff-tree --root --no-commit-id -r --name-status d1e48c53806f6f30214e2bd3ecc84c24ebf8af88
M	scenes/chapters/shortcut_tapri.tscn
A	scenes/prototypes/tapri_water_test.tscn
A	scenes/ui/gameplay_hud.tscn
M	scripts/chapters/shortcut_tapri.gd
M	scripts/state/run_state.gd
A	scripts/ui/gameplay_hud.gd
A	scripts/ui/gameplay_hud.gd.uid
M	tests/shortcut_tapri_check.gd
```
