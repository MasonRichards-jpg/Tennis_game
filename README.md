# Tennis Prototype (Godot 4.7, GDScript)

An arcade tennis greybox. You aim with the cursor, move with WASD, and make clean contact by positioning yourself well.

## Run it
1. Open Godot → **Import** → pick `project.godot` → **Edit**.
2. Press **F5**. The main scene is `match/match.tscn`.

| Control | Action |
|---|---|
| WASD / arrows | move (relative to the camera) |
| Mouse | aim: the yellow ring is the target on the opponent's court |
| Left click | topspin: fast, dips |
| Right click | slice: slower, floats, more forgiving |
| Shift + left click | lob: high and slow (about 5–6 m apex). Goes over a player at the net or buys time. A bad one lands short. |
| Shift + right click | drop shot: soft with heavy backspin. Always lands near the net (the cursor picks left/right) and dies. Works best from inside the baseline. A bad one floats deeper and sits up. |

**Serving.** Click once to toss, then click again as the ball nears the top of the toss. Unlike groundstrokes, serve quality is pure timing: the label reads PERFECT, EARLY or LATE. Left click is a **flat serve** (about 135 km/h, low margin). Right click is a **slice serve** (about 105 km/h). Its sidespin curves it to your left, so it's safer and makes a good second serve. Aim with the mouse; the aim is kept inside the correct service box. Before the toss you can shuffle along the baseline with A/D. If you never strike, the ball drops and you toss again for free. Normal rules apply: diagonal box, FAULT then second serve, DOUBLE FAULT, and LET if the serve clips the net and lands in. Serves alternate between the deuce and ad sides.

**Charge.** Hold a shot button to charge and release it to swing. Charging changes pace only: the ball still goes to your cursor, just faster. A quick tap gives about 85% pace and a full 0.8 s charge about 130% (for example, 82 vs 119 km/h for the same topspin). The aim ring grows and turns red as you charge. The catch: you move at half speed while charging, and a full-charge mishit sprays about 80% more. Drop shots and serves ignore charge.

Release a little early. Releasing opens a 0.3 s swing window, and the racket connects when the ball is best placed relative to you. How good the contact is depends only on your positioning. The sweet spot is about 0.85 m to your side (forehand or backhand), slightly in front of you, at waist height. Jammed or stretched contact gives less power, less depth, more scatter and a lower net clearance. The bottom of the screen shows how each of your hits rated.

**Reading the ball**
- **Landing ring** (white): marks where the ball will bounce, and shrinks onto the spot as the ball arrives.
- **Trail and height line:** a fading trail shows the ball's speed and arc. A thin line down to its shadow shows how high it is.
- **Sweet-spot discs** at your feet: they light up for the side the ball will pass, showing the contact you'd get if you stayed where you are. Red means out of reach, stretched or jammed; yellow means OK; green means sweet spot.
- **Switching them off:** both are aids. Turn them off with `show_landing_marker` / `show_contact_preview` on the Match node, for example as a "pro mode" later.

**Bot vs bot:** `godot --path . -- --autoplay`. Add `--headless --fixed-fps 60` to simulate fast and print every point result.

**Tests:** `godot --headless --path . --script res://tests/run_tests.gd`

## Layout
```
core/            pure simulation: no scene nodes, deterministic, unit-tested
  court_dims.gd      ITF dimensions + in/out/side helpers (y up, net at z=0, team 0 on +Z)
  ball_state.gd      position / velocity / spin
  ball_physics.gd    integrator: gravity, drag, Magnus, bounce (spin-dependent), net, predict()
  shot_profile.gd    per-shot data (speed, spin, clearance, error model)
  shot_solver.gd     launch velocity that lands on a target and clears the net
  contact_quality.gd sweet spot -> quality 0..1 and PERFECT/GOOD/STRETCHED/JAMMED
  player_input.gd    one tick of intent: move, aim, swing
entities/        court (procedural greybox), ball, player, characters (models + swings), racket
tools/           bake_racket.py (high-poly racket -> game mesh)
controllers/     player_controller (base), human_controller, bot_controller
match/           match.tscn (main scene), match.gd (tick + point flow),
                 rally_rules.gd (referee), score_keeper.gd + simple_score.gd
camera/ ui/ tests/
```

