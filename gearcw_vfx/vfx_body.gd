class_name GearBody
extends Node
## Optional. Add as a child of a character to say which parts are flesh and what
## colour it bleeds. Cuts draw blood only on the body; clothing and armour show
## a plain cut. Without this node the whole model counts as body.
## Punctures bleed wherever they land.

@export var blood_color := Color("46e614")
## Colours of the skin in the model's texture (or material), for models that are
## one mesh. Pick them with the colour picker. Empty means do not filter by colour.
@export var skin_colors: Array[Color] = []
## Meshes that are body, for models with separate clothing meshes. Empty means all.
@export var body_meshes: Array[MeshInstance3D] = []
## How close a texture colour must be to a skin colour.
@export_range(0.0, 0.5) var tolerance := 0.08
