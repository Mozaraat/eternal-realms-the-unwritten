# Mortal World Foundation — Phase 1 Audit & Repair

Date: 2026-11-17  
Scope: region definitions, world generation, terrain coordinates, chunk streaming.

## Baseline architecture retained

- `TerrainNoise` remains the shared deterministic terrain/biome/region sampler.
- `ChunkManager` remains the streamed terrain owner; `Chunk` remains the terrain mesh/collision builder.
- `WorldGenerator` remains the scene-level host for `ChunkManager`.
- `WorldRegionSystem` remains the exploration/discovery bridge into saved player and regional-life state.
- The Cultivation World continues to pause Mortal World streaming through the existing `streaming_enabled` interface.
- Existing save keys, world seed (`GameManager.world_seed`), authored settlements/roads, and world coordinates are unchanged.

## Confirmed repair

A new `WorldCoordinates` utility centralises world-to-chunk conversion and chunk-origin calculation. It uses mathematical floor for both X and Z, preserving correct chunk assignment on the negative side of the origin. The chunk manager and chunk setup now call this shared contract instead of maintaining separate formulas.


`Chunk.build_terrain_now()` previously called `_terrain_job()` and then `commit_terrain()`. However, `commit_terrain()` deliberately returns when `_terrain_task < 0`; the synchronous path never creates a worker task ID. Consequently, the nine spawn-ring chunks were sampled but never uploaded as terrain/collision during the synchronous startup path. They would later be picked up by the asynchronous queue, defeating the stated spawn-ground guarantee and potentially leaving the player without immediate ground collision.

The synchronous path now commits its own completed payload. The asynchronous path still waits for its WorkerThreadPool task and commits on the main thread. Both paths share one payload-validation/upload method. An incomplete payload now emits a clear error rather than silently leaving the chunk at stage zero.

`ChunkManager._start_chunk()` now returns an already-loaded valid chunk for a duplicate coordinate, and removes a stale invalid entry before creating a replacement. This protects the coordinate-to-chunk registry from duplicate node creation.

## Coordinate contract

- World horizontal coordinates are X/Z metres.
- Chunk keys are `Vector2i(chunk_x, chunk_z)`.
- `WorldCoordinates` is now the shared conversion contract used by the chunk manager and chunk origin setup.
- Chunk origin is `(chunk_x * Constants.CHUNK_SIZE, 0, chunk_z * Constants.CHUNK_SIZE)`.
- Conversion uses `floori`, which is important for negative world coordinates; truncation toward zero would assign western/northern chunks incorrectly.
- Terrain sampling, region discovery, settlement placement and map sampling continue to use the same world-space X/Z coordinates.

## Known architecture debt carried forward (not destructively changed)

- Region geometry is declared in `TerrainNoise.REGIONS`, while `WorldLifeSimulation.REGIONS` separately repeats region centres, extents, IDs, neighbours and population/resource seeds. These currently need a consistency validator or a shared catalog in a later integration pass; deleting either table now would break consumers and save compatibility.
- `CONTINENTS` and `REGIONS` are currently exposed through copy-returning accessors; the atlas and biome classifier still depend on `TerrainNoise` as the source of geographic geometry.
- Chunk worker jobs correctly keep mesh upload, collision creation and scene-tree operations on the main thread. Any future worker changes must preserve that boundary and the erosion sampling mutex.
- World generation is procedural around authored landmarks. The authored roads, settlement pads, rivers, causeways and bridge must remain aligned to the same terrain heightfield.

## Validation status

- Source-level repair applied and inspected.
- 184 GDScript files and 47 scenes present in this project copy.
- 79 declared `class_name` identifiers checked; no duplicate class names found.
- All 91 literal external-resource paths in `.tscn` scene files resolve.
- A broader literal `res://` scan reported five paths under `captures/`; these are output destinations used by capture/validation tools, not missing runtime dependencies.
- Godot 4.7 executable is not available in this environment, so engine parsing, scene import, collision playback, multiplayer and save migration are **not yet runtime-verified**.
