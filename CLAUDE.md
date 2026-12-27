# Claude Code project guidance

This project uses selected Claude Code Game Studios agent definitions and workflow skills from Donchitos/Claude-Code-Game-Studios.

## How to work
- Read `AGENTS.md` first. Its project safeguards are mandatory.
- For game-development work, consult the `router` skill at `.agents/skills/router/SKILL.md`, then select only the relevant specialist definitions from `.claude/agents/` and workflow skills from `.claude/skills/`.
- Use the producer/technical-director roles for planning and coordination, game-designer/level-designer for gameplay and tracks, gameplay-programmer/lead-programmer for implementation, art-director/technical-artist for visuals, and qa-lead/qa-tester for verification.
- Use `prototype` only when explicitly creating a new prototype. This is an existing browser game, so prefer inspection and incremental work over rebuilding it.
- Treat the imported agent files as role instructions for the current Claude Code session. Do not claim independent parallel agents are running unless the environment actually starts them.

## Project-specific constraints
- This is a browser-based HTML/JavaScript game, not a Unity, Unreal, or Godot project. Do not run engine setup or migrate engines.
- Preserve the original December 25 prototype visual direction and the original track data. Do not smooth, regenerate, or replace track profiles.
- Do not apply visual, camera, physics, control, or level changes unless they are part of the user's explicit task.
- Keep work on the branch explicitly selected by the user. Do not merge or deploy without approval.


## Pixel-art effects
For requests involving pixel-art VFX, sprite animation, particles, or sprite-sheet export, read `.claude/skills/pixelfx/SKILL.md`. This is a task-specific skill, not a direction to convert the game's existing art style. Keep the current art direction unless the user asks for a pixel-art treatment.


## Sprite generation
For explicit sprite, animation-atlas, transparent-sheet, motion-loop, prop, or 2D scene-asset tasks, read `.claude/skills/sprite-gen/SKILL.md` and the relevant bundled docs. This skill does not change the game's art direction by default.

The sprite-gen Python CLI and provider integrations are not installed merely by copying this skill. Verify the runtime before attempting execution. Do not use paid API providers, cloud credits, or subscriptions without explicit user approval after stating the cost. The source repository contains no separate agent definitions, so do not claim sprite-gen agents were installed.
