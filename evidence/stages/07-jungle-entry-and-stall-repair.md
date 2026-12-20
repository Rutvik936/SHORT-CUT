# Build / Jungle entry and stall repair

Fuel recovery leads to the first confrontation. Closed stall collision was corrected in 2bb431d.

Milestone commit `aacf6f0ed146dcaf79c48d115a0c2955245680a6`. Model not verified. Reasoning effort, sandbox mode and thread ID not verified. Historical command exit codes not verified unless quoted.

## Build B08.1 jungle chase foundation

2026-11-25T17:14:18+05:30 · `d35f177c54f6632dd334d003859e06282f3e34b8`

```text
git diff-tree --root --no-commit-id -r --name-status d35f177c54f6632dd334d003859e06282f3e34b8
M	scenes/chapters/shortcut_tapri.tscn
M	scripts/chapters/shortcut_tapri.gd
M	scripts/chapters/tapri_station.gd
A	scripts/state/checkpoint_store.gd
A	scripts/state/checkpoint_store.gd.uid
M	scripts/state/run_balance.gd
M	scripts/state/run_state.gd
A	tests/jungle_foundation_check.gd
A	tests/jungle_foundation_check.gd.uid
M	tests/run_state_check.gd
M	tests/run_tests.gd
M	tests/shortcut_tapri_check.gd
```

## Fix closed tapri stall collision

2026-11-25T18:08:04+05:30 · `2bb431d17c494b2662ef50be1f99706eaa3ea8ea`

```text
git diff-tree --root --no-commit-id -r --name-status 2bb431d17c494b2662ef50be1f99706eaa3ea8ea
M	scenes/chapters/shortcut_tapri.tscn
M	scripts/chapters/shortcut_tapri.gd
M	tests/shortcut_tapri_check.gd
```

## Build B08.2 jungle entry and petrol recovery

2026-11-25T19:14:41+05:30 · `286a59c250cc4ad886ae87502d619e370b093397`

```text
git diff-tree --root --no-commit-id -r --name-status 286a59c250cc4ad886ae87502d619e370b093397
A	scenes/chapters/jungle_entry.tscn
A	scenes/chapters/office_to_jungle.tscn
A	scenes/props/petrol_canister.tscn
A	scripts/chapters/jungle_entry.gd
A	scripts/chapters/jungle_entry.gd.uid
A	scripts/chapters/jungle_terrain.gd
A	scripts/chapters/jungle_terrain.gd.uid
M	scripts/player/player_interaction.gd
M	scripts/props/carryable_prop.gd
A	scripts/props/petrol_canister.gd
A	scripts/props/petrol_canister.gd.uid
M	scripts/state/checkpoint_store.gd
M	scripts/vehicles/motorcycle.gd
A	tests/jungle_entry_check.gd
A	tests/jungle_entry_check.gd.uid
M	tests/run_tests.gd
```

## Build B08.3 first Bhakshi confrontation

2026-11-25T22:32:52+05:30 · `aacf6f0ed146dcaf79c48d115a0c2955245680a6`

```text
git diff-tree --root --no-commit-id -r --name-status aacf6f0ed146dcaf79c48d115a0c2955245680a6
A	scenes/chapters/bhakshi_encounter.tscn
A	scenes/chapters/office_to_confrontation.tscn
A	scripts/chapters/bhakshi_encounter.gd
A	scripts/chapters/bhakshi_encounter.gd.uid
M	scripts/chapters/jungle_entry.gd
M	scripts/chapters/jungle_terrain.gd
M	scripts/player/first_person_controller.gd
M	scripts/player/player_interaction.gd
M	scripts/state/checkpoint_store.gd
A	tests/bhakshi_encounter_check.gd
A	tests/bhakshi_encounter_check.gd.uid
M	tests/run_tests.gd
```
