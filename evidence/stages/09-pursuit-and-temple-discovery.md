# Build / Pursuit and temple discovery

Motorcycle pursuit, safe jungle, loop transitions, Silent Hunt and temple escape. The local B08.5 note identifies gpt-6.2-sol only for resumed verification and commit.

Milestone commit `9cf3313db972f5cb1f5e15854250c06db4938f9a`. Model not verified. Reasoning effort, sandbox mode and thread ID not verified. Historical command exit codes not verified unless quoted.

## Build B08.4 countdown escape and ignition

2026-11-26T12:12:56+05:30 · `951a033f3470016e81aa93cb87ecc51450272ca9`

```text
git diff-tree --root --no-commit-id -r --name-status 951a033f3470016e81aa93cb87ecc51450272ca9
A	scenes/chapters/office_to_escape.tscn
M	scripts/chapters/bhakshi_encounter.gd
M	scripts/chapters/jungle_entry.gd
A	scripts/chapters/jungle_escape.gd
A	scripts/chapters/jungle_escape.gd.uid
M	scripts/player/player_interaction.gd
M	scripts/props/petrol_canister.gd
M	scripts/state/run_state.gd
A	tests/jungle_escape_check.gd
A	tests/jungle_escape_check.gd.uid
M	tests/run_tests.gd
```

## Build B08.5 motorcycle pursuit and CP4

2026-11-26T15:26:50+05:30 · `8cc64a6b6dac53dfffc953172f4ed66c4ff1d446`

```text
git diff-tree --root --no-commit-id -r --name-status 8cc64a6b6dac53dfffc953172f4ed66c4ff1d446
A	scenes/chapters/office_to_pursuit.tscn
M	scripts/chapters/jungle_entry.gd
A	scripts/chapters/jungle_pursuit.gd
A	scripts/chapters/jungle_pursuit.gd.uid
M	scripts/chapters/jungle_terrain.gd
A	scripts/chapters/pursuit_road.gd
A	scripts/chapters/pursuit_road.gd.uid
M	scripts/vehicles/motorcycle.gd
A	tests/jungle_pursuit_check.gd
A	tests/jungle_pursuit_check.gd.uid
M	tests/run_tests.gd
```

## Build B08.6 final pursuit and safe jungle

2026-11-26T17:19:50+05:30 · `ea0e870f7619c1734235c4353493a37f97602a25`

```text
git diff-tree --root --no-commit-id -r --name-status ea0e870f7619c1734235c4353493a37f97602a25
A	scenes/chapters/office_to_safe_jungle.tscn
A	scripts/chapters/jungle_final_pursuit.gd
A	scripts/chapters/jungle_final_pursuit.gd.uid
M	scripts/chapters/jungle_pursuit.gd
M	scripts/chapters/pursuit_road.gd
M	scripts/vehicles/motorcycle.gd
A	tests/jungle_final_pursuit_check.gd
A	tests/jungle_final_pursuit_check.gd.uid
M	tests/run_tests.gd
```

## feat: implement B09.1 safe jungle foundation and CP5

2026-11-27T00:28:05+05:30 · `42e7025ec0af49de37b596bb92b97b92671769b8`

```text
git diff-tree --root --no-commit-id -r --name-status 42e7025ec0af49de37b596bb92b97b92671769b8
A	scenes/chapters/office_to_safe_jungle_foundation.tscn
M	scripts/chapters/jungle_entry.gd
M	scripts/chapters/jungle_final_pursuit.gd
M	scripts/chapters/pursuit_road.gd
A	scripts/chapters/safe_jungle.gd
A	scripts/chapters/safe_jungle.gd.uid
M	scripts/player/player_interaction.gd
M	scripts/state/checkpoint_store.gd
M	tests/run_tests.gd
A	tests/safe_jungle_check.gd
A	tests/safe_jungle_check.gd.uid
```

## feat: implement B09.2 supernatural jungle loop and ending

2026-11-27T11:05:29+05:30 · `3a68441b54fd6fa06b3eacfea516af3511ae6a0c`

```text
git diff-tree --root --no-commit-id -r --name-status 3a68441b54fd6fa06b3eacfea516af3511ae6a0c
A	scenes/chapters/office_to_jungle_loop.tscn
A	scripts/chapters/jungle_loop.gd
A	scripts/chapters/jungle_loop.gd.uid
A	scripts/chapters/jungle_loop_ending.gd
A	scripts/chapters/jungle_loop_ending.gd.uid
M	scripts/chapters/pursuit_road.gd
A	tests/jungle_loop_check.gd
A	tests/jungle_loop_check.gd.uid
M	tests/run_tests.gd
```

## feat: refine B09.2 jungle routes and exploration pacing

2026-11-27T13:10:04+05:30 · `465f4085eff56a26431a1289fe6f63e756ee6ae9`

