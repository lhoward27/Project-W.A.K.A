extends CharacterBody3D
# Player nodes
@onready var neck: Node3D = $Neck
@onready var head: Node3D = $Neck/Head
@onready var standing_cs: CollisionShape3D = $Standing_CS
@onready var crouching_cs: CollisionShape3D = $Crouching_CS
@onready var ray_cast_3d: RayCast3D = $RayCast3D # Used to check for ceiling when uncrouching
@onready var camera_3d: Camera3D = $Neck/Head/Eyes/Camera3D
@onready var eyes: Node3D = $Neck/Head/Eyes
@onready var player_animation: AnimationTree = $AnimationTree
@onready var animation_state_machine = player_animation["parameters/AnimationNodeStateMachine/playback"]
@onready var player_synchronizer: MultiplayerSynchronizer = $PlayerSynchronizer
@onready var ik_target: Node3D = $IK_Target
@onready var skeleton: Skeleton3D = $PlayerModel/Armature/Skeleton3D
@onready var body_mesh: MeshInstance3D = skeleton.get_node("body")
@onready var head_mesh: MeshInstance3D = skeleton.get_node("head")
@onready var right_arm_ik: SkeletonIK3D = skeleton.get_node("RightArm_IK")
@onready var items: Node3D = skeleton.get_node("RightHandAttachment/Items")
@onready var flashlight_ref: Node3D = skeleton.get_node("RightHandAttachment/Flashlight")
@onready var pistol_ref: Node3D =  skeleton.get_node("RightHandAttachment/Pistol")
@onready var item_checker: RayCast3D = $Neck/Head/Eyes/RayCast3D

# 2D Nodes
@onready var pause_menu: Control = $PauseMenu
@onready var player_hud: Control = $PlayerHUD
@onready var item_1_highlight_hud: ColorRect = player_hud.get_node("Item1HUD/Item1HighlightHUD")
@onready var item_2_highlight_hud: ColorRect = player_hud.get_node("Item2HUD/Item2HighlightHUD")
@onready var item_3_highlight_hud: ColorRect = player_hud.get_node("Item3HUD/Item3HighlightHUD")
@onready var equip_hud: ColorRect = $PlayerHUD/EquipHUD


class PistolItem:
	var icon = "PistolTextureHUD"
	var node: Node3D

class FlashlightItem:
	var icon = "FlashlightTextureHUD"
	var node: Node3D
	var light: SpotLight3D
	var light_bulb: MeshInstance3D

@onready var flashlight = FlashlightItem.new()
@onready var pistol = PistolItem.new()

@onready var highlight_huds = [
		item_1_highlight_hud,
		item_2_highlight_hud,
		item_3_highlight_hud
		]

var player_materials = [
preload("uid://van6okct3p66"),  #blue player material
preload("uid://fwb3q3xqa28w"),  #red player material
preload("uid://cmex25x32muqy"), #green head material
preload("uid://cc1v0vsokxj40"), #light blue head material
preload("uid://b4cpqxwmwox0a"), #orange head material
preload("uid://cqgryetal08l"),  #yellow head material
preload("uid://fwb3q3xqa28w")   #red player material
]

var flashlight_scene = preload("res://Scenes/flashlight_item.tscn")
var pistol_scene = preload("res://Scenes/pistol_item.tscn")

var item_scenes = {
	"Pistol": pistol_scene,
	"Flashlight": flashlight_scene
}

# Speed Vars
var current_speed = 5.0
@export var walking_speed = 5.0
@export var sprinting_speed = 8.0
@export var crouching_speed = 3.0
@export var mouse_sens = 0.4
var lerp_speed = 25
var crouch_lerp_speed = 8
var free_look_lerp_speed = 10
var slide_free_look_lerp_speed = 10
var head_bobbing_lerp_speed = 10

# Movement Vars
const jump_velocity = 6.5
var direction = Vector3()
var crouching_depth = -0.5
var crouchind_forward_depth = -0.3
var free_look_tilt_amount = 10

