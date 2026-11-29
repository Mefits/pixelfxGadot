# Integration guide for AI and game developers
## Select the execution path first
Use original offline clips for noninteractive explosions, impacts, attacks, loops and ambience. Use native components when positions, trajectories, masks or ground contacts must change in real time. The native authored set includes Sword Slash, Blunt Hit, Arcane Beam, Critical Hit, Frost Nova, Small Explosion and Big Explosion; exact Original/Godot budgets and Native backend parity are recorded in `docs/NATIVE.md`. This is not yet a production-optimized full-combat renderer. For a new custom effect, study the closest upstream source; do not replace algorithms with approximate polylines or generic emitters.
## Offline path
Copy godot/addons/pixelfx (and required generated clip directories) into your Godot project. Prepare needed clips in a loading scene before any attacks:
```gdscript
const BANK=preload("res://addons/pixelfx/clip_bank.gd")
const POOL=preload("res://addons/pixelfx/pool.gd")
var bank=BANK.new()
var pool=POOL.new()
func _ready():
    add_child(pool)
    assert(bank.prepare("impact","res://generated/melee_sword-slash/clip.json"))
func impact(at: Vector2):
    pool.play(bank.get_clip("impact"),at,1,2.0)
```
Export other source effects with node tools/export.mjs category/name --name unique-name. For options read upstream meta/options and use --opts JSON. Original colors, light, pivot and time are retained. Keep MIT notices with distribution. Actor-dependent exports may paint stock actor pixels. Do not use them as dynamic character masks.
## Native path
Inspect `native/runtime.gd`, `native/composer.gd` and the effect modules. Painter has separate color/light buffers; native Surface presents both. Runtime uses the original 120 Hz-or-finer update subdivision. Particles, Bits, Lights and seeded RNG are effect-local; the floor callback takes local x and returns floor y, not arbitrary wall collision. Keep effects local in art pixels and scale display independently. Set explicit caps; do not multiply native surfaces for hundreds of entities. Use actual in-game profiling; do not assert FPS based on Linux CI.

### Shared composition API

`Composer` is an adapter over the existing Runtime/Painter/Batch, not a second renderer. The host owns event identity, spawn tick, seed/options, placement, fixed update cadence, lifetime/removal, effect order and rollback reconstruction. Effects own only decorative simulation and drawing.

```gdscript
const COMPOSER=preload("res://addons/pixelfx/native/composer.gd")
const BIG=preload("res://addons/pixelfx/effects/big_explosion.gd")
var composer=COMPOSER.new()
var effects: Array=[]

func spawn_big_explosion(at: Vector2,seed: int) -> void:
    effects.append(composer.create(BIG,{"x":at.x,"y":at.y,"seed":seed}))

func update_effects(fixed_dt: float) -> void:
    for fx in effects:
        fx.update(fixed_dt)
    effects=effects.filter(func(fx): return not fx.done())

func draw_effects(painter,draw_actors: Callable) -> void:
    painter.reset()
    composer.draw(painter,effects,draw_actors)
```

`Composer.draw()` schedules all back passes, flushes, invokes the host actor callback, then schedules front passes. Effects with more complex interleaved depth need an explicit host schedule rather than assuming this three-stage order. Direct Painter operations are separated from pending Batch commands by explicit flush barriers. A host must stop updating and remove an instance after `done()`; Composer does not own a gameplay entity pool or rollback snapshots. Rebuild effects from authoritative event/seed/options/fixed ticks after rollback. Do not put combat hit decisions, damage, collision or character state inside a VFX module.
## Acceptance
Run original rendering tools, compare equal-scale frames on dark and bright backgrounds, inspect motion across the full lifecycle, run strict GDScript/C++ parity and stress tests. Check first cast, repeat, transformed placement, simultaneous instances, capacity drops and actual GL captures. Keep original files immutable and port changes outside original/. Document any intentional visual deviation. A CI draw p95 is not a 60 FPS gameplay claim; include update, buffer conversion, GPU upload/readback and representative multi-instance scene costs before making a frame-budget claim.

## Pure native authored loop example
See godot/lab/ball_lightning.gd for a runnable scene. Instantiate effects/ball_lightning.gd once; select the optional backend with enable_acceleration(); set Painter.place to the requested origin; clear the two buffers, call draw(painter,t), then present the surface. Sample at the original FPS for exact authored timing. Set the surface node position/scale to place the entire effect in the world. A custom trajectory needs its own validated effect, not a claim of original parity.

## Original live compatibility path
See docs/ORIGINAL_RUNTIME.md for the embedded original runtime. It preserves source algorithms and choreography; it is not a replacement for the optimized native path. Check that the complete package includes a tested runtime binary and generated original_bundle.txt.

## Unified Aura + Ability 0.28
The seven authored abilities are now available through the existing Unified Combat scene on the separate integration/aura-028-unified branch. The authoritative world owns ability entities, root-motion budgets, contacts, launch and rollback; CharacterBridge consumes the real cast socket; AuraPresentation consumes resolved events; Native PixelFX renders charge/trail/hit layers. Do not instantiate Aura as a second combat world or infer hits from VFX. The VFX Workshop/catalog exposes the same ability profiles. See docs/AURA_028_UNIFIED_INTEGRATION_RU.md for controls, snapshot contract and exact acceptance gates.