## Architecture: how later features fit in
- **One tick, fixed order.** `TennisMatch._physics_process` samples every controller, then simulates every player, resolves swings, and finally steps the ball and feeds its events to the referee. Players and the ball have no `_physics_process` of their own.
- **Online play (server-authoritative + prediction).** The pieces are already separated: `PlayerInput` is the network message, `BallPhysics` and player movement are deterministic, and hit randomness comes from the match-owned `rng`. Still to build: a `RemoteController` that feeds received inputs, state snapshots of `BallState` plus player positions, and a client that re-simulates from the last server snapshot.
- **Serve.** `RallyRules` has SERVE → SERVE_FLIGHT → IN_PLAY phases, with REPLAY for faults and lets. `ScoreKeeper.serve_side()` picks deuce or ad, so full scoring just has to answer it. Sidespin is a vertical spin component, and `ShotSolver` re-aims to cancel the curve. A kick serve would be another `ShotProfile`.
- **More shot types** (e.g. a smash or a kick serve): add a `PlayerInput.Swing` value, a `ShotProfile` and an input. Lobs and drop shots were added exactly this way.
- **Full tennis scoring.** Write a `ScoreKeeper` subclass (points/games/sets/tiebreak, `server()`, change of ends). `match.gd` only uses that interface.
- **Doubles (2v2).** Set `players_per_team = 2` on the Match node. Spawning, the doubles alleys and aiming already handle it. Still to build: serve/receive rotation and teammate coordination in the bot (who takes which ball).
- **Effects and lighting.** `effects/hit_effects.gd` handles sparks and a flash on hits (tinted by `ShotProfile.color`), a shockwave on PERFECT contact, dust and a ring on bounces, and synthesized "pock", bounce and net sounds. Swap in recorded samples in its `_ready()`. `MatchCamera.kick()` adds a screen shake and zoom punch, scaled by charge. Lighting lives in `match.tscn`: AgX tonemapping, SSAO, glow (which makes the effects bloom), light fog, and a warm low sun with soft shadows.
- **Art.** Characters are in place (see "Characters & animation" below). The court and ball are still greybox: replace the meshes in `court.tscn` and `ball.tscn`.

## Characters & animation
- **Assets** live in `assets/`. Characters and hair come from Quaternius Universal Base Characters. Idle and run come from the Quaternius Universal Animation Library. Strafe left, strafe right and run backward come from Mixamo.
- **Retargeting.** Every skeleton is mapped to Godot's humanoid profile on import. The two BoneMaps are in `assets/retarget/`: `ue_mannequin_bone_map.tres` for Quaternius, `mixamo_bone_map.tres` for Mixamo. Each skeleton becomes `%GeneralSkeleton` with standard bone names, so clips from either source play on either character.
- **Adding a Mixamo clip:** download it "Without Skin". In its Import dock, choose *Import As: Animation Library*. Under Skeleton3D set Bone Map = `mixamo_bone_map.tres`, and set Import Script = `assets/retarget/mixamo_in_place.gd`. That script strips the hips' horizontal travel, because the delivered "strafe" and "backward" clips did travel. Finally, add the library to the AnimationPlayer in `entities/characters/character_model.tscn`.
- **`entities/characters/character_model.tscn`:** the AnimationTree is BlendSpace2D `locomotion` → TimeScale `speed` → output. Blend x is strafe (−1 left, +1 right), blend y is forward/back relative to the net. Velocity drives it each tick, and playback speeds up with running speed.
- **Variants:** `player_male.tscn` (parted hair) and `bot_female.tscn` (buns) pick body + hair. `TennisMatch.TEAM_MODELS` decides who gets which.
- **Visual only.** Gameplay never reads the model. Hit range and position still come from the same numbers as before. Set `show_debug_capsule` on the player to see the old capsule.
- **Swings (placeholders, keyframed in code):** `swing_animations.gd` describes each key pose with shoulder turn, lean and arm directions. It builds the clips for each skeleton from its rest pose: forehand, backhand, and their slice variants, each with a `_prep` part (backswing, held when the swing window opens) and a `_strike` part (contact and follow-through when the ball is hit), plus `serve_prep` and `serve_strike`. `CharacterModel` adds a OneShot `swing` after `speed`. It is filtered to the upper body, so the legs keep running. To use real clips, add a `swing` library with the same clip names to the AnimationPlayer and drop the `build()` call.
- **Racket:** `entities/racket/racket.tscn` sits in a BoneAttachment3D on RightHand. Its convention: butt of the handle at the origin, racket along +Y, string face +Z, in meters. Swap the mesh inside that scene to change rackets. The mesh was baked from the high-poly source with `python tools/bake_racket.py <source.obj> entities/racket/racket_mesh.obj`, which reorients it, simplifies it to about 14k triangles and rebuilds the strings. The 108 MB source is in `assets/_source/`, which Godot ignores (`.gdignore`) and git ignores, because it's over GitHub's 100 MB file limit.

## Tuning
Most feel values are `@export`s or constants at the top of their script:
- **Ball physics:** `ball_physics.gd` (drag, Magnus strength, bounce grip, spin kick)
- **Shots:** `shot_profile.gd` (speed, spin, error per shot)
- **Sweet spot:** `contact_quality.gd`
- **Movement:** `player.gd`
- **Bot difficulty:** `bot_controller.gd`
- **Framing:** `match_camera.gd`

With the current values, bot-vs-bot rallies average about 13 shots.
