class_name CustomerPose
extends RefCounted
## The pose of one customer member, as three typed fields (M1-10 design §8).
## The character sources hand these to the view; [class
## CustomerCharacterSource.pose_for] builds them from the group and the member
## state, so the rules can be tested without a world.

## The activity of the bean (a [member CharacterSnapshot.activity] value).
var activity: StringName = CharacterSnapshot.IDLE
## The bubble over the bean (a [member CharacterSnapshot.bubble] value).
var bubble: StringName = CharacterSnapshot.BUBBLE_NONE
## The item the bubble shows (a dish id, or empty).
var bubble_item: StringName = &""


## The pose [param p_activity] with [param p_bubble] and [param p_item].
func _init(p_activity: StringName = CharacterSnapshot.IDLE,
		p_bubble: StringName = CharacterSnapshot.BUBBLE_NONE,
		p_item: StringName = &"") -> void:
	activity = p_activity
	bubble = p_bubble
	bubble_item = p_item
