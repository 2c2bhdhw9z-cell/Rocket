---
name: games
description: Small browser games with a canvas or DOM, touch controls and a steady frame loop. Use when the owner asks for a game.
license: MIT
---
# Games

- Use `requestAnimationFrame` with a fixed time step; keep game state in one plain object.
- Touch first: on-screen buttons or swipe, at least 56 px; also support keyboard for testing.
- Scale the canvas with `devicePixelRatio` so it's sharp on iPhone.
- Keep scores in `localStorage`.
- Put pure rules (collision, scoring) in `src/game/` with Vitest tests, and check with `npm test`.
