extends Node2D

## Panda Peak
## A compact one-button climbing game built for Godot 4.7.
## All gameplay values are grouped near the top so the project is easy to tune.

enum GameState { MENU, PLAYING, DEAD }
enum ObstacleKind { THORN_BRANCH, HORNET_NEST, OWL }

const VIEW_SIZE := Vector2(320.0, 480.0)
const BAMBOO_CENTER_X := 160.0
const BAMBOO_SEGMENT_SIZE := Vector2(48.0, 72.0)
const BAMBOO_SOURCE_SIZE := Vector2(16.0, 24.0)
const PLAYER_Y := 332.0
const PLAYER_LEFT_X := 118.0
const PLAYER_RIGHT_X := 202.0
const PLAYER_SCALE := 4.0
const OBSTACLE_SCALE := 3.0
const FLIP_DURATION := 0.18
const SAVE_PATH := "user://panda_peak_save.cfg"

const SKY := Color("89d0e5")
const SKY_LIGHT := Color("bcecf2")
const MOUNTAIN_FAR := Color("6ba9a7")
const MOUNTAIN_NEAR := Color("4f8276")
const FOREST_DARK := Color("285f4b")
const FOREST_LIGHT := Color("3e8060")
const CREAM := Color("f4f0da")
const GOLD := Color("efb939")
const RED := Color("cd4236")
const DUST := Color("ded2b9")

@onready var player: Sprite2D = $Player
@onready var obstacle_layer: Node2D = $ObstacleLayer
@onready var hud: Control = $UI/HUD
@onready var score_label: Label = $UI/HUD/ScorePanel/ScoreLabel
@onready var best_label: Label = $UI/HUD/BestPanel/BestLabel
@onready var menu: Control = $UI/Menu
@onready var menu_best_label: Label = $UI/Menu/Center/Panel/Margin/VBox/BestMenuLabel
@onready var start_button: Button = $UI/Menu/Center/Panel/Margin/VBox/StartButton
@onready var game_over: Control = $UI/GameOver
@onready var game_over_score: Label = $UI/GameOver/Center/Panel/Margin/VBox/Score
@onready var game_over_best: Label = $UI/GameOver/Center/Panel/Margin/VBox/Best
@onready var record_label: Label = $UI/GameOver/Center/Panel/Margin/VBox/Record
@onready var restart_button: Button = $UI/GameOver/Center/Panel/Margin/VBox/RestartButton

var bamboo_texture: Texture2D = preload("res://assets/bamboo_sheet.png")
var obstacle_texture: Texture2D = preload("res://assets/obstacles_sheet.png")
var environment_texture: Texture2D = preload("res://assets/environment_sheet.png")

var state := GameState.MENU
var score := 0
var best_score := 0
var world_scroll := 0.0
var climb_speed := 108.0
var spawn_distance := 125.0
var distance_until_spawn := 90.0
var current_side := -1
var collision_side := -1
var flip_from_side := -1
var flip_to_side := 1
var flip_elapsed := FLIP_DURATION
var animation_time := 0.0
var death_elapsed := 0.0
var death_velocity := 0.0
var camera_shake := 0.0
var obstacles: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var cloud_data := [
	{"x": 29.0, "base_y": 96.0, "speed": 0.11, "frame": 0, "scale": 3.0},
	{"x": 230.0, "base_y": 245.0, "speed": 0.075, "frame": 1, "scale": 2.6},
	{"x": 92.0, "base_y": 410.0, "speed": 0.055, "frame": 0, "scale": 2.0}
]
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	player.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	load_best_score()
	show_main_menu(false)
	start_button.grab_focus()
	queue_redraw()

func _process(delta: float) -> void:
	animation_time += delta

	match state:
		GameState.MENU:
			world_scroll += delta * 18.0
			update_menu_panda()
		GameState.PLAYING:
			update_playing(delta)
		GameState.DEAD:
			update_dead(delta)

	update_particles(delta)
	camera_shake = move_toward(camera_shake, 0.0, delta * 55.0)
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_LEFT, KEY_RIGHT, KEY_ENTER]:
			if state == GameState.PLAYING:
				start_flip()
			elif state == GameState.MENU:
				start_game()
			elif state == GameState.DEAD and death_elapsed > 0.65:
				start_game()
		elif event.keycode == KEY_ESCAPE:
			show_main_menu()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if state == GameState.PLAYING:
			start_flip()
	elif event is InputEventScreenTouch and event.pressed:
		if state == GameState.PLAYING:
			start_flip()

