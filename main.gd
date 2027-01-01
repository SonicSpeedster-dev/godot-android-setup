extends Node3D
# name: scenery, scenery size, sky, ground, goal model
const SPORTS = {
 "Street Soccer": ["road", 60.0, Color("f2a65a"), Color("555555"), "goal"],
 "Basement Football": ["basement", 40.0, Color("1c1c28"), Color("6b4f3a"), ""],
 "Slip & Slide Hoops": ["park", 60.0, Color("7ec8ff"), Color("2f8fd0"), "hoop"],
 "Street Hockey": ["road", 60.0, Color("30406a"), Color("444450"), "goal"]}
var sport := ""
var world: Node3D
var me: Node3D
var cpu: Node3D
var mate: Node3D
var ball: Node3D
var cam: Camera3D
var holder: Node3D
var flight := Vector3.ZERO
var slide := Vector3.ZERO
var score := [0, 0]
var down := 1
var cool := 0.0
var pass_from := Vector3.ZERO
var pass_t := 0.0
var t := 0.0
var shot := ""
var ui: CanvasLayer
var label: Label
var stick_id := -1
var stick_start := Vector2.ZERO
var move := Vector2.ZERO
var base: Panel
var knob: Panel

func _ready():
	var music = AudioStreamPlayer.new()
	music.stream = load("res://music.mp3")
	music.stream.loop = true
	add_child(music)
	music.play()
	menu()

func clear():
	sport = ""
	stick_id = -1
	move = Vector2.ZERO
	if world: world.queue_free()
	if ui: ui.queue_free()
	world = Node3D.new()
	add_child(world)
	ui = CanvasLayer.new()
	add_child(ui)

func button(text, pos, size, action):
	var b = Button.new()
	b.text = text
	b.position = pos
	b.size = size
	b.add_theme_font_size_override("font_size", 32)
	b.pressed.connect(action)
	ui.add_child(b)

