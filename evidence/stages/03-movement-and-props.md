# Build / Movement and props

First-person controller, interaction room and carrying an object into hiding.

Milestone commit `987d3cac377b5646accea59e27dc6065dd70362e`. Model not verified. Reasoning effort, sandbox mode and thread ID not verified. Historical command exit codes not verified unless quoted.

## Build B01 first-person movement prototype

2026-11-23T23:43:22+05:30 · `45b7876249f95297d68841c359cde698a90f31dc`

```text
git diff-tree --root --no-commit-id -r --name-status 45b7876249f95297d68841c359cde698a90f31dc
M	project.godot
A	scenes/player/first_person_player.tscn
A	scenes/prototypes/movement_room.tscn
A	scripts/player/first_person_controller.gd
A	scripts/player/first_person_controller.gd.uid
A	tests/movement_room_check.gd
A	tests/movement_room_check.gd.uid
```

## Build B02 reusable interactions and props

2026-11-23T23:58:52+05:30 · `3419aba8aed9e03956c304f47559e73c62818c49`

```text
git diff-tree --root --no-commit-id -r --name-status 3419aba8aed9e03956c304f47559e73c62818c49
M	project.godot
M	scenes/player/first_person_player.tscn
A	scenes/props/carryable_prop.tscn
A	scenes/props/hiding_spot.tscn
M	scenes/prototypes/movement_room.tscn
M	scripts/player/first_person_controller.gd
A	scripts/player/player_interaction.gd
A	scripts/player/player_interaction.gd.uid
A	scripts/props/carryable_prop.gd
A	scripts/props/carryable_prop.gd.uid
A	scripts/props/hiding_spot.gd
A	scripts/props/hiding_spot.gd.uid
A	tests/interaction_room_check.gd
A	tests/interaction_room_check.gd.uid
```

## Allow hiding while carrying a prop

2026-11-24T00:31:52+05:30 · `987d3cac377b5646accea59e27dc6065dd70362e`

```text
git diff-tree --root --no-commit-id -r --name-status 987d3cac377b5646accea59e27dc6065dd70362e
M	scripts/player/player_interaction.gd
M	tests/interaction_room_check.gd
```
