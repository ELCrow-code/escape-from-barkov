# Escape from Barkov 🐶🔫

*A silly Escape from Tarkov demake for [PICO-8](https://www.lexaloffle.com/pico-8.php).*

You're a good boy with a gun. Drop into the district, loot crates and scav cats,
eat your dog treats, and reach an extract before the timer runs out. Die, and
you lose everything in your backpack. Extract, and it's all yours.

![Escape from Barkov gameplay](screenshots/combat.png)

## Play in your browser

**[Play it here](https://ELCrow-code.github.io/escape-from-barkov/)** (GitHub Pages; see below)

Or download `docs/index.html` + `docs/barkov.js`, put them in the same folder,
and open `index.html` in any browser.

## Run it in PICO-8

1. Copy `barkov.p8` (or the cart image `barkov.p8.png`) into your PICO-8 carts
   folder. Type `folder` in PICO-8 to open it.
2. In PICO-8 type `load barkov` and then `run`.
3. Press `Esc` to look at the code, sprites, map and sounds.

## Controls

| Action | Gamepad / keyboard | Mouse + keyboard (desktop PICO-8) |
|---|---|---|
| Move | Arrows | WASD (or arrows) |
| Fire (aim locks while held) | hold **X** | left click (mouse aims) |
| Loot crate / reload | tap **O** (Z) | E loot, R reload |
| Sprint | hold **O** while moving | Shift |
| Eat | hold **O** standing still (~0.7 s) | T treat, F dog food, H auto |
| Pause menu (eat items) | Enter / P | Enter / P |

Press X to switch from mouse aim back to pad aim.

## How a run works

- **The Doghouse** (your hideout): pick or buy a gun, buy dog treats and dog food,
  sell your valuables for roubles.
- **Raid**: 10 minutes. Extracts open after 1 minute. Stand on a green extract
  tile for 3 seconds to escape.
- **Scav cats** meow when they spot you, chase you, shoot back and drop loot.
- **Backpack**: 10 slots, 20 kg. Loot only reaches your stash if you extract.
- Valuables: roubles, bitcoin, GPUs and the legendary **golden bone**.
- Your stash is saved between sessions.

## Files

| Path | What it is |
|---|---|
| `barkov.p8` | the game cart (code, sprites, map, sounds) |
| `barkov.p8.png` | the same cart as a shareable PNG image |
| `docs/index.html`, `docs/barkov.js` | web version (served by GitHub Pages) |
| `docs/DEV_NOTES.txt` | full dev notes: tuning, sprite map, how the code is organised, PICO-8 Lua cheat sheet |
| `screenshots/` | screenshots |

## Hosting on GitHub Pages

In the repo on GitHub go to **Settings → Pages**, choose *Deploy from a branch*,
then pick branch `main` and folder `/docs`. The game will be at
`https://<your-name>.github.io/<repo-name>/`.

## Credits

Made by **Dominic Gil (ElCrow)**. Built with PICO-8 by Lexaloffle.
Inspired by *Escape from Tarkov* (Battlestate Games). This is a fan parody and
isn't affiliated with them. No cats were harmed. They're just scavs.

Built by ElCrow (Dominic Gil) with AI assistance.

See `LICENSE` for terms. The official PICO-8 HTML/JS export in `docs/` is redistributed under Lexaloffle's exported-cartridge terms.
