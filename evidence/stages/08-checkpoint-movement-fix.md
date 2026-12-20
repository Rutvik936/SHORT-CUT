# Review / Checkpoint movement fix

B08.3 manual testing exposed movement after a retry. The patch also revises encounter cues. See the review log for attribution.

Milestone commit `b2cda658b0f0592d7d3263cf94416d49c6ee8247`. Model not verified. Reasoning effort, sandbox mode and thread ID not verified. Historical command exit codes not verified unless quoted.

## Fix B08.3 checkpoint movement and encounter cues

2026-11-25T23:58:46+05:30 · `b2cda658b0f0592d7d3263cf94416d49c6ee8247`

```text
git diff-tree --root --no-commit-id -r --name-status b2cda658b0f0592d7d3263cf94416d49c6ee8247
M	scenes/chapters/bhakshi_encounter.tscn
M	scripts/chapters/bhakshi_encounter.gd
M	scripts/chapters/jungle_entry.gd
M	scripts/player/first_person_controller.gd
M	scripts/player/player_interaction.gd
M	scripts/vehicles/motorcycle.gd
M	tests/bhakshi_encounter_check.gd
```
