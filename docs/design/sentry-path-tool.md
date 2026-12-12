# Sentry path editing tool

## Problem

A sentry's patrol is authored by hand: add a `Node2D` under `Paths`, put it in a
group named `SentryN`, add `Marker2D` children with `Waypoint2D.gd`, drag each
one by eye, then set the sentry's `path_group_name` to match. Waypoints land
off-grid (`-296, 8` next to `-336, -64`), there is no preview of the route or
its order, and nothing shows whether the route loops.

## Approach

Two small pieces. The data model stays as it is.

1. **`SentryPath`** (`assets/scripts/sentry_path.gd`, `@tool`, `class_name`).
   It replaces the plain `Node2D` that holds the waypoints. The waypoints stay
   `Waypoint2D` `Marker2D` children, so the sentry's group lookup, the
   `action`/`wait_time` fields and the existing level scenes keep working.
   `SentryPath` adds:
   - `mode`: `LOOP` (default, today's behaviour) or `PING_PONG`.
   - `step(index, direction)`: the one place that decides which waypoint is next.
     The sentry calls it instead of hard-coding `% size`.
   - An editor-only preview drawn with `_draw`: the route, direction arrows,
     numbered waypoints, wait times, and the closing leg (loop) or the
     return leg (ping-pong).
   - Grid settings (`tile_size`, `snap_offset`) and a **Snap all waypoints**
     tool button.
2. **`sentry_path_editor`** (`addons/`, `EditorPlugin`). Active whenever a
   `SentryPath` is selected. In the 2D viewport:
   - drag a waypoint to move it (snaps to tile centres; hold Alt for free move);
   - Ctrl+click to add a waypoint, inserted into the nearest leg if the click is
     on one, otherwise appended;
   - right-click a waypoint to delete it.
   Every edit goes through `EditorUndoRedoManager`.

## Why this shape

- **Deep, not wide.** All route semantics (order, loop, ping-pong, snapping)
  live in `SentryPath`. The plugin only turns mouse input into edits.
- **Migration is a node-type change.** Existing `Paths_N` nodes keep their
  group and children. Attaching the script makes them `SentryPath` with
  `LOOP`, so patrol behaviour is unchanged. Coordinates are *not* rewritten on
  migration. Authors opt in with **Snap all waypoints**.
- **Runtime stays decoupled.** `SentryPath` lives outside `addons/`, so
  disabling or excluding the plugin never breaks a level. A plain `Node2D`
  path (as `tests/pin_sentry_detection.gd` builds) still works: the sentry
  falls back to looping.
- **Group lookup is unchanged.** `Sentry.path_group_name` still resolves the
  path by group; replacing that with an `@export var path: SentryPath` is a
  reasonable follow-up but changes every level scene.

## Not doing

- Per-waypoint inspector UI, curves/splines, navigation-mesh pathing.
- Auto-creating the group or assigning `path_group_name` (a config warning
  flags a path that is in no group).
- Facing-direction handles (`facing_direction` is not read by the sentry yet).