func menu():
	clear()
	var bg = TextureRect.new()
	bg.texture = load("res://icon.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	var y = 190
	for s in SPORTS:
		button(s, Vector2(40, y), Vector2(340, 90), start.bind(s))
		y += 110

# Loads a model, scales its longest side to `size`, and sits it on the ground.
func model(file: String, size: float, pos: Vector3) -> Node3D:
	var holder_node = Node3D.new()
	var m = load("res://%s.glb" % file).instantiate()
	holder_node.add_child(m)
	world.add_child(holder_node)
	var box := AABB()
	var first := true
	for mesh in m.find_children("*", "MeshInstance3D", true, false):
		var b = holder_node.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if file == "man":
		var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
		var to_holder = holder_node.global_transform.affine_inverse() * sk.global_transform
		box = AABB(to_holder * sk.get_bone_global_rest(0).origin, Vector3.ZERO)
		for i in sk.get_bone_count():
			box = box.expand(to_holder * sk.get_bone_global_rest(i).origin)
	var k = size / max(box.get_longest_axis_size(), 0.001)
	m.scale *= k
	m.position = (m.position - Vector3(box.get_center().x, box.position.y, box.get_center().z)) * k
	holder_node.position = pos
	return holder_node

func start(s):
	clear()
	sport = s
	score = [0, 0]
	down = 1
	var d = SPORTS[s]
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = d[2]
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	world.add_child(sun)
	var floor_mesh = MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(18, 32)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = d[3]
	floor_mesh.material_override = mat
	floor_mesh.position.y = 0.02
	if s == "Basement Football":
		var room = load("res://basement.glb").instantiate()
		room.position = Vector3(-1.2, 0, -4.5)
		world.add_child(room)
		floor_mesh.free()
	else:
		world.add_child(floor_mesh)
		model(d[0], d[1], Vector3(0, -0.1, 0))
	if d[4] == "goal":
		model("goal", 5, Vector3(0, 0, -15))
		model("goal", 5, Vector3(0, 0, 15)).rotation.y = PI
	elif d[4] == "hoop":
		model("hoop", 3.5, Vector3(0, 0, -15)).rotation.y = -PI / 2
		model("hoop", 3.5, Vector3(0, 0, 15)).rotation.y = PI / 2
	me = model("man", 1.8, Vector3.ZERO)
	cpu = model("man", 1.8, Vector3.ZERO)
	mate = model("man", 1.8, Vector3.ZERO) if s == "Basement Football" else null
	if s == "Basement Football":
		ball = model("football", 0.45, Vector3.ZERO)
	else:
		ball = MeshInstance3D.new()
		ball.mesh = SphereMesh.new()
		var r = 0.12 if s == "Street Hockey" else 0.25
		ball.mesh.radius = r
		ball.mesh.height = r * 2
		var bm = StandardMaterial3D.new()
		bm.albedo_color = Color.ORANGE if s != "Street Soccer" else Color.WHITE
		ball.material_override = bm
		world.add_child(ball)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.current = true
	label = Label.new()
	label.position = Vector2(30, 20)
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	ui.add_child(label)
	var view = get_viewport().get_visible_rect().size
	button("MENU", Vector2(view.x - 190, 20), Vector2(160, 70), menu)
	var main_text = "THROW" if mate else "SHOOT"
	button_pad(main_text, view - Vector2(230, 230), Color("e0533d"))
	button_pad("SPRINT" if mate else "STEAL", view - Vector2(440, 150), Color("3d7be0"))
	base = circle(200, Color(1, 1, 1, 0.3))
	knob = circle(90, Color(1, 1, 1, 0.8))
	place_stick(Vector2(200, view.y - 180), Vector2.ZERO)
	reset()

func circle(size, color) -> Panel:
	var p = Panel.new()
	p.size = Vector2(size, size)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(size / 2)
	p.add_theme_stylebox_override("panel", style)
	ui.add_child(p)
	return p

func place_stick(center: Vector2, offset: Vector2):
	base.position = center - base.size / 2
	knob.position = center + offset - knob.size / 2

func button_pad(text, pos, color):
	var p = Label.new()
	p.name = "A" if text in ["SHOOT", "THROW"] else "B"
	p.text = text
	p.position = pos
	p.size = Vector2(180, 180) if p.name == "A" else Vector2(130, 130)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var style = StyleBoxFlat.new()
	style.bg_color = Color(color, 0.75)
	style.set_corner_radius_all(90)
	p.add_theme_stylebox_override("normal", style)
	p.add_theme_font_size_override("font_size", 30)
	ui.add_child(p)

func reset():
	me.position = Vector3(0, 0, 5)
	cpu.position = Vector3(0, 0, -5)
	flight = Vector3.ZERO
	slide = Vector3.ZERO
	shot = ""
	cool = 1.0
	holder = me
	if mate:
		mate.position = Vector3(2.5, 0, 2)
		cpu.position = Vector3(1, 0, -3)

func _input(e):
	if sport == "": return
	if e is InputEventScreenTouch:
		if e.pressed:
			var a = ui.get_node("A").get_global_rect()
			var b = ui.get_node("B").get_global_rect()
			if a.has_point(e.position): action()
			elif b.has_point(e.position): second()
			elif e.position.x < get_viewport().get_visible_rect().size.x / 2:
				stick_id = e.index
				stick_start = e.position
				place_stick(stick_start, Vector2.ZERO)
		elif e.index == stick_id:
			stick_id = -1
			move = Vector2.ZERO
			place_stick(Vector2(200, get_viewport().get_visible_rect().size.y - 180), Vector2.ZERO)
	elif e is InputEventScreenDrag and e.index == stick_id:
		move = ((e.position - stick_start) / 100.0).limit_length(1.0)
		place_stick(stick_start, move * 100.0)

func action():
	if holder != me or cool > 0: return
	holder = null
	cool = 0.5
	act(me, "throw" if mate else ("shoot" if sport == "Slip & Slide Hoops" else "kick"))
	if mate:
		pass_from = ball.position
		pass_t = 0.0
		return
	var target = Vector3(0, 0, -15)
	var time = clamp(me.position.distance_to(target) / 14.0, 0.35, 1.4)
	if sport == "Slip & Slide Hoops":
		var dist = me.position.distance_to(target)
		shot = "in" if randf() < clamp(1.1 - dist / 25.0, 0.15, 0.95) else "miss"
		if shot == "miss": target.x += [-2.5, 2.5].pick_random()
		target = Vector3(target.x, 2.75, -14.0)
		time = 1.1
	var gravity = 12.0 if (mate or sport == "Slip & Slide Hoops") else 0.0
	flight = (target - ball.position) / time
	flight.y += 0.5 * gravity * time

func second():
	if not mate: act(me, "steal")
	if mate:
		slide = Vector3(move.x, 0, move.y) * 14.0
	elif holder == cpu and me.position.distance_to(cpu.position) < 2.0:
		holder = me
		cool = 0.8

func point(who, amount, text):
	score[who] += amount
	label.text = text
	reset()
	cool = 1.5

func end_down():
	down += 1
	if down > 4:
		down = 1
		point(1, 7, "Turnover! CPU scores")
	else:
		reset()

func walk(who, target: Vector3, speed, delta):
	var v = target - who.position
	v.y = 0
	if v.length() > 0.3:
		who.position += v.normalized() * speed * delta
		face(who, v)

func face(who, v):
	who.rotation.y = lerp_angle(who.rotation.y, atan2(v.x, v.z), 0.25)

func _process(delta):
	if sport == "": return
	t += delta
	cool -= delta
	var input = Vector3(move.x, 0, move.y)
	if sport == "Slip & Slide Hoops":
		slide = slide.lerp(input * 9.0, delta * 1.5)
	elif mate:
		slide = slide.lerp(input * 6.0, delta * 8.0)
	else:
		slide = input * 7.0
	me.position += slide * delta
	if input.length() > 0.1: face(me, input)
	var chase = ball.position if holder == null else holder.position
	if holder == cpu: chase = Vector3(0, 0, 15)
	if cool <= 0.5: walk(cpu, chase, 4.8, delta)
	if mate and holder != mate:
		walk(mate, Vector3(sin(t * 1.5) * 2.8, 0, max(mate.position.z - 3.0, -14.0)), 5.5, delta)
	for p in [me, cpu, mate]:
		if p:
			p.position.x = clamp(p.position.x, -width(), width())
			p.position.z = clamp(p.position.z, -15.5, 15.5)
	if holder:
		ball.position = holder.position + holder.basis.z * 0.7
		ball.position.y = 1.1 if mate else 0.25
		if sport == "Slip & Slide Hoops":
			ball.position.y = 0.25 + abs(sin(t * 7.0)) * 0.9
		if holder == me and not mate and cool <= 0 and cpu.position.distance_to(me.position) < 0.9:
			holder = cpu
			act(cpu, "steal")
			cool = 1.0
		if mate and cpu.position.distance_to(holder.position) < 1.0 and cool <= 0:
			label.text = "Tackled!"
			end_down()
		elif mate and holder.position.z < -13.0:
			down = 1
			point(0, 7, "TOUCHDOWN!")
		elif holder == cpu and cpu.position.z > 12.0:
			point(1, 2 if sport == "Slip & Slide Hoops" else 1, "CPU scores")
	else:
		if mate:
			# the pass follows the receiver; a defender standing on him breaks it up
			pass_t += delta
			var k = min(pass_t / clamp(pass_from.distance_to(mate.position) / 14.0, 0.35, 1.0), 1.0)
			ball.position = pass_from.lerp(mate.position + Vector3(0, 1.1, 0), k) + Vector3(0, sin(k * PI) * 1.8, 0)
			if k >= 1.0:
				if cpu.position.distance_to(mate.position) < 1.2:
					label.text = "Broken up!"
					end_down()
				else:
					var old = me
					me = mate
					mate = old
					holder = me
					cool = 0.8
					label.text = "Catch!"
			cam.position.z = min(me.position.z + 7.0, 15.5)
		else:
			if sport == "Slip & Slide Hoops": flight.y -= 12.0 * delta
			else: flight = flight.move_toward(Vector3.ZERO, 5.0 * delta)
			ball.position += flight * delta
		if mate:
			pass
		elif shot != "" and flight.y < 0 and ball.position.y < 2.75:
			if shot == "in": point(0, 2, "Bucket!")
			shot = ""
		elif sport != "Slip & Slide Hoops" and abs(ball.position.z) > 15.0 and abs(ball.position.x) < 2.5:
			point(0 if ball.position.z < 0 else 1, 1, "GOAL!")
		else:
			if ball.position.y < 0.15:
				ball.position.y = 0.15
				flight.y = abs(flight.y) * 0.5
				flight.x *= 0.95
				flight.z *= 0.95
			if abs(ball.position.x) > width() + 0.2: flight.x = -flight.x
			if abs(ball.position.z) > 16.0: flight.z = -flight.z
			if cool <= 0:
				for p in [me, cpu]:
					if p.position.distance_to(Vector3(ball.position.x, 0, ball.position.z)) < 1.0 and ball.position.y < 2.0:
						holder = p
						shot = ""
						break
	for p in [me, cpu, mate]:
		if p: animate(p, delta)
	var extra = "   Down %d" % down if mate else ""
	var msg = label.text.get_slice("\n", 1) if "\n" in label.text else label.text
	label.text = "YOU %d - %d CPU%s\n%s" % [score[0], score[1], extra, "" if msg.begins_with("YOU") else msg]
	cam.position = me.position * Vector3(0.6, 0, 1) + Vector3(0, 6, 9)
	if mate: cam.position.z = min(me.position.z + 7.0, 15.5)
	cam.look_at(me.position * Vector3(0.8, 0, 1) + Vector3(0, 0.5, -3))

func width() -> float:
	return 3.4 if mate else 8.5

func act(p, kind):
	p.set_meta("act", kind)
	p.set_meta("left", 0.4)

# Rotates a bone forward or back from its rest pose (negative = forward).
func bend(sk: Skeleton3D, p: Node3D, i: int, angle: float):
	var side = (sk.global_transform.basis.inverse() * p.global_transform.basis.x).normalized()
	var axis = (sk.get_bone_global_rest(i).basis.inverse() * side).normalized()
	var rest = sk.get_bone_rest(i).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(i, rest * Quaternion(axis, angle))

func animate(p: Node3D, delta: float):
	var sk: Skeleton3D = p.find_children("*", "Skeleton3D", true, false)[0]
	var flat = Vector2(p.position.x, p.position.z)
	var speed = flat.distance_to(p.get_meta("last", flat)) / max(delta, 0.001)
	p.set_meta("last", flat)
	if speed > 30.0: speed = 0.0
	var amount = clamp(speed / 6.0, 0.0, 1.0)
	var phase = p.get_meta("phase", 0.0) + delta * (4.0 + speed)
	p.set_meta("phase", phase)
	var left = p.get_meta("left", 0.0) - delta
	p.set_meta("left", left)
	var kind = p.get_meta("act", "") if left > 0 else ""
	var swing = sin(clamp(left / 0.4, 0.0, 1.0) * PI)
	p.rotation.x = swing * 0.5 if kind == "steal" else 0.0
	for i in sk.get_bone_count():
		var n = sk.get_bone_name(i)
		var is_left = "L" in n
		var step = sin(phase + (0.0 if is_left else PI)) * amount
		var angle = 0.0
		if n.begins_with("thigh"):
			angle = -step * 0.8
			if kind == "kick" and not is_left: angle = -swing * 1.4
		elif n.begins_with("shin"):
			angle = max(0.0, cos(phase + (0.0 if is_left else PI))) * amount * 1.1
		elif n.begins_with("upper_arm"):
			angle = step * 0.7
			if kind == "shoot" or (kind == "throw" and not is_left): angle = -swing * 2.6
		elif n.begins_with("forearm"):
			angle = -0.2 - amount * 0.8
		else:
			continue
		bend(sk, p, i, angle)
