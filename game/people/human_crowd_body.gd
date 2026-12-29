class_name HumanCrowdBody
extends Resource
## One body baked for the crowd by art/people_motion/bake_crowd.gd.
@export var id: String
@export var mesh: ArrayMesh
@export var poses: Image                       ## three pixels a bone, one row a frame
@export var clips: PackedVector4Array          ## first row, frames, loops; in the order of HumanCrowd.CLIPS