```text
git diff-tree --root --no-commit-id -r --name-status 465f4085eff56a26431a1289fe6f63e756ee6ae9
M	scenes/chapters/office_to_jungle_loop.tscn
M	scripts/chapters/jungle_loop.gd
M	scripts/player/first_person_controller.gd
M	scripts/state/run_state.gd
M	tests/jungle_loop_check.gd
```

## feat: refine B09.2 jungle terrain and supernatural loop layout

2026-11-27T14:11:19+05:30 · `f382ae40f868180af90be85688182bb10d65432e`

```text
git diff-tree --root --no-commit-id -r --name-status f382ae40f868180af90be85688182bb10d65432e
M	scenes/chapters/office_to_jungle_loop.tscn
A	scripts/chapters/ghat_terrain.gd
A	scripts/chapters/ghat_terrain.gd.uid
M	scripts/chapters/jungle_loop.gd
M	scripts/chapters/jungle_terrain.gd
M	scripts/chapters/pursuit_road.gd
M	scripts/player/player_interaction.gd
M	tests/jungle_loop_check.gd
```

## feat: implement approved B09.2 Phase B jungle greybox

2026-11-27T16:34:20+05:30 · `2bd22cb110f130f3ed32c8fb0c628b9ae858da43`

```text
git diff-tree --root --no-commit-id -r --name-status 2bd22cb110f130f3ed32c8fb0c628b9ae858da43
M	scenes/chapters/office_to_jungle_loop.tscn
A	scripts/chapters/ghat_layout.gd
A	scripts/chapters/ghat_layout.gd.uid
M	scripts/chapters/ghat_terrain.gd
M	scripts/chapters/jungle_loop.gd
M	scripts/chapters/jungle_loop_ending.gd
M	scripts/chapters/safe_jungle.gd
M	tests/jungle_loop_check.gd
```

## fix: conceal B09.2 jungle transitions

2026-11-27T17:37:40+05:30 · `05b88ddc169183e4da5316c6da7018c5c062623c`

```text
git diff-tree --root --no-commit-id -r --name-status 05b88ddc169183e4da5316c6da7018c5c062623c
M	scripts/chapters/ghat_terrain.gd
M	tests/jungle_loop_check.gd
```

## feat: implement B09.3 temple discovery foundation

2026-11-27T18:41:02+05:30 · `6bfd230cb557dc55061f279c7057c2cd0fedf8f6`

```text
git diff-tree --root --no-commit-id -r --name-status 6bfd230cb557dc55061f279c7057c2cd0fedf8f6
A	scenes/chapters/office_to_temple_approach.tscn
M	scripts/chapters/ghat_terrain.gd
M	scripts/chapters/jungle_entry.gd
A	scripts/chapters/temple_approach.gd
A	scripts/chapters/temple_approach.gd.uid
M	scripts/player/first_person_controller.gd
M	scripts/player/player_interaction.gd
M	scripts/props/hiding_spot.gd
M	scripts/state/checkpoint_store.gd
M	tests/run_tests.gd
A	tests/temple_approach_check.gd
A	tests/temple_approach_check.gd.uid
```

## feat: add debug player coordinate display

2026-11-27T23:44:30+05:30 · `4f922df01fc8fa6dd33a2442bbc81a863b07ee53`

```text
git diff-tree --root --no-commit-id -r --name-status 4f922df01fc8fa6dd33a2442bbc81a863b07ee53
M	scenes/player/first_person_player.tscn
A	scripts/ui/debug_coordinates.gd
```

## feat: implement B09.4 Bhakshi Silent Hunt

2026-11-28T00:37:49+05:30 · `48445068f97d06d3bfb02b9b09553c7ea8616a90`

```text
git diff-tree --root --no-commit-id -r --name-status 48445068f97d06d3bfb02b9b09553c7ea8616a90
A	scenes/chapters/office_to_silent_hunt.tscn
M	scripts/chapters/bhakshi_encounter.gd
A	scripts/chapters/silent_hunt.gd
A	scripts/chapters/silent_hunt.gd.uid
M	scripts/chapters/temple_approach.gd
M	scripts/player/player_interaction.gd
M	tests/run_tests.gd
A	tests/silent_hunt_check.gd
A	tests/silent_hunt_check.gd.uid
```

## feat: implement B09.5 final temple escape

2026-11-28T01:47:42+05:30 · `9cf3313db972f5cb1f5e15854250c06db4938f9a`

```text
git diff-tree --root --no-commit-id -r --name-status 9cf3313db972f5cb1f5e15854250c06db4938f9a
A	scenes/chapters/office_to_temple_escape.tscn
M	scripts/chapters/silent_hunt.gd
M	scripts/chapters/temple_approach.gd
A	scripts/chapters/temple_escape.gd
A	scripts/chapters/temple_escape.gd.uid
M	tests/run_tests.gd
A	tests/temple_escape_check.gd
A	tests/temple_escape_check.gd.uid
```
