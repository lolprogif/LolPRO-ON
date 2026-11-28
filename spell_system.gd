extends Node

const NAMES := ["Fire Aura","Fireball","Ice Impact","Ice Spikes","Lightning Cast","Lightning Strike"]
const COLORS := [Color("ff6a18"),Color("ff9a28"),Color("73caff"),Color("a5e5ff"),Color("65baff"),Color("b8e8ff")]
var audio_cache: Dictionary = {}

func cast(index: int, caster: Node3D, target: Node3D = null, apply_damage: bool = true) -> void:
	if index < 0 or index >= NAMES.size() or not is_instance_valid(caster):
		return
	var hand := caster.global_position + caster.global_basis.x * 0.42 + Vector3.UP * 1.25 - caster.global_basis.z * 0.28
	var destination := target.global_position + Vector3.UP * 0.65 if is_instance_valid(target) else hand - caster.global_basis.z * 8.0
	if not _play_original(index, caster, hand, destination):
		_play_fallback(index, caster, hand, destination)
	_play_pack_audio(index, hand)
	if apply_damage and is_instance_valid(target) and target.has_method("take_damage"):
		target.call("take_damage", 22 + index * 7)

func _play_fallback(index: int, caster: Node3D, hand: Vector3, destination: Vector3) -> void:
	match index:
		0: _fire_aura(caster)
		1: _fireball(caster, hand, destination)
		2: _ice_impact(destination)
		3: _ice_spikes(destination)
		4: _lightning_cast(caster, hand, destination)
		5: _lightning_strike(destination)

func _root(at: Vector3) -> Node3D:
	var node := Node3D.new()
	get_tree().current_scene.add_child(node)
	node.global_position = at
	return node

func _mat(color: Color, energy: float = 2.8) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.metallic = 0.12
	material.roughness = 0.24
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material

func _mesh(parent: Node3D, shape: Mesh, material: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = shape
	item.material_override = material
	item.position = at
	parent.add_child(item)
	return item

func _particles(parent: Node3D, color: Color, amount: int = 36, speed: float = 2.0, size: float = 0.18, lifetime: float = 0.8) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.explosiveness = 0.12
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.38
	particles.direction = Vector3(0,1,0)
	particles.spread = 42.0
	particles.initial_velocity_min = speed * 0.55
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0,0.35,0)
	particles.scale_amount_min = size * 0.55
	particles.scale_amount_max = size
	particles.color = color
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0,1,0)
	process.spread = 42.0
	process.initial_velocity_min = speed * 0.55
	process.initial_velocity_max = speed
	process.gravity = Vector3(0,0.35,0)
	process.scale_min = size * 0.55
	process.scale_max = size
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.5
	particle_mesh.height = 1.0
	particle_mesh.material = _mat(color)
	particles.mesh = particle_mesh
	parent.add_child(particles)
	particles.emitting = true
	return particles

func _fire_aura(caster: Node3D) -> void:
	var root := _root(caster.global_position)
	var flame := _mat(Color(1.0,0.22,0.025,0.92),4.5)
	var gold := _mat(Color(1.0,0.66,0.08,0.9),3.6)
	for y in [0.12,0.78,1.38]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.48 if y != 0.78 else 0.38
		ring.outer_radius = 0.57 if y != 0.78 else 0.46
		_mesh(root,ring,gold if y == 0.78 else flame,Vector3(0,y,0))
	_particles(root,Color(1.0,0.27,0.025,0.95),90,2.7,0.24,1.1)
	_particles(root,Color(1.0,0.76,0.12,0.85),48,1.8,0.12,0.75)
	var tween := create_tween()
	tween.tween_property(root,"scale",Vector3(1.18,1.12,1.18),0.45)
	tween.tween_property(root,"scale",Vector3.ONE,0.45)
	tween.tween_interval(1.0)
	tween.tween_callback(root.queue_free)

func _fireball(caster: Node3D, start: Vector3, finish: Vector3) -> void:
	var root := _root(start)
	var sphere := SphereMesh.new()
	sphere.radius = 0.34
	sphere.height = 0.68
	_mesh(root,sphere,_mat(Color(1.0,0.25,0.025),5.0))
	var core := SphereMesh.new()
	core.radius = 0.19
	core.height = 0.38
	_mesh(root,core,_mat(Color(1.0,0.82,0.25),5.0))
	_particles(root,Color(1.0,0.32,0.035,0.95),70,3.0,0.23,0.65)
	var tween := create_tween()
	tween.tween_property(root,"global_position",finish,0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func(): _burst(finish,Color(1.0,0.28,0.025)))
	tween.tween_callback(root.queue_free)

