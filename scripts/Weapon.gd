extends Node3D

@export var sway = 3
@export var create_deformation = false

@onready var viewmodel = get_node("SubViewportContainer/SubViewport/WeaponViewmodel/" + current_weapon)
@onready var initial_position = viewmodel.position
@onready var immobile = get_parent().get_parent().immobile 

var timer = 0
var mouse_accel = Vector3.ZERO

const MOUSE_DELTA = 0.0075

#dictionary of weapons
var weapons = {
	"pistol": {"max_mag": 12, "max_ammo": 144, "mag": 12, "ammo": 60, "damage": 25,
	"rate": 0.2, "initial_position": Vector3(0.235, -0.755, -0.712)},
	
	"smg": {"max_mag": 30, "max_ammo": 240, "mag": 30, "ammo": 30, "damage": 15,
	"rate": 0.1, "initial_position": Vector3(0.25, -0.5, -1)},
	
	"saw": {"max_mag": 999, "max_ammo": 0, "mag": 999, "ammo": 0, "damage": 100,
	"rate": 1.5, "initial_position": Vector3(0, -0.658, -1.529)}
}

@export var current_weapon = "pistol"

var current_weapon_index = 0
var current_weapon_mag = weapons[current_weapon]["mag"]
var current_weapon_ammo = weapons[current_weapon]["ammo"]

#function that recursively finds any meshes inside a scene and sets their layer mask
func set_all_meshes_layer_mask(node, value, boolean):
	for n in node.get_children():
		if n.get_child_count() > 0:
			set_all_meshes_layer_mask(n, value, boolean)
		if n is MeshInstance3D:
			n.set_layer_mask_value(value, boolean)
			
func _input(event):
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and is_multiplayer_authority() and !immobile:
		mouse_accel.x = -event.relative.x * MOUSE_DELTA
		mouse_accel.y = -event.relative.y * MOUSE_DELTA
	
	#weapon switching logic
	if event is InputEventMouseButton and event.is_pressed() and is_multiplayer_authority() and !immobile:
		viewmodel.hide()
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			current_weapon_index += 1
			current_weapon_index = clamp(current_weapon_index, 0, weapons.size()-1)
			
			current_weapon = weapons.keys()[current_weapon_index]
			
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			current_weapon_index -= 1
			current_weapon_index = clamp(current_weapon_index, 0, weapons.size()-1)
			
			current_weapon = weapons.keys()[current_weapon_index]
			
		#update our variables
		viewmodel = get_node("SubViewportContainer/SubViewport/WeaponViewmodel/" + current_weapon)
		viewmodel.show()
		#initial_position = viewmodel.position
		
		current_weapon_mag = weapons[current_weapon]["mag"]
		current_weapon_ammo = weapons[current_weapon]["ammo"]


# Called when the node enters the scene tree for the first time.
func _ready():
	
	#if not our player remove viewmodels
	if !is_multiplayer_authority():
		$SubViewportContainer.queue_free()
	else:
		for x in $SubViewportContainer/SubViewport/WeaponViewmodel.get_children():
			#turn off seeing layer 1 (the world geometry layer) and turn on layer 2 (the viewmodel layer)
			set_all_meshes_layer_mask(x, 1, false)
			set_all_meshes_layer_mask(x, 2, true)
			#connect the animation players of the viewmodel models with animation finished so that
			#reloading works
			x.get_node("AnimationPlayer").connect("animation_finished", _on_animation_finished)

#creates the decals for bullet holes
func create_bullet_decal(object, decal_position, time):
	var decal = Decal.new()
	decal.size = Vector3(0.2, 0.2, 0.2)
	
	decal.texture_albedo = load("res://textures/editor/dotted.png")
	decal.modulate = Color(0.2, 0.2, 0.2)
	
	object.add_child(decal)
	decal.global_position = decal_position
	
	#create timer based on time argument
	await get_tree().create_timer(time).timeout
	decal.queue_free()
	
func create_bullet_particle(object, particle_position, particle_normal, color, time):
	var particle = load("res://scenes/impact_particle.tscn").instantiate()
	
	object.add_child(particle)
	particle.draw_pass_1.material.albedo_color = color
	particle.emitting = true
	
	particle.global_position = particle_position
	particle.global_rotation = particle_normal
	
	await get_tree().create_timer(time).timeout
	particle.queue_free()
	
		
