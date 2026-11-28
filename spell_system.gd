extends Node
const NAMES := ["Fire Aura","Fireball","Ice Impact","Ice Spikes","Lightning Cast","Lightning Strike"]
const COLORS := [Color("ff5a16"),Color("ff8b22"),Color("56b9ff"),Color("79d7ff"),Color("65aaff"),Color("a1d9ff")]
var scene_cache: Dictionary = {}
var audio_cache: Dictionary = {}

func cast(index: int, caster: Node3D, target: Node3D = null, apply_damage: bool = true) -> void:
	if index < 0 or index >= NAMES.size() or not is_instance_valid(caster):
		return
	var origin := caster.global_position + Vector3.UP
	var destination := target.global_position + Vector3.UP if is_instance_valid(target) else origin + (-caster.global_basis.z * 4.0)
	_play_pack_scene(index, origin, destination, caster)
	_play_procedural(index, origin, destination, caster)
	_play_pack_audio(index, origin)
	if apply_damage and is_instance_valid(target) and target.has_method("take_damage"):
		target.call("take_damage", 22 + index * 7)

func _play_pack_scene(index: int, origin: Vector3, destination: Vector3, caster: Node3D) -> void:
	var key: String = str(NAMES[index]).to_lower().replace(" ","_")
	var scene: PackedScene = scene_cache.get(key)
	if scene == null:
		var path := _find_asset(key, [".tscn",".scn",".glb",".gltf"])
		if not path.is_empty():
			var resource = load(path)
			if resource is PackedScene:
				scene = resource
				scene_cache[key] = scene
	if scene != null:
		var instance := scene.instantiate() as Node3D
		if instance != null:
			get_tree().current_scene.add_child(instance)
			instance.global_position = destination if index in [2,3,5] else origin
			_free_after(instance,3.0)

func _play_pack_audio(index: int, origin: Vector3) -> void:
	var key: String = str(NAMES[index]).to_lower().replace(" ","_")
	var stream: AudioStream = audio_cache.get(key)
	if stream == null:
		var path := _find_asset(key, [".ogg",".wav",".mp3"])
		if path.is_empty():
			path = _find_asset("spell", [".ogg",".wav",".mp3"])
		if not path.is_empty():
			stream = load(path) as AudioStream
			if stream != null:
				audio_cache[key] = stream
	if stream != null:
		var player := AudioStreamPlayer3D.new()
		add_child(player)
		player.global_position = origin
		player.stream = stream
		player.volume_db = -7.0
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

func _play_procedural(index: int, origin: Vector3, destination: Vector3, caster: Node3D) -> void:
	var color: Color = COLORS[index]
	if index == 0:
		var aura := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.8
		torus.outer_radius = 1.15
		aura.mesh = torus
		aura.material_override = _material(color)
		caster.add_child(aura)
		aura.position = Vector3(0,0.12,0)
		var aura_tween := create_tween()
		aura_tween.tween_property(aura,"scale",Vector3(2.4,1.0,2.4),0.8)
		aura_tween.tween_callback(aura.queue_free)
		return
	var effect := MeshInstance3D.new()
	if index in [2,3]:
		var prism := PrismMesh.new()
		prism.size = Vector3(1.5,2.4,1.5) if index == 3 else Vector3(2.2,1.7,2.2)
		effect.mesh = prism
	elif index in [4,5]:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.08
		cylinder.bottom_radius = 0.32
		cylinder.height = maxf(1.0,origin.distance_to(destination))
		effect.mesh = cylinder
	else:
		var sphere := SphereMesh.new()
		sphere.radius = 0.48
		sphere.height = 0.96
		effect.mesh = sphere
	effect.material_override = _material(color)
	get_tree().current_scene.add_child(effect)
	effect.global_position = destination if index in [2,3,5] else origin
	if index in [1,4]:
		effect.look_at(destination,Vector3.UP)
	elif index == 5:
		effect.rotation.x = PI
	var tween := create_tween()
	if index in [1,4]:
		tween.tween_property(effect,"global_position",destination,0.35)
	tween.tween_property(effect,"scale",Vector3(2.8,2.8,2.8),0.55)
	tween.tween_callback(effect.queue_free)

func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.88
	return mat

func _free_after(node: Node, seconds: float) -> void:
	get_tree().create_timer(seconds).timeout.connect(func():
		if is_instance_valid(node):
			node.queue_free())
