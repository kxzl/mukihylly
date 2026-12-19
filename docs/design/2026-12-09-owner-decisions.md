# Owner decisions, 2026-12-09

| Topic | Decision |
|---|---|
| Fonts | An agent bundles Nunito and Patrick Hand (both SIL OFL 1.1) as font files, with their licence texts. This is an owner instruction under the binaries rule in `AGENTS.md`. Patrick Hand is for titles, Nunito for body and labels. The files are in `assets/fonts` and `AGENTS.md` says so. |
| Diorama art | The branch `design/pencil-diorama` is merged into main: the style guide v2, `tools/pencil/`, `assets/ui/` (icons, kit, doodles, `grain.png`) and the scene WebPs with the `diorama` and `diorama_dark` blocks in `assets/scenes/scenes.json`. The owner accepts these binaries. Wiring the scenes into the app is a later pull request. |
| Mug route | The mug detail uses a Hero pop-out from the shelf. Every other route keeps the page turn. This amends Q29 of `2026-12-08-owner-decisions.md`. |
| Parallax | Scroll parallax on the scene layers, driven by the user's scroll and off under Reduced motion. No tilt. This replaces "No parallax in v1" in `style-guide.md` section 2. |

## The pop-up book redesign (night of 2026-12-09)

The owner accepted option A of each decision in the pop-up book plan. Each screen becomes one page of an open pop-up
book. The build is split into packages A (book kit), B1 (scene edges), B2 (kit pieces), C (Home), D (Mug detail and
Overview) and E (Settings, sub-pages, dialogs, toasts).

| D | Topic | Decision |
|---|---|---|
| D1 | Book geometry | One right-hand page per screen. The spine is on the left (a gutter of flat bands), the page stack shows at the right and bottom edges, and the scene is a back wall that stands up on the page at a crease. Lists keep the full width. |
| D2 | Navigation | **Superseded 2026-12-19: the bottom bar is a torn paper strip with a sticker disc on the chosen item (owner pick B, see `style-guide.md`, Bottom bar).** The ribbon and the dog-ear stand. Original: Index tabs stick out of the page stack at the bottom edge (Shelf, Not yet owned, Overview). A ribbon bookmark opens Settings. A dog-ear corner is Back on pushed pages. These replace the nav strip and the sticker back and settings buttons. |
| D3 | Motion budget | A page change takes about 580 ms within today's rule: the turn under 300 ms, the pop-up settled within 300 ms after. Taps are never blocked; a second tap jumps the running change to its end. Reduced motion is a 150 ms fade, with no fold, rise, lean or parallax. |
| D4 | Flat shadows | Flat, hard-edged shadow shapes are allowed: painted paths or baked masks, at one fixed ink alpha. Never blur and never `BoxShadow`. This changes the "no shadows" lines in `AGENTS.md` and `style-guide.md`. |
| D5 | Scene binaries | Agents may regenerate the scene strips with a die-cut paper edge and add small shadow masks under `assets/scenes`, by script, within the scene budgets. This is the owner instruction the binaries rule in `AGENTS.md` asks for. |
| D6 | Text on the page | Text is printed flat on calm page paper and never stands up. Cards, notes as text holders and the 45 % scene wash go. |
| D7 | Mugs | Each mug is a die-cut silhouette with a 3 dp white paper margin, standing on a tab in a slot. A photo mug sits on a small white print until a cut-out mask exists. |
| D8 | Critters | A sleepy cat and a bird, our own shapes, pop in on about 1 in 3 page changes, chosen by a seed. Never on the first frame of a cold start. |
