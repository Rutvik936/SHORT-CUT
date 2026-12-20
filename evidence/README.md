# SHORT CUT · Build with Codex

[Windows game](https://github.com/Rutvik936/SHORT-CUT/releases/latest) · [Source history](https://github.com/Rutvik936/SHORT-CUT/commits/main/) · [Selected test output](results.txt)

## How Codex contributed

The project used Codex for design decisions, GDScript, resource preparation, testing and release packaging. The release session used GPT-6 with PowerShell, Git, Python, Godot, visual inspection, web research and GitHub CLI. Earlier commits are included without assigning them an unverified model.

| Stage | Work and evidence |
| --- | --- |
| Understand | Traced New Game from [the menu](../scripts/ui/main_menu.gd) through the comic and loading screen to the production parking scene. Identified the separate older chapter used by the sanctuary handoff. |
| Plan | Kept the existing gameplay route, separated city visual changes from driving and traffic logic, then checkpointed before the release ending. See [project instructions](../AGENTS.md). |
| Build | [City code](../scripts/city) integrates lighting, spatial traffic, tree batches and riding presentation. [The crossing controller](../scripts/forest5/final/crossing.gd) switches between the short ending and original sanctuary handoff. |
| Test | [Tests](../tests) and [recorded output](results.txt) cover phone choices, traffic, collision, combat, loading and ending branches. |
| Review | Compared fixed views and the same 103 m riding segment on Intel Iris Xe. The richer city reduced average draw calls from 1,228 to 957. Average FPS fell from 59.2 to 40.5, with a 33.56 ms 95th-percentile frame time. A stable 30 FPS minimum is unproven. |
| Document | [Play instructions and source scope](../README.md) describe the competition edition. The game bundle includes third-party notices. |
| Ship | Exported a Windows x64 executable and game pack. Launched the executable and separately exercised the exported game data with Godot. The release includes a SHA-256 checksum. |
| Automate | [Startup verification](verify.gd) drives the real menu, warnings, comic and parking loader. [Ending verification](ending.gd) exercises the final encounter from a staged checkpoint. |

## Selected user prompts

> the plant leaves are less dense can you make them dense also look for a optimal way for that search internet and only apply that to the city trees

> Start the full 30-task production pass after the city work

> we need to deploy and submit this  project in 40mins so we are short on the time

The deadline build prioritizes the tested city route and the temporary release ending. The larger 30-task polish list remains in progress.

## Reproduce the startup check

Use the Godot 4.7.2 Windows console editor executable with the extracted game pack and this repository's verification script. Use a fresh user profile for an independent first run. The test writes a local introduction preference.

```powershell
& $godot --main-pack $pack --resolution 1280x720 --audio-driver Dummy --max-fps 60 --script (Resolve-Path .\evidence\verify.gd).Path -- --first-view
```

Set `$godot` and `$pack` to the absolute paths to the console executable and ShortCut.pck. The profile used during release testing was separate from the player's saves.

## Results and limits

The exported startup check passed 47 assertions. Production source tests passed 114 phone, 21 traffic, 32 accident and 11 junction assertions. The ending test confirmed the menu button and the original continuation with the gate disabled in a separate run. These are targeted checks. No uninterrupted full-game playthrough is claimed. Godot reported cleanup warnings on exit, including two leaked textures in a parking test.

<details><summary>Ending screenshot · spoiler</summary>

![The short ending at 720p](ending.png)

</details>


## Distribution checks

The [public release](https://github.com/Rutvik936/SHORT-CUT/releases/tag/v1.0.0) downloaded without authentication and matched SHA-256 `235a71b7b514f05b58585cea6e6d47faf919dc1d4a8fa9f43a707c255a521d91`. The replay path passed 25 further startup checks including the call at 2.017 seconds, timeout and callback. The [Pages workflow](../.github/workflows/pages.yml) verifies and reuses the identical game pack for WebGL. The live launcher returned HTTP 200. A local Edge browser run reached the game menu and parking loading screen. The 110-second screenshot timeout during the parking transition means smooth browser gameplay is unverified.
