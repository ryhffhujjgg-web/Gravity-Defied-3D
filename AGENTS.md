# Agent instructions

## Game-development skills
For any game-development task, load the `router` skill first and follow the skill it points to. For a complete game build or a clearly requested multi-pass improvement cycle, use `game-loop` as directed by the router.

## Project safeguards
- Work only on the branch explicitly selected for the task. Do not modify `main` unless the user explicitly requests it.
- This is an existing browser game. Preserve its current HTML/JavaScript architecture and dependencies; do not migrate engines or introduce a framework without explicit approval.
- Before editing, inspect the current implementation and identify the exact files and behavior involved. Preserve unrelated work.
- Do not replace original level/track data with generated or smoothed substitutes. Do not change the visual direction, camera, terrain profile, controls, or game feel unless the user explicitly asks for that specific change.
- Prefer focused, reversible changes. Keep the last known-good version recoverable.
- Verify with the project's available checks and, where possible, launch and play the actual browser build. Clearly distinguish tests that ran from checks that could not be performed.
- Do not claim a build, playtest, or visual result was verified unless it was actually checked.
- Do not publish, deploy, spend money, add paid services, or expose secrets without explicit approval.


## Additional game-development roles and workflows
This project also includes selected specialist definitions and workflow skills from Claude Code Game Studios in `.claude/agents/` and `.claude/skills/`. Use them as supporting role guidance, not as permission to alter the project's design or architecture. For major tasks, coordinate design, implementation, and QA roles, then verify the actual browser build. Do not assume multi-agent execution is available.


## Pixel-art VFX skill
When a task explicitly involves pixel-art visual effects, sprite animations, impact effects, particles, or sprite-sheet export, consult `.claude/skills/pixelfx/SKILL.md` before implementation. This skill is optional and must not be used to impose pixel-art styling on the existing game. Preserve the game's established visual direction unless the user explicitly requests pixel-art effects. Do not copy the full pixelfx library or add runtime dependencies unless needed for the requested task.


## Sprite generation skill
For explicit requests to create or edit character sprites, animation atlases, transparent sprite sheets, motion loops, props, or 2D scene assets, consult `.claude/skills/sprite-gen/SKILL.md` and its bundled reference docs. Use only relevant stages and preserve source identity, frame layout, transparency, and export metadata.

- This is a browser-based motorcycle game. Do not introduce a new art style, replace rider/bike/track art, or alter gameplay assets unless explicitly requested.
- Copying this skill does not install its separate Python CLI, runtime, credentials, or provider integrations. Verify these separately before claiming execution is available.
- Never invoke paid API providers, cloud credits, subscriptions, or paid generation services without explicit approval after showing the cost. Prefer free/local workflows; otherwise explain the limitation.
- aldegad/sprite-gen supplies one skill and no separate agent definitions. Do not claim its agents were installed.


## Three.js game skills
For broad game-development work, start with .claude/skills/threejs-game-director/SKILL.md. It routes to the relevant specialist skills phase-by-phase: gameplay systems, AAA graphics, VFX, UI, debug/profiling, QA/release, and optional 3D/image/audio generation. Load only the specialist skills relevant to the requested task.

- This project currently uses Three.js in a browser, but its existing HTML/JavaScript architecture is authoritative. The imported Vite/TypeScript scaffold is reference material only; never replace the project or migrate it to Vite/TypeScript without explicit approval.
- Preserve the user's original December 25 visual direction and track profiles. The director's quality defaults do not override the user's constraints.
- Use supplied QA helpers only where their prerequisites exist. Do not claim tests ran unless actually executed.
- The 3D, image, and audio provider integrations are optional. No paid API keys, paid generations, cloud credits, or subscriptions may be used without explicit approval after showing the cost. Continue with procedural/local methods where practical.
- The source repository provides ten skills with agent metadata (agents/openai.yaml), not ten independently running AI agents. Delegate only if the host actually supports it.
