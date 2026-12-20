# Build / Run state and motorcycle

Inventory, reverse motion and delayed stamina recovery share persistent gameplay state.

Milestone commit `7e4d9355486c05dc731ff8d3b28015f26ff8bbb6`. Model not verified. Reasoning effort, sandbox mode and thread ID not verified. Historical command exit codes not verified unless quoted.

## Build B04 shared run state and inventory

2026-11-24T00:55:52+05:30 · `7e979f90cddbdcd9c297769507923364e117ffcc`

```text
git diff-tree --root --no-commit-id -r --name-status 7e979f90cddbdcd9c297769507923364e117ffcc
M	scenes/prototypes/movement_room.tscn
A	scenes/prototypes/run_state_hud.tscn
M	scripts/player/first_person_controller.gd
A	scripts/prototypes/run_state_hud.gd
A	scripts/prototypes/run_state_hud.gd.uid
A	scripts/state/run_balance.gd
A	scripts/state/run_balance.gd.uid
A	scripts/state/run_item_definition.gd
A	scripts/state/run_item_definition.gd.uid
A	scripts/state/run_state.gd
A	scripts/state/run_state.gd.uid
A	tests/run_state_check.gd
A	tests/run_state_check.gd.uid
M	tests/run_tests.gd
```

## Build B05 motorcycle controller prototype

2026-11-24T01:12:54+05:30 · `27f61c3622004f5876b6c0758658c6a6652990a9`

```text
git diff-tree --root --no-commit-id -r --name-status 27f61c3622004f5876b6c0758658c6a6652990a9
M	project.godot
A	scenes/prototypes/motorcycle_test.tscn
A	scenes/vehicles/motorcycle.tscn
M	scripts/player/first_person_controller.gd
M	scripts/player/player_interaction.gd
A	scripts/prototypes/motorcycle_test_hud.gd
A	scripts/prototypes/motorcycle_test_hud.gd.uid
A	scripts/vehicles/motorcycle.gd
A	scripts/vehicles/motorcycle.gd.uid
M	tests/fixtures/movement_room_fixture.gd
A	tests/motorcycle_check.gd
A	tests/motorcycle_check.gd.uid
M	tests/run_tests.gd
```

## Add foot-powered motorcycle reverse

2026-11-24T01:28:52+05:30 · `575bd04a1df2112d99972d97fe731f2e16178964`

```text
git diff-tree --root --no-commit-id -r --name-status 575bd04a1df2112d99972d97fe731f2e16178964
M	scripts/vehicles/motorcycle.gd
M	tests/motorcycle_check.gd
```

## Restore stamina recovery while riding

2026-11-24T01:40:43+05:30 · `fe70834c301926d2c83f777b80874eef3772f389`

```text
git diff-tree --root --no-commit-id -r --name-status fe70834c301926d2c83f777b80874eef3772f389
M	scripts/state/run_state.gd
M	scripts/vehicles/motorcycle.gd
M	tests/motorcycle_check.gd
```

## Add shared stamina recovery delay

2026-11-24T01:45:18+05:30 · `7e4d9355486c05dc731ff8d3b28015f26ff8bbb6`

```text
git diff-tree --root --no-commit-id -r --name-status 7e4d9355486c05dc731ff8d3b28015f26ff8bbb6
M	scripts/player/first_person_controller.gd
M	scripts/state/run_balance.gd
M	scripts/state/run_state.gd
M	scripts/vehicles/motorcycle.gd
M	tests/motorcycle_check.gd
M	tests/run_state_check.gd
```
