# Aura + Ability 0.28 — интеграция в Unified PROJECT N LAB

## Статус и границы

- Новая ветка: integration/aura-028-unified.
- База: принятый Native + Unified кандидат 255787e.
- Исходный Aura track: aura-vfx-027; его авторские профили, VFX roles, Impact Landing и Native Aura presentation перенесены в единый LAB.
- Предыдущая ветка integration/unified-native-pixelfx не переписывается.
- main, local/project-n-lab и репозиторий Project-N не изменяются.
- До завершения CI и пользовательской приёмки этот branch — integration candidate, а не production release.

## Seven authored abilities

| ID | Название | Контактная модель |
|---|---|---|
| energy_bolt | Charged Ember Bolt | Заряженный летящий снаряд |
| energy_blade | Crescent Rift | Sweep/blade срез |
| impact_dash | Impact Rush | Рывок с ограниченным root motion |
| electric_breakthrough | Electric Breakthrough | Контактная атака с root motion |
| beam_lance | Solar Beam Lance | Временной сегмент/луч |
| vortex_orb | Vortex Comet | Дуговой снаряд |
| ground_breaker | Faultline Breaker | Наземная волна |

Единый источник authored ability data — godot/lab/ability_study_001/profiles.gd. ACTIONS задаёт стабильный порядок выбора; NAMES — display labels. signature() хеширует authored DATA, а не платформозависимый результат float/IK clip compilation.

## Runtime architecture

~~~text
Launcher Z
  -> unified_010/ability_entry.tscn
    -> unified_010/scene.gd
      -> SpatialWorld
        -> UnifiedWorld
          -> Combat009.World
            -> existing Hybrid/Combat resolver

UnifiedWorld.casts + authoritative entities/contacts
  -> UnifiedView
    -> CharacterBridge / CharacterView (actual cast socket + pose)
    -> AuraPresentation.Presenter (ability VFX + Impact Landing)
    -> Native PixelFX Painter / Batch / C++ light compositor
    -> StageFX (does not duplicate ability/fist presentation)
~~~

### Combat authority

- Combat009.World compiles the seven profiles into the existing clip/bank contract and advances ability entities at the authoritative fixed tick.
- Contact shapes are explicit: hand/blade sweeps, projectile segments, beam segments and ground-wave travel. Contact events retain attacker/target, unique entity/event IDs, tick, point, geometric normal and classification (hit/block/parry/miss).
- impact_dash and electric_breakthrough use bounded root-motion budgets. Travel is recorded separately from authored presentation and survives save/restore.
- UnifiedWorld owns the cast lifecycle for the existing Unified scene, locks cast geometry on contact and retracts it over a fixed number of ticks. Its existing avatar-fist/knockdown resolver remains authoritative.
- Heavy ability contacts apply the profile's push/launch to the simulation actor. Impact Landing is a presentation reaction; it cannot change the combat result or actor authority.
- Ability profiles, entities, casts, movement budgets, contact history and serial counters are included in versioned world snapshots. The content signature covers authored DATA only.

### Character and presentation

- CharacterBridge.combat() receives the same world pose and actual cast anchor; the hand socket follows the current ability cast rather than a second synthetic strike marker.
- CharacterView.begin_world() accepts pose overrides. The existing rig and body renderer apply Impact Landing to the real fighter frame.
- AuraPresentation.Presenter consumes resolved contact events and detached/live ability entities. It produces charge/cast/trail/hit roles and Impact Landing reactions.
- Unified Combat continues to own avatar-fist knockdown. Presenter does not start a second fist-body reaction in Unified; standalone Aura worlds retain their own fist reaction behavior.
- The seven ability IDs use Composer impacts in both Unified entries. The Z entry also routes avatar-fist impacts to Composer, while the regular Combat entry retains the accepted Native hand and Original StageFX fist presentation. StageFX filters the attacks owned by Composer; the legacy generic impact ink does not duplicate those contacts.
- The VFX Workshop uses the existing Composer/Stage. The preset and binding role bank exposes the Aura and 14 ability roles; Catalog includes seven built-in ability profiles.

### Native compositor

PixelFXRaster.add_light_scaled(frame, light, width, height, scale) adds the separate Native light buffer to the RGBA frame using the same integer channel/saturation rules as the GDScript scalar fallback. It is used only for presentation. The integrated test asks the Presenter to run both paths on the same frame and compare the resulting bytes exactly; the scalar verification pass is limited to one test frame.

## User entry and controls

Launcher key Z opens Aura + Ability 0.28 in the same Unified scene. In the entry scene:

| Input | Action |
|---|---|
| M | Toggle manual ability mode |
| 1–7 | Select P1 ability |
| Shift+1–7 | Select P2 ability |
| Space / Enter | Cast selected ability |
| G / Down | Guard |
| W / Up | Jump |
| V | Toggle ability VFX |
| B | Toggle Impact Landing body presentation |
| R | Reset the current scenario |
| - / = | Change starting distance |
| Esc | Return to the main LAB launcher |