#States
var walking = false
var sprinting = false
var crouching = false
var free_looking = false
var sliding = false

#Slide vars
var slide_timer = 0.0
var slide_timer_max = 1.0
var slide_vector = Vector2.ZERO
var slide_speed = 10

# Headbobbing Vars
const head_bobbing_sprinting_speed = 22.0
const head_bobbing_walking_speed = 14.0
const head_bobbing_crouching_speed = 10.0

const head_bobbing_sprinting_intensity = 0.1
const head_bobbing_walking_intensity = 0.05
const head_bobbing_crouching_intensity = 0.05

var head_bobbing_vector = Vector2.ZERO
var head_bobbing_index = 0.0
var head_bobbing_current_intensity = 0.0

# Gravity Vars
var gravity = 20
var fall_gravity = 30
var is_rising = false

# Arm aiming vars
@export var arm_reach_distance: float = .4
var is_ik_initialized = false
var shoulder_bone_id
var ik_update_counter = 0
const IK_UPDATE_INTERVAL = 2

var is_paused = false

@export var player_id := 1:
	set(id):
		player_id = id

@export var role_properties: Dictionary:
	set(role):
		role_properties = role

@export var player_health: int:
	set(health):
		player_health = health
		if health == 0:
			rpc("_sync_material_change", 1)

@export var material_index: int = 0:
	set(value):
		if material_index == value:
			return
		material_index = value
		if is_node_ready():
			if value <= 1:
				_apply_material_change(body_mesh)
			else:
				_apply_material_change(head_mesh)

#var flashlight: Node3D
#var pistol: Node3D
var items_equipped = []
#var item_properties = {}

const max_equipment = 3
var equipment_slots: Dictionary
var equipment_slot_keys: Array
var equipment_slot_properties: Dictionary = {
	"Item": null,
	"Highlight": null,
	"Display": null
}
# Tracks the previously active item slot index to hide its highlight on switch
var last_item_index = 0
# Active item slot index; setter handles visibility toggling and HUD highlight updates
var equipped_item_index: int = 0:
	set(index):
		prints("index", index, "last", last_item_index)
		var item_node
		equipped_item_index = index
		
		# Hide the previously equipped item and remove its HUD highlight
		if equipment_slots[equipment_slot_keys.get(last_item_index)]["Item"] != null:
			item_node = items.get_node_or_null(NodePath(equipment_slots[equipment_slot_keys.get(last_item_index)]["Item"].name)).name
			_sync_item_change.rpc(item_node, false, last_item_index)
		equipment_slots[equipment_slot_keys.get(last_item_index)]["Highlight"].visible = false
		#if item_node != null:
		#	_sync_item_change.rpc(item_node, false, last_item_index)
		# Show the newly selected item and activate its HUD highlight
		if equipment_slots[equipment_slot_keys.get(index)]["Item"] != null:
			item_node = items.get_node_or_null(NodePath(equipment_slots[equipment_slot_keys.get(index)]["Item"].name)).name
			_sync_item_change.rpc(item_node, true, index)
		equipment_slots[equipment_slot_keys.get(index)]["Highlight"].visible = true
		#if item_node != null:
		#	_sync_item_change.rpc(item_node, true, index)
		last_item_index = index
		

func _ready() -> void:
	pause_menu.visible = false
	
	if is_multiplayer_authority():
		player_hud.visible = true
		camera_3d.current = true
		head_mesh.visible = false # Hide own head to prevent clipping into camera
		equip_hud.visible = false
		self.set_collision_mask_value(1, false)
		_set_spawn_location(role_properties["role_group"], role_properties["player_spawn_index"])
	
	# Disable input processing for puppets (other players)
	if not is_multiplayer_authority():
		player_hud.visible = false
		player_synchronizer.synchronized.connect(_update_ik_pose)
		set_process_unhandled_input(false)
	await get_tree().process_frame
	rpc("_sync_material_change", role_properties["body_material"])
	rpc("_sync_material_change", role_properties["head_material"])
	
	for index in range(max_equipment):
		var equipment = equipment_slot_properties.duplicate()
		equipment["Highlight"] = highlight_huds[index]
		equipment_slots["Slot%s" %(index+1)] = equipment
	
	if role_properties.has("item_1"):
		var item_node = item_scenes[role_properties["item_1"]].instantiate().get_node(role_properties["item_1"]).duplicate()
		items.add_child(item_node)
	
	# Initialize IK for arm aiming
	right_arm_ik.start()
	shoulder_bone_id = skeleton.find_bone("shoulder.L.001")
	if shoulder_bone_id != -1:
		is_ik_initialized = true
	else:
		push_warning("IK Bone not found")
	
	

	#print(equipment_slots)
	