func _burst(at: Vector3, color: Color) -> void:
	var root := _root(at)
	_particles(root,color,65,4.0,0.25,0.7)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.35
	ring.outer_radius = 0.48
	var item := _mesh(root,ring,_mat(color,4.0))
	var tween := create_tween()
	tween.tween_property(item,"scale",Vector3(3.2,3.2,3.2),0.35)
	tween.tween_callback(root.queue_free)

func _ice_impact(at: Vector3) -> void:
	var root := _root(at)
	var ice := _mat(Color(0.38,0.82,1.0,0.9),4.0)
	var white := _mat(Color(0.82,0.96,1.0,0.95),4.5)
	for i in range(9):
		var shard := PrismMesh.new()
		shard.size = Vector3(0.22 + float(i % 3) * 0.1,1.15 + float(i % 4) * 0.22,0.22)
		var angle := TAU * float(i) / 9.0
		var piece := _mesh(root,shard,white if i % 3 == 0 else ice,Vector3(cos(angle)*0.68,0.0,sin(angle)*0.68))
		piece.rotation = Vector3(0,angle,0)
		piece.scale = Vector3(0.1,0.1,0.1)
		var t := create_tween()
		t.tween_property(piece,"scale",Vector3.ONE,0.18)
	_particles(root,Color(0.56,0.88,1.0,0.95),85,3.0,0.18,0.85)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.7
	ring.outer_radius = 0.84
	var halo := _mesh(root,ring,white)
	halo.position.y = 0.08
	var tween := create_tween()
	tween.tween_property(halo,"scale",Vector3(2.4,1.0,2.4),0.4)
	tween.tween_callback(root.queue_free)

func _ice_spikes(at: Vector3) -> void:
	var root := _root(at)
	var ice := _mat(Color(0.38,0.78,1.0,0.94),4.4)
	var bright := _mat(Color(0.82,0.96,1.0,0.98),5.0)
	for i in range(7):
		var angle := TAU * float(i) / 7.0
		var cone := PrismMesh.new()
		cone.size = Vector3(0.42,1.65 + float(i % 3) * 0.5,0.42)
		var spike := _mesh(root,cone,bright if i == 0 else ice,Vector3(cos(angle)*0.65,0.0,sin(angle)*0.65))
		spike.rotation.y = angle
		spike.scale.y = 0.05
		var tween := create_tween()
		tween.tween_property(spike,"scale:y",1.0,0.22).set_trans(Tween.TRANS_BACK)
	_particles(root,Color(0.65,0.9,1.0,0.9),55,2.2,0.14,0.9)
	var tween := create_tween()
	tween.tween_interval(1.25)
	tween.tween_callback(root.queue_free)

func _lightning_cast(caster: Node3D, start: Vector3, finish: Vector3) -> void:
	var root := _root(start)
	var orb := SphereMesh.new()
	orb.radius = 0.24
	orb.height = 0.48
	_mesh(root,orb,_mat(Color(0.28,0.62,1.0),6.0))
	_particles(root,Color(0.42,0.72,1.0,1.0),60,3.2,0.13,0.5)
	var beam := _root(start)
	_bolt(beam,Vector3.ZERO,finish-start,_mat(Color(0.45,0.78,1.0),6.0),0.055)
	var tween := create_tween()
	tween.tween_property(root,"global_position",finish,0.36)
	tween.parallel().tween_property(beam,"global_position",start,0.0)
	tween.tween_callback(func(): _particles(beam,Color(0.6,0.85,1.0,1.0),24,2.0,0.1,0.35))
	tween.tween_interval(0.3)
	tween.tween_callback(root.queue_free)
	tween.tween_callback(beam.queue_free)