func shoot_weapon(collision):
	
	#remove one bullet from mag
	if weapons[current_weapon]["mag"] > 0:
		weapons[current_weapon]["mag"] -= 1
		
		#stop the animation first so we can play it again
		viewmodel.get_node("AnimationPlayer").stop()
		viewmodel.get_node("AnimationPlayer").play("fire")
		
		if current_weapon == "saw":
			$SawSound.play()
			$FireParticle.emitting = true
			get_parent().get_parent().velocity += global_transform.basis.z * 10
		else:
			$WeaponSound.play()
			$FireParticle.emitting = true
		
		timer = weapons[current_weapon]["rate"]
		
		#camera rotation with the recoil
		get_parent().rotation_degrees.x += randf_range(0.25, weapons[current_weapon]["damage"] * 0.01)
		get_parent().rotation_degrees.y += randf_range(-0.5, 0.5)
		
		if collision is RigidBody3D:
			#set apply_impulse to any peer and local
			collision.rpc_config("apply_impulse",
			{"rpc_mode": MultiplayerAPI.RPC_MODE_ANY_PEER,
			"call_local": true,
			"transfer_mode": MultiplayerPeer.TRANSFER_MODE_RELIABLE,
			"channel": get_multiplayer_authority()})
			
			#apply a force onto a physics object to make it get knocked back
			collision.apply_impulse.rpc(-global_transform.basis.z * clamp(weapons[current_weapon
			]["damage"] / collision.mass, 1, 10), $WeaponRay.get_collision_normal())	#apply push force
			
			#create a bullet hole decal
			create_bullet_decal(collision, $WeaponRay.get_collision_point(), 5)
			create_bullet_particle(collision, $WeaponRay.get_collision_point(), $WeaponRay.get_collision_normal(), Color.ROSY_BROWN, 3)
					
		elif collision is StaticBody3D or collision is CSGShape3D:
			create_bullet_decal(collision, $WeaponRay.get_collision_point(), 5)
			create_bullet_particle(collision, $WeaponRay.get_collision_point(), $WeaponRay.get_collision_normal(), Color.GRAY, 3)
		
		#if it's a player, run the damage function call through RPC
		elif collision is CharacterBody3D:
			collision.damage.rpc(weapons[current_weapon]["damage"], get_multiplayer_authority())
			create_bullet_particle(collision, $WeaponRay.get_collision_point(), $WeaponRay.get_collision_normal(), Color.DARK_RED, 3)
			
	#if we run out of bullets in our mag
	elif weapons[current_weapon]["mag"] <= 0:
		reload_weapon()
	
	#update our variables
	current_weapon_mag = weapons[current_weapon]["mag"]
	current_weapon_ammo = weapons[current_weapon]["ammo"]
	
func reload_weapon():	
	#if our weapons magazine is not at full capacity and we have reserve ammo, play
	#the reload animation
	if (weapons[current_weapon]["mag"] < weapons[current_weapon]["max_mag"] 
	and weapons[current_weapon]["ammo"] > 0):
		viewmodel.get_node("AnimationPlayer").play("reload")
		

func _physics_process(delta):
	immobile = get_parent().get_parent().immobile
	
	if is_multiplayer_authority() and !immobile:
		$SubViewportContainer/SubViewport/WeaponViewmodel.transform = get_parent().get_node("Camera").global_transform
		
		#timer is the delay between shots
		if timer <= 0:
			if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
				if Input.is_action_pressed("fire"):
					shoot_weapon($WeaponRay.get_collider())
					
				if (Input.is_action_just_pressed("reload") and 
				not viewmodel.get_node("AnimationPlayer").is_playing()):
					reload_weapon()
		else:
			timer -= delta
		
		#transitional sway of the view model
		viewmodel.position = viewmodel.position.lerp(mouse_accel + weapons[current_weapon]["initial_position"], sway * delta)
		
		#rotational sway of the view model
		viewmodel.rotation.y = lerp_angle(viewmodel.rotation.y, mouse_accel.x, sway * delta)
		viewmodel.rotation.x = lerp_angle(viewmodel.rotation.x, mouse_accel.y, sway * delta)
		
		#breathing-esque effect on the weapon
		viewmodel.position.y += cos(delta * 2) * 0.0005
		

#this function actually reloads our gun
func _on_animation_finished(anim_name):
	if anim_name == "reload":
		#add a full magazine minus the number of bullets from our current mag into our current magazine
		var remaining_in_mag = weapons[current_weapon]["max_mag"] - weapons[current_weapon]["mag"]
		
		weapons[current_weapon]["mag"] += remaining_in_mag
		#take them away from our ammo cache
		weapons[current_weapon]["ammo"] -= remaining_in_mag
		
		#if we somehow overflow our ammo, add the negative value back to our magazine to make
		#the value correct
		if weapons[current_weapon]["ammo"] < 0:
			weapons[current_weapon]["mag"] += weapons[current_weapon]["ammo"]
			#set the ammo count to zero
			weapons[current_weapon]["ammo"] = 0
		
		#update our variables
		current_weapon_mag = weapons[current_weapon]["mag"]
		current_weapon_ammo = weapons[current_weapon]["ammo"]
