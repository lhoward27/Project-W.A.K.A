extends Node3D

# NOTE: NULL instance error on current rendition

# Preload the decal scene
@onready var bullet_decal = preload("res://Scenes/bullet_decal.tscn")  # Adjust path if needed

# References (set these in the Inspector or via code)
@onready var camera: Camera3D = $".."
@export var ray_length: float = 100.0  # Max distance for hitscan

# Optional: Damage value if hitting enemies
@export var damage: float = 10.0

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("Shoot"):
		shoot()

func shoot() -> void:
	# Get screen center
	var viewport = get_viewport()
	var screen_center = viewport.get_size() / 2
	
	# Create ray query from camera
	var ray_query = PhysicsRayQueryParameters3D.new()
	ray_query.from = camera.global_transform.origin
	ray_query.to = ray_query.from + camera.global_transform.basis.z * -ray_length  # Forward direction
	ray_query.collide_with_areas = false  # Or true if using Area3D
	ray_query.collide_with_bodies = true
	ray_query.collision_mask = 0xFFFFFFFF  # All layers; customize if needed (e.g., exclude player)
	
	# Cast the ray
	var space_state = get_world_3d().direct_space_state
	var hit = space_state.intersect_ray(ray_query)
	
	if hit.is_empty():
		# Handle damage (unchanged)
		
		print("Hit Collider: ", hit.collider)
		print("Hit position: ", hit.position)
		
		if hit.collider.has_method("take_damage"):
			hit.collider.take_damage(damage)
		
		# Instance decal
		var decal_instance = bullet_decal.instantiate()
		if decal_instance == null:
			printerr("Failed to instance decal bro! Check preload path.")
			return
		
		
		# Calculate global position and target for orientation
		var global_pos = hit.position + hit.normal * 0.001  # Offset to avoid z-fighting
		var target_pos = hit.position + hit.normal
		
		# Check for Skeleton3D on the collider (for animated characters)
		var skeleton: Skeleton3D = null
		if hit.collider.has_node("Skeleton3D"):
			skeleton = hit.collider.get_node("Skeleton3D")
		elif hit.collider.has_node("Armature/Skeleton3D"):
			skeleton = hit.collider.get_node("Armature/Skeleton3D")
		
		if skeleton:
			# Attach to closest bone for animation tracking
			print("Found skeleton on ", hit.collider.name, " -> fusing to bone!")
			var closest_bone_idx = find_closest_bone(skeleton, hit.position)
			if closest_bone_idx != -1:
				var attachment = BoneAttachment3D.new()
				attachment.bone_idx = closest_bone_idx
				skeleton.add_child(attachment)
				
				# Add decal to attachment and set global transform (it auto-converts to local)
				attachment.add_child(decal_instance)
				decal_instance.global_position = global_pos
				decal_instance.look_at(target_pos, Vector3.UP)
			else:
				printerr("No valid bones bro - falling back to direct parent!")
				hit.collider.add_child(decal_instance)
				decal_instance.global_position = global_pos
				decal_instance.look_at(target_pos, Vector3.UP)
		else:
			printerr("No skeleton3D found on hit -> parenting directly!")
			# No skeleton: Parent directly to collider for basic movement tracking
			hit.collider.add_child(decal_instance)
			decal_instance.global_position = global_pos
			decal_instance.look_at(target_pos, Vector3.UP)
	   
			# Optional: Auto-remove timer (unchanged, but now parented correctly)
		var timer = Timer.new()
		timer.wait_time = 30.0
		timer.one_shot = true
		timer.timeout.connect(func(): decal_instance.queue_free())
		decal_instance.add_child(timer)
		timer.start()

# Helper function to find closest bone
func find_closest_bone(skeleton: Skeleton3D, world_pos: Vector3) -> int:
	var min_dist = INF
	var closest_idx = -1
	for i in skeleton.get_bone_count():
		# Get bone's global position (bone pose is relative, so multiply by skeleton transform)
		var bone_global_transform = skeleton.global_transform * skeleton.get_bone_global_pose(i)
		var bone_pos = bone_global_transform.origin
		var dist = bone_pos.distance_to(world_pos)
		if dist < min_dist:
			min_dist = dist
			closest_idx = i
	return closest_idx