func _process(_delta: float) -> void:
	if not multiplayer.has_multiplayer_peer(): return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return
	if is_multiplayer_authority():
		# Update the ik position every other frame
		ik_update_counter += 1
		if ik_update_counter >= IK_UPDATE_INTERVAL:
			ik_update_counter = 0
			_update_ik_pose()
		
		#Checks if raycast is colliding with an item in the world
		#Runs function to equip
		if item_checker.is_colliding():
			equip_hud.visible = true
			if Input.is_action_just_pressed("Equip Item"):
				_item_check(item_checker.get_collider().name)
		else:
			equip_hud.visible = false
	
	


func _physics_process(delta: float) -> void:
	if not multiplayer.has_multiplayer_peer(): return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return
	if not is_multiplayer_authority(): return
	
	var input_dir = Input.get_vector("Left", "Right", "Forward", "Backward")
	
	if velocity.y < 0:
		is_rising = true
	else:
		is_rising = false
		
	if not is_on_floor():
		gravity = 20 if is_rising else fall_gravity
	else:
		gravity = 20
		
	velocity.y -= gravity * delta
	
	# Jump Logic
	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = jump_velocity
		sliding = false # Jumping cancels a slide
	
	
	# Crouch and Slide
	if Input.is_action_pressed("Crouch") || sliding:
		current_speed = crouching_speed
		head.position.y = lerp(head.position.y, crouching_depth, delta * crouch_lerp_speed)
		# Only move head forward if crouching
		if not sliding:
			head.position.z = lerp(head.position.z, crouchind_forward_depth, delta * crouch_lerp_speed)
		standing_cs.disabled = true
		crouching_cs.disabled = false
		
		# Trigger Slide if sprinting
		if sprinting && input_dir != Vector2.ZERO:
			sliding = true
			slide_timer = slide_timer_max
			slide_vector = input_dir
			free_looking = true # Auto-enable freelook during slides
		
		walking = false
		sprinting = false
		crouching = true
		
	# Standing Up (Check for ceiling collision before standing)
	elif !ray_cast_3d.is_colliding():
		standing_cs.disabled = false
		crouching_cs.disabled = true
		head.position.y = lerp(head.position.y, 0.0, delta * lerp_speed)
		head.position.z = lerp(head.position.z, 0.0, delta * lerp_speed)
		if Input.is_action_pressed("Sprint"):
			current_speed = sprinting_speed
			walking = false
			sprinting = true
			crouching = false
		else:
			current_speed = walking_speed
			walking = true
			sprinting = false
			crouching = false
	
	# Free Look Logic
	if Input.is_action_pressed("free_look") || sliding:
		free_looking = true
		if sliding:
			# Tilt camera during slide
			camera_3d.rotation.z = lerp(camera_3d.rotation.z,-deg_to_rad(7.0), delta * slide_free_look_lerp_speed)
		else:
			# Tilt based on neck rotation
			camera_3d.rotation.z = -deg_to_rad(neck.rotation.y * free_look_tilt_amount)
	else:
		free_looking = false
		# Reset rotations when not freelooking
		neck.rotation.y = lerp(neck.rotation.y, 0.0, delta * free_look_lerp_speed)
		camera_3d.rotation.z = lerp(neck.rotation.z, 0.0, delta * free_look_lerp_speed)


	
	# Handle Headbobbing
	if sprinting:
		head_bobbing_current_intensity = head_bobbing_sprinting_intensity
		head_bobbing_index += head_bobbing_sprinting_speed * delta
	elif walking:
		head_bobbing_current_intensity = head_bobbing_walking_intensity
		head_bobbing_index += head_bobbing_walking_speed * delta
	elif crouching:
		head_bobbing_current_intensity = head_bobbing_crouching_intensity
		head_bobbing_index += head_bobbing_crouching_speed * delta
	
	if is_on_floor() && !sliding && input_dir != Vector2.ZERO:
		head_bobbing_vector.y = sin(head_bobbing_index)
		head_bobbing_vector.x = sin(head_bobbing_index/2) + 0.5
		
		eyes.position.y = lerp(eyes.position.y, head_bobbing_vector.y * (head_bobbing_current_intensity/2.0), delta * head_bobbing_lerp_speed)
		eyes.position.x = lerp(eyes.position.x, head_bobbing_vector.x * head_bobbing_current_intensity, delta * head_bobbing_lerp_speed)
	else:
		eyes.position.y = lerp(eyes.position.y, 0.0, delta * head_bobbing_lerp_speed)
		eyes.position.x = lerp(eyes.position.x, 0.0, delta * head_bobbing_lerp_speed)
	
	direction = lerp(direction, (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized(), delta * lerp_speed)
	
	if sliding:
		direction = (transform.basis * Vector3(slide_vector.x, 0, slide_vector.y)).normalized()
	
	if direction:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
		
		if sliding:
			# Slow down as the slide timer runs out
			velocity.x = direction.x * (slide_timer + 0.1) * slide_speed
			velocity.z = direction.z * (slide_timer + 0.1) * slide_speed
	else:
		velocity.x = move_toward(velocity.x, 0, current_speed)
		velocity.z = move_toward(velocity.z, 0, current_speed)
		
	if sliding:
		slide_timer -= delta
		if slide_timer <= 0:
			sliding = false
			free_looking = false
			_sync_player_animation.rpc("Slide End Animation")
		# Manual cancel
		if slide_timer <= slide_timer_max * 0.65 && Input.is_action_just_pressed("Player Controls"):
			sliding = false
			_sync_player_animation.rpc("Slide End Animation")
	# Handle animation
	if not crouching:
		if walking && input_dir != Vector2.ZERO:
			_sync_player_animation.rpc("Walk Animation")
		else:
			_sync_player_animation.rpc("Idle")
		if sprinting && input_dir != Vector2.ZERO:
			_sync_player_animation.rpc("Run Animation")
	elif crouching and not sliding:
		if input_dir != Vector2.ZERO:
			_sync_player_animation.rpc("Crouchwalk Animation")
		else:
			_sync_player_animation.rpc("Crouch Idle")
			
	# Debug to see what animation is playing
	#print(animation_state_machine.get_current_node())
	
	if not is_paused:
		move_and_slide()

func _unhandled_input(event: InputEvent) -> void:
	if not multiplayer.has_multiplayer_peer(): return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return
	if not is_multiplayer_authority(): return
	if is_paused: return
	  
	if event.is_action_pressed("Crouch") && sprinting:
		_sync_player_animation.rpc("Sliding Animation")
	
	if event.is_action_pressed("Crouch") && not sprinting:
		_sync_player_animation.rpc("Crouch Idle")
	if event.is_action_released("Crouch"):
		_sync_player_animation.rpc("Idle")
	
	# Mouse looking logic
	if event is InputEventMouseMotion:
		if free_looking:
			neck.rotate_y(deg_to_rad(-event.relative.x * mouse_sens))
			neck.rotation.y = clamp(neck.rotation.y,deg_to_rad(-120), deg_to_rad(120))
		else:
			# Rotate body for horizontal, head for vertical
			rotate_y(deg_to_rad(-event.relative.x * mouse_sens))
			head.rotate_x(deg_to_rad(-event.relative.y * mouse_sens))
			head.rotation.x = clamp(head.rotation.x,deg_to_rad(-45), deg_to_rad(65))
	
	# Toggle Flashlight
	if event.is_action_pressed("Flashlight") and items.get_children().has(flashlight.node):
		if flashlight.node.visible:
			if flashlight.light_bulb.visible:
				_sync_item_change.rpc(flashlight.light_bulb.name, false, equipped_item_index)
				_sync_item_change.rpc(flashlight.light.name, 0, equipped_item_index)
			else:
				_sync_item_change.rpc(flashlight.light_bulb.name, true, equipped_item_index)
				_sync_item_change.rpc(flashlight.light.name, 1.5, equipped_item_index)
	
	if event.is_action_pressed("Scroll Down"):
		#if items_equipped.size() < 2: return
		if equipped_item_index == equipment_slots.size() - 1:
			equipped_item_index = 0
		else:
			equipped_item_index += 1
	
	if event.is_action_pressed("Scroll Up"):
		#if items_equipped.size() < 2: return
		if equipped_item_index == 0:
			equipped_item_index = equipment_slots.size() - 1
		else:
			equipped_item_index -= 1

	
	if event.is_action_pressed("Equip One"):
		#if items_equipped.size() < 1: return
		equipped_item_index = 0
	
	if event.is_action_pressed("Equip Two"):
		#if items_equipped.size() < 2: return
		equipped_item_index = 1
	
	if event.is_action_pressed("Equip Three"):
		#if items_equipped.size() < 3: return
		equipped_item_index = 2
	
	if event.is_action_pressed("Shoot"):
		_sync_player_animation.rpc("Shoot")
	# Pause Menu
	if event.is_action_pressed("ui_cancel"):
		if is_paused:
			_on_resume_button_pressed()
		else:
			player_hud.visible = false
			is_paused = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			pause_menu.visible = true
			
	#if event.is_action_pressed("Drop Item"):
	#	_drop_item(items_equipped[equipped_item_index])

# Updates the arm IK to point toward where the camera is looking
func _update_ik_pose():
	if not is_ik_initialized:
		return
	var space_state = get_world_3d().direct_space_state
	var cam_transform = camera_3d.global_transform
	
	# Raycast from camera to find looking-at point
	var ray_query = PhysicsRayQueryParameters3D.create(cam_transform.origin, cam_transform.origin + -cam_transform.basis.z * 1000)
	var result = space_state.intersect_ray(ray_query)
	var target_pos: Vector3
	
	if result:
		target_pos = result.position
	else:
		target_pos = cam_transform.origin + -cam_transform.basis.z * 1000
		
	# Calculate arm direction from shoulder to target
	var shoulder_transform: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(shoulder_bone_id)
	var shoulder_pos: Vector3 = shoulder_transform.origin
	var aim_direction = (target_pos - shoulder_pos).normalized()
	var hand_target_pos = shoulder_pos + aim_direction * arm_reach_distance
	
	if not free_looking:
		ik_target.global_transform = Transform3D(cam_transform.basis, hand_target_pos)

func _on_exit_button_pressed() -> void:
	if not is_multiplayer_authority(): return
	else:
		print(multiplayer.get_unique_id())
		if multiplayer.get_unique_id() == 1:
			MultiplayerManager.rpc("_remove_player_request", "quit")
		else:
			get_tree().quit()

func _on_resume_button_pressed() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	pause_menu.visible = false
	player_hud.visible = true
	is_paused = false

func _on_start_screen_button_pressed() -> void:
	player_synchronizer.process_mode = Node.PROCESS_MODE_DISABLED
	MultiplayerManager.rpc("_remove_player_request", "leave")

@rpc("any_peer", "call_local")
func _sync_player_animation(animation: String):
	if animation == "Shoot":
		player_animation["parameters/OneShot/request"] = AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE
		if items.get_children().has(pistol.node):
			pistol.node.get_node("AnimationPlayer").play("Shoot Pistol")
	else:
		animation_state_machine.travel(animation)

@rpc("any_peer","call_local","reliable")
func _sync_material_change(new_index: int):
	material_index = new_index
	if material_index <= 1:
		_apply_material_change(body_mesh)
	else:
		_apply_material_change(head_mesh)

@rpc("any_peer","call_local","reliable")
func _sync_item_change(item, state, slot):
	#print(item)
	if flashlight.node != null && item.to_lower().contains("light"):
		
		
		if item == flashlight.light.name:
			prints(item, state)
			flashlight.light.light_energy = state
		elif item == flashlight.light_bulb.name:
			flashlight.light_bulb.visible = state
		else:
			equipment_slots[equipment_slot_keys.get(slot)]["Item"].visible = state
	else:
		equipment_slots[equipment_slot_keys.get(slot)]["Item"].visible = state

func _apply_material_change(mesh):
	mesh.set_surface_override_material(0, player_materials[material_index])
	
func _set_spawn_location(group: String, index: int):
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var spawn_point_nodes = {
		"survivors": get_tree().current_scene.get_node("Elevator/SpawnPoints"),
		"waka": get_tree().current_scene.get_node("WAKASpawnPoints")
	}
	var spawn_points = {
		"survivors": spawn_point_nodes["survivors"].get_children(),
		"waka": spawn_point_nodes["waka"].get_children()
	}
	var spawn_point_set = spawn_points[group]
	self.global_position = spawn_point_set[index].global_position
	self.set_collision_mask_value(1, true)

func _on_items_child_entered_tree(node: Node) -> void:
	#items_equipped.append(node.name)
	item_1_highlight_hud.visible = true
	
	if node.name == "Flashlight":
		flashlight.node = items.get_node("Flashlight")
		flashlight.light = flashlight.node.get_node("SpotLight3D")
		flashlight.light_bulb = flashlight.node.get_node("SpotLight3D/LightBulb")
		_item_equipped(flashlight, flashlight_ref)
		
		#equipment_slot_properties["Flashlight"] = flashlight
		#equipment_slot_properties["Flashlight Light"] = flashlight.get_node("SpotLight3D")
		#equipment_slot_properties["Light Bulb"] = flashlight.get_node("SpotLight3D/LightBulb")
		#player_hud.get_node("Item%sHUD" % items_equipped.size()).get_node(flashlight.icon).visible = true
		
	elif node.name == "Pistol":
		pistol.node = items.get_node("Pistol")
		#equipment_slot_properties["Slot1"]["Item"] = pistol
		_item_equipped(pistol, pistol_ref)
		#player_hud.get_node("Item%sHUD" % items_equipped.size()).get_node("PistolTextureHUD").visible = true


#Show the first item equipped automatically, hide the next
func _item_equipped(item_class, reference):
	var equipment: Dictionary
	var slot_index = 0
	for slot in equipment_slots:
		slot_index += 1
		if equipment_slots[slot]["Item"] == null:
			equipment = equipment_slots[slot]
			break
	equipment["Item"] = item_class.node
	#equipment["Highlight"] = highlight_huds[(equipment_slots.size()+1)]
	equipment["Display"] = player_hud.get_node("Item%sHUD" % slot_index).get_node(item_class.icon)
	
	if slot_index == 1:
		equipment["Item"].visible = true
	else:
		equipment["Item"].visible = false
	#Matches the transform of the equipped item to a reference
	equipment["Item"].transform = reference.transform
	equipment["Display"].visible = true
	print("%s Equipped" % equipment["Item"].name)
	equipment_slot_keys = equipment_slots.keys()
	#print(equipment_slots)
#Checks the name of the item and if its already equipped, returns
#Otherwise it is added as a child and the world item is freed
func _item_check(item):
		var item_type = item.replace("Item", "").replace("2", "")
		#for node in items.get_children():
		#	if node.name == item_type: return
		if items.get_child_count() == 3: return
		var item_node = item_scenes[item_type].instantiate().get_node(item_type).duplicate()
		items.add_child(item_node)
		get_tree().current_scene.get_node("Items").get_node("%s" %item).queue_free()
	
func _drop_item(item):
	items.get_node("%s" %item).queue_free()
