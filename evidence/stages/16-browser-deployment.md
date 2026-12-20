# Automate / Browser deployment

Pages checks the Windows archive and extracted pack SHA-256 values before deploying the browser runtime.

Milestone commit `38d8f25ca1a88c699013cdcce3b75b4cf9110216`. Model not verified. Reasoning effort, sandbox mode and thread ID not verified. Historical command exit codes not verified unless quoted.

## Publish a browser player with the verified Windows release game pack and Godot WebGL runtime

2026-12-20T23:26:22+05:30 · `38d8f25ca1a88c699013cdcce3b75b4cf9110216`

```text
git diff-tree --root --no-commit-id -r --name-status 38d8f25ca1a88c699013cdcce3b75b4cf9110216
A	.github/workflows/pages.yml
A	web/index.html
A	web/runtime.zip
```