func _bolt(parent: Node3D, start: Vector3, finish: Vector3, material: Material, width: float) -> void:
	var direction := finish - start
	var distance := direction.length()
	if distance < 0.05:
		return
	var pieces := 9
	var previous := start
	for i in range(1,pieces+1):
		var point := start.lerp(finish,float(i)/pieces)
		if i < pieces:
			point += Vector3(sin(float(i)*12.7)*0.22,cos(float(i)*8.3)*0.18,sin(float(i)*5.1)*0.22)
		var segment := point - previous
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = width * 0.55
		cylinder.bottom_radius = width
		cylinder.height = segment.length()
		cylinder.radial_segments = 5
		var piece := _mesh(parent,cylinder,material,(previous+point)*0.5)
		piece.quaternion = Quaternion(Vector3.UP,segment.normalized())
		previous = point

func _lightning_strike(at: Vector3) -> void:
	var root := _root(at + Vector3.UP * 5.5)
	var electric := _mat(Color(0.46,0.76,1.0),6.0)
	_bolt(root,Vector3(0,3.0,0),Vector3.ZERO,electric,0.095)
	_bolt(root,Vector3(0,3.0,0),Vector3(0,-2.6,0),_mat(Color(0.88,0.96,1.0),5.5),0.045)
	_particles(root,Color(0.55,0.82,1.0,1.0),75,4.0,0.15,0.65)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.48
	ring.outer_radius = 0.58
	var halo := _mesh(root,ring,electric,Vector3(0,-5.25,0))
	var tween := create_tween()
	tween.tween_property(halo,"scale",Vector3(2.8,1.0,2.8),0.32)
	tween.tween_interval(0.45)
	tween.tween_callback(root.queue_free)

func _play_pack_audio(index: int, origin: Vector3) -> void:
	# Optional pack audio is loaded by the build's extraction/import step.
	var key: String = str(NAMES[index]).to_lower().replace(" ","_")
	var path := _find_asset(key,[".ogg",".wav",".mp3"])
	if path.is_empty():
		return
	var stream := audio_cache.get(key) as AudioStream
	if stream == null:
		stream = load(path) as AudioStream
		if stream == null:
			return
		audio_cache[key] = stream
	var player := AudioStreamPlayer3D.new()
	add_child(player)
	player.global_position = origin
	player.stream = stream
	player.volume_db = -8.0
	player.finished.connect(player.queue_free)
	player.play()

func _find_asset(keyword: String, extensions: Array) -> String:
	var root := "res://assets/spell_packs/imported"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(root)):
		return ""
	var stack: Array[String] = [root]
	while not stack.is_empty():
		var folder: String = stack.pop_back()
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		dir.list_dir_begin()
		var name := dir.get_next()
		while not name.is_empty():
			var path: String = folder.path_join(name)
			if dir.current_is_dir():
				stack.append(path)
			elif name.to_lower().contains(keyword):
				for ext in extensions:
					if name.to_lower().ends_with(ext):
						dir.list_dir_end()
						return path
			name = dir.get_next()
		dir.list_dir_end()
	return ""

var original_cache: Dictionary = {}

func _play_original(index: int, caster: Node3D, hand: Vector3, destination: Vector3) -> bool:
	var key: String = str(NAMES[index]).to_lower().replace(" ", "")
	if not original_cache.has(key):
		original_cache[key] = _find_original_scene(key)
	var path: String = original_cache[key]
	if path.is_empty():
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	var effect := packed.instantiate()
	if not effect is Node3D:
		effect.free()
		return false
	var root := _root(caster.global_position if index == 0 else (hand if index == 1 or index == 4 else destination))
	root.add_child(effect)
	_start_original_particles(effect)
	var tween := create_tween()
	if index == 1 or index == 4:
		tween.tween_property(root, "global_position", destination, 0.42)
	tween.tween_interval(2.5)
	tween.tween_callback(root.queue_free)
	return true

func _start_original_particles(node: Node) -> void:
	if node is GPUParticles3D or node is CPUParticles3D:
		node.set("emitting", true)
	for child in node.get_children():
		_start_original_particles(child)

func _find_original_scene(key: String) -> String:
	var stack: Array[String] = ["res://assets/spell_packs/imported"]
	while not stack.is_empty():
		var folder: String = stack.pop_back()
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		for sub in dir.get_directories():
			stack.append(folder.path_join(sub))
		for file in dir.get_files():
			var normalized := file.get_basename().to_lower().replace("_", "").replace("-", "").replace(" ", "")
			if file.ends_with(".tscn") and normalized == key:
				return folder.path_join(file)
	return ""