The ability entry starts with both fighters available for manual control; it does not create a second simulation or an alternate combat preview renderer.

## Determinism and rollback

- World save contains the authored profile signature and ability state. A changed authored DATA table invalidates an old world snapshot.
- Presenter save contains VFX bank/profile signatures, active events, tracks, cast state, Impact Landing animator snapshots and tick cursors.
- UnifiedView presentation save version 5 also captures the camera, render dimensions and acceleration-signal history required to replay the same image after restore.
- Native/Scalar light composition is checked byte-for-byte on the same input frame.
- The integrated replay test snapshots at tick 90, restores both world and presentation state, replays the tail in a fresh scene state and compares every subsequent world snapshot and rendered image hash.
- VFX, camera and pose presentation never feed back into collision, damage, movement or action selection.

## Verification

Primary integrated test:

~~~powershell
workspace.cmd test unified-native-pixelfx unified_aura_028
~~~

Media pipeline:

~~~powershell
python tools/unified_aura_028_media.py --input <test-output-folder>
~~~

The test covers seven hit scenarios, projectile arc, blade/beam activity, both root-motion abilities, grounded wave travel, block, miss, simultaneous Electric Breakthrough trade, unique contact identities, opposing contact normals, independent launch/landing/slide and Impact Landing DOWN/RECOVER phases. It also checks VFX role/preset/catalog coverage, Native light-compositor parity, per-frame p95 budget, world replay and pixel replay.

The CI workflow .github/workflows/unified-aura-028.yml builds the locked Original runtime and Native C++ extension, imports Godot 4.4.1, runs the integrated test and creates decode-verified 60 FPS MP4s, 30 FPS GIF previews and a contact sheet. The existing Aura/Unified, Native Core and C++ workflows are also enabled for this branch.

Do not claim success until the exact branch SHA has completed all relevant CI jobs and its captures have been inspected. A p95 threshold in a headless hosted runner is a regression gate, not proof of target-device 60 FPS.

### Local continuation checkpoint — 2026-11-29

The interrupted integration was preserved in `artifacts/aura028-resume-backup-20261129-182412` before repairs. Local Windows/Godot 4.4.1 evidence (worktree based on 255787e; run directories contain revision metadata):

- Native + Original build: `artifacts/build-255787e-20261129T152427443946Z` — PASS.
- Unified Combat and independent process replay: `test-255787e-20261129T153822013508Z`, `test-255787e-20261129T153852179350Z` — PASS before presentation routing correction.
- Character VFX / Original regression: `test-255787e-20261129T154517210298Z` — PASS after preserving legacy fist rendering in regular Combat.
- Graphical launcher: `test-255787e-20261129T154558048369Z` — PASS.
- Final integrated run: `test-255787e-20261129T154631729486Z` — exit 1, exactly one failed assertion (16.667 ms p95 budget). Seven ability hits, block, miss, simultaneous trade, independent heavy reactions, Energy Bolt state/pixel replay and one-frame native/scalar byte parity all passed. All eight capture scenarios wrote 180 frames each.
- Final integrated p95 across scenarios: 71.097–92.667 ms; maximum simulation p95 5.323 ms, render p95 89.972 ms, maximum observed frame 122.631 ms. The ordinary Character VFX presentation also exceeds budget on this machine. No performance threshold was relaxed.

Status: functional local integration candidate, not a 60 FPS-qualified or production release. Remote CI on the published commit and user artistic acceptance remain separate gates. The local machine has ffmpeg but not ffprobe; local media decoding can use ffmpeg frame counts and presentation timestamps, while CI installs both tools.

### Performance candidate f1a2b80 — 29.11.2026

- Native SpatialLoft: isolated RGBA/depth/sample parity 52/52, crop reconstruction 16/16; enabled only for Character VFX.
- Windows graphical Character VFX PASS (test-a3db885-20261129T175956766754Z), five exact PNGs; Aura 1440/1440 exact PNGs (test-a3db885-20261129T180048131565Z). Worst integrated p95 92.667 → 49.045 ms, performance gate FAIL.
- Correction: only Energy Bolt replay was executed by the original integrated harness; other scenarios had a default true result. Do not treat all ten flags as proof of replay. Native/scalar compositor parity was tested on one frame.
- Remote a3db885: Native core and Optional C++ PASS; vertical slice and unified Aura FAIL. No CI for f1a2b80. Historical standalone acceptance retained in [AURA_VFX_028_ACCEPTANCE_RU](AURA_VFX_028_ACCEPTANCE_RU.md).

## Deferred items

- Target-device/full-scene 60 FPS and p99 qualification.
- Artistic review of each ability's silhouette, timing, VFX density and readability in real combat.
- More advanced counter/parry/evade balance and multiplayer/network determinism qualification.
- Persistent user-authored Character profile/rig contract remains a broader Character integration gap.
- Do not add new optimization cycles before the current candidate is built, tested and reviewed.
