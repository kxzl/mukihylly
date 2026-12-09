# Owner decisions, 2026-12-09

| Topic | Decision |
|---|---|
| Fonts | An agent bundles Nunito and Patrick Hand (both SIL OFL 1.1) as font files, with their licence texts. This is an owner instruction under the binaries rule in `AGENTS.md`. Patrick Hand is for titles, Nunito for body and labels. The files are in `assets/fonts` and `AGENTS.md` says so. |
| Diorama art | The branch `design/pencil-diorama` is merged into main: the style guide v2, `tools/pencil/`, `assets/ui/` (icons, kit, doodles, `grain.png`) and the scene WebPs with the `diorama` and `diorama_dark` blocks in `assets/scenes/scenes.json`. The owner accepts these binaries. Wiring the scenes into the app is a later pull request. |
| Mug route | The mug detail uses a Hero pop-out from the shelf. Every other route keeps the page turn. This amends Q29 of `2026-12-08-owner-decisions.md`. |
| Parallax | Scroll parallax on the scene layers, driven by the user's scroll and off under Reduced motion. No tilt. This replaces "No parallax in v1" in `style-guide.md` section 2. |
