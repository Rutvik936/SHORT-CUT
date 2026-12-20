# SHORT CUT

A late shift. An emergency call from home. A shortcut through the forest.

Rutvik leaves the office on his Bullet after hearing that his mother is in the ICU. The ride starts in city traffic and turns into a first-person survival horror story set in India.

**[Download the Windows game](https://github.com/Rutvik936/SHORT-CUT/releases/latest) · [Codex evidence pack](evidence/README.md) · [Test results](evidence/results.txt)**

![The office district at night](evidence/city.png)

## Browser preview

[Open the WebGL version](https://rutvik936.github.io/SHORT-CUT/) on a desktop with hardware acceleration enabled. The first load is large (349 MB uncompressed). The menu can take several minutes to initialize and the parking transition is particularly demanding. Use the Windows download for the most reliable experience.

## Play on Windows

1. Download **SHORT-CUT-Windows-x64.zip** under Releases. The automatic source archives contain code only.
2. Extract the whole ZIP. Keep `ShortCut.exe`, `ShortCut.pck` and the Notices folder together.
3. Run **ShortCut.exe** and choose **Start Game**. Press Enter when prompted. On a first playthrough, the office comic plays before the parking area loads.

Use WASD and the mouse to move and look, Shift to sprint, E to interact or mount, F to start the bike and Esc to pause. Follow the on-screen prompts for choices and timed actions. Headphones are recommended. The microphone is optional. Includes horror imagery, jumpscares and flashing lights.

The competition edition stops at **SURVIVED** after the temple escape from the forest. The longer story is retained behind a release setting. Later chapters are outside this edition.

## Technical notes

Godot 4.7.2 · GDScript · OpenGL Compatibility · Windows x64. The game runs locally without an API key or account. The recommended starting resolution on integrated graphics is 1280 × 720.

The public tree contains gameplay code, text scenes, shaders, project settings and tests. The commit history is filtered to these source files, with private metadata removed. Art, imported resources, fonts and recordings are distributed inside the playable build under their respective terms. A standalone checkout lacks those assets and cannot re-export the game on its own. See the ZIP's Notices directory for credits.

Start reading at [the menu](scripts/ui/main_menu.gd), [parking](scripts/chapters/production_parking.gd), [the city](scripts/city), [the road](scripts/chapters/production_tapri_road.gd) and [the final crossing](scripts/forest5/final/crossing.gd).