func start_game() -> void:
	clear_obstacles()
	particles.clear()
	state = GameState.PLAYING
	score = 0
	world_scroll = 0.0
	climb_speed = 108.0
	spawn_distance = 125.0
	distance_until_spawn = 105.0
	current_side = -1
	collision_side = -1
	flip_elapsed = FLIP_DURATION
	death_elapsed = 0.0
	death_velocity = 0.0
	camera_shake = 0.0
	player.visible = true
	player.rotation = 0.0
	player.modulate = Color.WHITE
	player.frame = 0
	player.flip_h = false
	player.scale = Vector2.ONE * PLAYER_SCALE
	player.position = Vector2(PLAYER_LEFT_X, PLAYER_Y)
	menu.visible = false
	game_over.visible = false
	game_over.modulate.a = 0.0
	hud.visible = true
	update_hud()

func update_playing(delta: float) -> void:
	climb_speed = minf(108.0 + score * 4.25, 285.0)
	spawn_distance = maxf(82.0, 128.0 - score * 0.8)
	world_scroll += climb_speed * delta
	distance_until_spawn -= climb_speed * delta

	if distance_until_spawn <= 0.0:
		spawn_obstacle()
		distance_until_spawn += spawn_distance + rng.randf_range(-9.0, 14.0)

	update_flip(delta)
	update_player_climb_animation()
	update_obstacles(delta)

func update_flip(delta: float) -> void:
	if flip_elapsed >= FLIP_DURATION:
		return

	flip_elapsed = minf(flip_elapsed + delta, FLIP_DURATION)
	var progress := flip_elapsed / FLIP_DURATION
	var smooth_progress := progress * progress * (3.0 - 2.0 * progress)
	var start_x := side_x(flip_from_side)
	var end_x := side_x(flip_to_side)
	var arc_height := sin(progress * PI) * 25.0

	player.position.x = lerpf(start_x, end_x, smooth_progress)
	player.position.y = PLAYER_Y - arc_height
	player.rotation = sin(progress * PI) * 0.16 * float(flip_to_side)
	player.frame = 3

	var squeeze := 1.0 - sin(progress * PI) * 0.22
	player.scale = Vector2(PLAYER_SCALE * squeeze, PLAYER_SCALE * (2.0 - squeeze))
	if progress < 0.5:
		player.flip_h = flip_from_side == 1
		collision_side = flip_from_side
	else:
		player.flip_h = flip_to_side == 1
		collision_side = flip_to_side

	if flip_elapsed >= FLIP_DURATION:
		current_side = flip_to_side
		collision_side = current_side
		player.position = Vector2(side_x(current_side), PLAYER_Y)
		player.rotation = 0.0
		player.scale = Vector2.ONE * PLAYER_SCALE
		player.flip_h = current_side == 1

func update_player_climb_animation() -> void:
	if flip_elapsed < FLIP_DURATION:
		return

	var frame_duration := maxf(0.075, 0.145 - score * 0.0015)
	var climb_frame := int(animation_time / frame_duration) % 3
	player.frame = climb_frame
	player.position.x = side_x(current_side)
	player.position.y = PLAYER_Y - (2.0 if climb_frame == 1 else 0.0)
	player.rotation = sin(animation_time * 8.0) * 0.012 * float(current_side)
	player.scale = Vector2.ONE * PLAYER_SCALE
	player.flip_h = current_side == 1

func update_menu_panda() -> void:
	var frame_index := int(animation_time / 0.18) % 3
	player.frame = frame_index
	player.flip_h = false
	player.position = Vector2(118.0, 370.0 - (2.0 if frame_index == 1 else 0.0))
	player.rotation = 0.0
	player.scale = Vector2.ONE * PLAYER_SCALE

