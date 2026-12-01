# Movement gym

Run `godot --path . res://tools/gym/movement_gym.tscn` with Godot 4.7.2 to
play the current level with floating touch controls and tuning sliders. Drag on
the left to move; scroll the panel on the right. NPC speed is a multiplier of
each sentry's configured walk and run speeds. Reset restores the values loaded
from the game scenes and input map. Changes last only for this run.

To build a standalone Web export, run `tools/gym/export-web.sh`. It exports to
`build/gym`; pass a directory as the first argument to choose another location.
Set `GODOT_BIN` if Godot is installed elsewhere. This uses a temporary project
copy so the game's main scene is not changed. The Web export templates and
`rsync` are required.

The gym loads the actual main level, player mover, and floating joystick. Its
initial values come from those instances, including level-specific sentry speed
overrides. It reserves the left part of the screen for the joystick so the
sliders can be operated, and applies tuning only in memory. Actual mobile input,
safe areas, and the fairness of NPC pursuit still need playtesting on a device.
