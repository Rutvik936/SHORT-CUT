# Preserved excerpts and decisions

Partial quotations from dated project notes, grouped by source. These dates identify documents. Individual turn times, full replies and token usage are not verified. See stage records for implementation outcomes.

## 2026-11-23-build-b01

> I approve Build task B01.
> Build a reusable first-person player controller
> and a lightweight 3D movement testing room.
> Only implement B01 in this task.

## 2026-11-23-build-b02

> I approve Build task B02 — Reusable interactions and props.
> Recapturing the mouse must not accidentally throw
> an object.
> Do not mark B02 fully complete until required
> manual testing has passed.
> Allow the player to enter and exit hiding spots
> while carrying an object.

## 2026-11-23-plan

> I approve the Plan stage and the proposed development roadmap for SHORT CUT.
> Our primary objective is to build a complete, playable, lightweight 3D horror game before improving graphics.
> If the exact model name is unavailable, mark it as unverified instead of guessing.
> Do not start gameplay coding yet.

## 2026-11-23-understand-and-environment

> Read AGENTS.md and all files inside the docs folder.
> We are currently in the Understand stage of the Codex lifecycle.
> I have manually corrected the project folder structure.
> Verify and prepare the local development environment for SHORT CUT.
> Proceed with the project initialization for SHORT CUT.
> Do not start gameplay coding yet.

## 2026-11-24-build-b03

> I approve Build task B03 — Test entry point
> and scene fixture.
> Verify all 37 previously passing checks.
> Do not start B04.

## 2026-11-24-build-b04

> I approve Build task B04 — Run state, meters,
> karma, and inventory.
> Use configurable provisional values for testing.
> Do not start B05.

## 2026-11-24-build-b05

> I approve Build task B05 — Motorcycle controller.
> Prevent conflicting actions and accidental
> item consumption or prop release.
> Keep B05 open until manual gameplay verification.
> I approve adding low-speed reverse movement
> to the motorcycle controller.
> After reverse movement stops, stamina recovery
> must resume automatically without dismounting.
> Add a configurable stamina recovery delay of
> 0.5 seconds to the shared stamina system.

## 2026-11-24-build-b06

> I approve Build task B06 — Office and traffic.
> The sister's emergency call occurs in the parking
> area when Rutvik approaches his motorcycle,
> before leaving for home.
> Do not silently discard, overwrite, or commit them.
> Replace the compulsory initial call acknowledgement
> with a branching phone interaction.
> Replace the compulsory numbered shortcut menu
> with physical route selection.
> Backward pulling while pushing the motorcycle,
> with a humorous low-stamina dialogue.

## 2026-11-24-build-b07

> Implement B07 — Shortcut and chai tapri.
> Crush: increase fear by 10 and trigger an
> eerie whisper cue.
> Keep B07 open until user manual verification.
> Hug becomes available only after comforting.
> Punch must not be a dialogue menu option.
> Remove the separate Ignore menu option.
> Do not claim visual quality has been verified
> solely through headless tests.

## 2026-12-06-bhakshi-rigging-stage-2

> Begin Stage 2: Bhakshi Character Rigging.
> The master anatomical model has already been approved and saved.
> - Preserve `bhakshi_master_anatomy.blend` without modification.
> - Create a separate working copy named `bhakshi_rig_v01.blend`.
> - Construct an anatomically correct armature.
> - Include spine, neck, head, shoulders, arms, elbows, wrists, individual fingers, pelvis, legs and feet.
> - Establish proper joint positions, bone hierarchy and weight painting.
> - Ensure the claws follow finger movements correctly.
> - Evaluate whether a separate retopologized mesh is necessary for efficient rigging, given the high-resolution master geometry.
> - Test standing, flying, crawling and attacking poses.
> - Check for unnatural stretching, broken joints and mesh deformation.
> - Preserve the neutral standing pose.
> Provide actual screenshots of the skeleton, weight painting and pose tests.
> Do not add hair, saree, textures or integrate the character into Godot yet.
> Stop after rigging validation and wait for creative approval.

## 2026-12-06-bhakshi-silhouette-v01

> The Flying_Jumpscare pose in bhakshi_rig_v02.blend is approved.
> Preserve all existing approved files.
> Create the next working version focused on Bhakshi’s silhouette development.
> Next tasks:
> 1. Add primary hair masses that conceal the face.
> 2. Leave narrow openings so the eyes can later be visible.
> 3. Make the hair flow backward according to the approved flying direction.
> 4. Build a basic torn saree blockout with trailing cloth shapes.
> 5. Add simple blockout accessories for bangles and necklace.
> 6. Focus on silhouette and shape only.
> 7. Do not do final texturing, detailed materials, or Godot integration yet.
> Generate actual clay renders from the front, side, top, and three-quarter views.
> Also provide one comparison render against the approved primary reference.
> Stop for creative approval after hair and saree blockout.