func start_flip() -> void:
	if state != GameState.PLAYING or flip_elapsed < FLIP_DURATION:
		return

	flip_from_side = current_side
	flip_to_side = -current_side
	flip_elapsed = 0.0
	collision_side = flip_from_side
	spawn_dust(Vector2(side_x(current_side), PLAYER_Y + 24.0), current_side)

func update_obstacles(delta: float) -> void:
	for index in range(obstacles.size() - 1, -1, -1):
		var obstacle := obstacles[index]
		var sprite: Sprite2D = obstacle["sprite"]
		obstacle["y"] = float(obstacle["y"]) + climb_speed * delta
		var y: float = obstacle["y"]
		var kind: int = obstacle["kind"]
		var phase: float = obstacle["phase"]
		var side: int = obstacle["side"]

		sprite.position = Vector2(obstacle_x(side), y)
		match kind:
			ObstacleKind.THORN_BRANCH:
				sprite.rotation = sin(animation_time * 2.7 + phase) * 0.035
				sprite.scale = Vector2.ONE * OBSTACLE_SCALE
			ObstacleKind.HORNET_NEST:
				sprite.rotation = sin(animation_time * 3.2 + phase) * 0.12
				sprite.scale = Vector2.ONE * (OBSTACLE_SCALE + sin(animation_time * 8.0 + phase) * 0.04)
			ObstacleKind.OWL:
				sprite.position.x += sin(animation_time * 5.0 + phase) * 4.0
				sprite.position.y += sin(animation_time * 7.0 + phase) * 2.0
				sprite.scale = Vector2(OBSTACLE_SCALE + sin(animation_time * 9.0 + phase) * 0.08, OBSTACLE_SCALE)

		if not bool(obstacle["passed"]) and y > PLAYER_Y + 52.0:
			obstacle["passed"] = true
			score += 1
			update_hud()
			if absf(y - PLAYER_Y) < 78.0 and side != collision_side:
				spawn_sparkle(Vector2(BAMBOO_CENTER_X, PLAYER_Y - 18.0))

		if side == collision_side and y + 23.0 > PLAYER_Y - 28.0 and y - 23.0 < PLAYER_Y + 30.0:
			trigger_death(sprite.position)
			return

		if y > VIEW_SIZE.y + 55.0:
			sprite.queue_free()
			obstacles.remove_at(index)
		else:
			obstacles[index] = obstacle

func spawn_obstacle() -> void:
	var kind := rng.randi_range(0, 2)
	var side := -1 if rng.randf() < 0.5 else 1

	# Avoid long unfair-looking streaks on one side while still keeping the game unpredictable.
	if obstacles.size() >= 2:
		var last_side: int = obstacles[obstacles.size() - 1]["side"]
		var before_last_side: int = obstacles[obstacles.size() - 2]["side"]
		if last_side == side and before_last_side == side:
			side *= -1

	var sprite := Sprite2D.new()
	sprite.texture = obstacle_texture
	sprite.hframes = 3
	sprite.frame = kind
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2.ONE * OBSTACLE_SCALE
	sprite.position = Vector2(obstacle_x(side), -42.0)
	obstacle_layer.add_child(sprite)

	obstacles.append({
		"sprite": sprite,
		"kind": kind,
		"side": side,
		"y": -42.0,
		"phase": rng.randf_range(0.0, TAU),
		"passed": false
	})

func trigger_death(hit_position: Vector2) -> void:
	if state != GameState.PLAYING:
		return

	state = GameState.DEAD
	death_elapsed = 0.0
	death_velocity = -95.0
	camera_shake = 9.0
	player.frame = 4
	player.modulate = Color("ffd8cf")
	spawn_impact(hit_position)

	var is_record := score > best_score
	if is_record:
		best_score = score
		save_best_score()

	game_over_score.text = "%d M" % score
	game_over_best.text = "BEST: %d M" % best_score
	record_label.visible = is_record and score > 0
	best_label.text = "BEST  %d" % best_score
	menu_best_label.text = "BEST: %d M" % best_score

func update_dead(delta: float) -> void:
	death_elapsed += delta
	death_velocity += 410.0 * delta
	player.position.y += death_velocity * delta
	player.rotation += delta * 2.4 * float(current_side)

	if death_elapsed > 0.16:
		player.frame = 5
	if death_elapsed > 0.55 and not game_over.visible:
		show_game_over_panel()
	if player.position.y > VIEW_SIZE.y + 80.0:
		player.visible = false

func show_game_over_panel() -> void:
	game_over.visible = true
	game_over.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(game_over, "modulate:a", 1.0, 0.23)
	restart_button.grab_focus()

func show_main_menu(animate := true) -> void:
	clear_obstacles()
	particles.clear()
	state = GameState.MENU
	current_side = -1
	collision_side = -1
	flip_elapsed = FLIP_DURATION
	player.visible = true
	player.modulate = Color.WHITE
	player.position = Vector2(118.0, 370.0)
	player.rotation = 0.0
	player.flip_h = false
	player.scale = Vector2.ONE * PLAYER_SCALE
	hud.visible = false
	game_over.visible = false
	menu.visible = true
	menu.modulate.a = 1.0 if not animate else 0.0
	menu_best_label.text = "BEST: %d M" % best_score
	if animate:
		create_tween().tween_property(menu, "modulate:a", 1.0, 0.2)
	start_button.grab_focus()

func update_hud() -> void:
	score_label.text = "HØYDE  %d M" % score
	best_label.text = "BEST  %d" % best_score

func side_x(side: int) -> float:
	return PLAYER_LEFT_X if side == -1 else PLAYER_RIGHT_X

func obstacle_x(side: int) -> float:
	return 104.0 if side == -1 else 216.0

func clear_obstacles() -> void:
	for obstacle in obstacles:
		var sprite: Sprite2D = obstacle["sprite"]
		if is_instance_valid(sprite):
			sprite.queue_free()
	obstacles.clear()

func spawn_dust(origin: Vector2, side: int) -> void:
	for i in range(10):
		particles.append({
			"position": origin + Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-5.0, 5.0)),
			"velocity": Vector2(rng.randf_range(-22.0, 22.0) - side * 18.0, rng.randf_range(-38.0, -10.0)),
			"life": rng.randf_range(0.22, 0.42),
			"max_life": 0.42,
			"size": rng.randf_range(2.0, 4.5),
			"color": DUST,
			"gravity": 90.0
		})

func spawn_sparkle(origin: Vector2) -> void:
	for i in range(5):
		particles.append({
			"position": origin + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0)),
			"velocity": Vector2(rng.randf_range(-18.0, 18.0), rng.randf_range(-42.0, -12.0)),
			"life": rng.randf_range(0.25, 0.45),
			"max_life": 0.45,
			"size": rng.randf_range(2.0, 4.0),
			"color": GOLD,
			"gravity": 35.0
		})

func spawn_impact(origin: Vector2) -> void:
	for i in range(24):
		var angle := TAU * float(i) / 24.0 + rng.randf_range(-0.12, 0.12)
		var force := rng.randf_range(65.0, 155.0)
		particles.append({
			"position": origin,
			"velocity": Vector2.from_angle(angle) * force,
			"life": rng.randf_range(0.35, 0.7),
			"max_life": 0.7,
			"size": rng.randf_range(2.5, 5.5),
			"color": GOLD if i % 2 == 0 else RED,
			"gravity": 130.0
		})

func update_particles(delta: float) -> void:
	for index in range(particles.size() - 1, -1, -1):
		var particle := particles[index]
		particle["life"] = float(particle["life"]) - delta
		if float(particle["life"]) <= 0.0:
			particles.remove_at(index)
			continue
		var velocity: Vector2 = particle["velocity"]
		velocity.y += float(particle["gravity"]) * delta
		particle["velocity"] = velocity
		particle["position"] = Vector2(particle["position"]) + velocity * delta
		particles[index] = particle

func load_best_score() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		best_score = int(config.get_value("scores", "best", 0))
	else:
		best_score = 0
	menu_best_label.text = "BEST: %d M" % best_score
	best_label.text = "BEST  %d" % best_score

func save_best_score() -> void:
	var config := ConfigFile.new()
	config.set_value("scores", "best", best_score)
	config.save(SAVE_PATH)

func _draw() -> void:
	var shake_offset := Vector2.ZERO
	if camera_shake > 0.05:
		shake_offset = Vector2(rng.randf_range(-camera_shake, camera_shake), rng.randf_range(-camera_shake, camera_shake))

	draw_set_transform(shake_offset)
	draw_background()
	draw_bamboo()
	draw_particles()
	draw_set_transform(Vector2.ZERO)

func draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), SKY)

	# Clouds deliberately drift upward to reinforce the climbing motion.
	for cloud in cloud_data:
		var travel := VIEW_SIZE.y + 100.0
		var y: float = fposmod(float(cloud["base_y"]) - world_scroll * float(cloud["speed"]) + 50.0, travel) - 50.0
		var source := Rect2(float(cloud["frame"]) * 16.0, 0.0, 16.0, 16.0)
		var scale_value: float = cloud["scale"]
		var destination := Rect2(float(cloud["x"]), y, 16.0 * scale_value, 16.0 * scale_value)
		draw_texture_rect_region(environment_texture, destination, source)

	# Layered, low-resolution mountains.
	var far_shift := fposmod(world_scroll * 0.035, 96.0)
	for i in range(-1, 5):
		var x := float(i) * 96.0 - far_shift
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, 480.0), Vector2(x + 48.0, 248.0), Vector2(x + 96.0, 480.0)
		]), MOUNTAIN_FAR)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x + 37.0, 300.0), Vector2(x + 48.0, 248.0), Vector2(x + 61.0, 311.0)
		]), SKY_LIGHT)

	var near_shift := fposmod(world_scroll * 0.07, 124.0)
	for i in range(-1, 4):
		var x := float(i) * 124.0 - near_shift
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, 480.0), Vector2(x + 62.0, 315.0), Vector2(x + 124.0, 480.0)
		]), MOUNTAIN_NEAR)

	# Pixel forest silhouettes at the bottom.
	for i in range(18):
		var x := float(i * 19 - 9)
		var height := 31.0 + float((i * 13) % 27)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, 480.0), Vector2(x + 9.0, 480.0 - height), Vector2(x + 18.0, 480.0)
		]), FOREST_LIGHT if i % 2 == 0 else FOREST_DARK)
	draw_rect(Rect2(0.0, 468.0, 320.0, 12.0), FOREST_DARK)

func draw_bamboo() -> void:
	var spacing := BAMBOO_SEGMENT_SIZE.y
	var offset := fposmod(world_scroll, spacing)
	var base_index := floori(world_scroll / spacing)
	var destination_x := BAMBOO_CENTER_X - BAMBOO_SEGMENT_SIZE.x * 0.5

	for local_index in range(-2, 9):
		var y := float(local_index) * spacing + offset
		var world_index := local_index - base_index
		var tile_index := 0
		if posmod(world_index, 6) == 1:
			tile_index = 1
		elif posmod(world_index, 6) == 4:
			tile_index = 2
		var source := Rect2(float(tile_index) * BAMBOO_SOURCE_SIZE.x, 0.0, BAMBOO_SOURCE_SIZE.x, BAMBOO_SOURCE_SIZE.y)
		var destination := Rect2(destination_x, y, BAMBOO_SEGMENT_SIZE.x, BAMBOO_SEGMENT_SIZE.y)
		draw_texture_rect_region(bamboo_texture, destination, source)

func draw_particles() -> void:
	for particle in particles:
		var life_ratio := clampf(float(particle["life"]) / float(particle["max_life"]), 0.0, 1.0)
		var color: Color = particle["color"]
		color.a = life_ratio
		var size := maxf(1.0, float(particle["size"]) * life_ratio)
		var position: Vector2 = particle["position"]
		draw_rect(Rect2(position - Vector2.ONE * size * 0.5, Vector2.ONE * size), color)

func _on_start_pressed() -> void:
	start_game()

func _on_restart_pressed() -> void:
	start_game()

func _on_menu_pressed() -> void:
	show_main_menu()
