extends Node2D

const GRID_W = 200
const GRID_H = 200
const TILE_SIZE = 4

enum Terrain {WATER, COAST, FOREST, DRY_EARTH, SAVANNA}


const SCHWELLEN = [
	[-0.2, Terrain.WATER],
	[0.1, Terrain.COAST],
	[0.4, Terrain.FOREST],
	[0.7, Terrain.DRY_EARTH],
	[1.1, Terrain.SAVANNA],	
]

@onready var tile_map_islands: TileMapLayer = $TileMapLayer
@onready var tile_map_biome: TileMapLayer = $TileMapLayer2
@onready var player: CharacterBody2D = $Player

@onready var seed_input: LineEdit = $"CanvasLayer/PanelContainer/VBoxContainer/Seed-Zeile/Eingabe-Zeile"
@onready var random_button: Button = $"CanvasLayer/PanelContainer/VBoxContainer/Seed-Zeile/Random-Button"
@onready var generate_button: Button = $"CanvasLayer/PanelContainer/VBoxContainer/Generate-Button"
@onready var frequency_slider: HSlider = $"CanvasLayer/PanelContainer/VBoxContainer/Frequenz-Slider"
@onready var falloff_slider: HSlider = $"CanvasLayer/PanelContainer/VBoxContainer/Falloff-Slider"
@onready var density_slider: HSlider = $"CanvasLayer/PanelContainer/VBoxContainer/Baumdichte-Slider"



@export var falloff_strength: float = 1.0
@export var tree_threshold: float = 0.3
@export var tree_density: float = 0.4


var noise: FastNoiseLite
var tree_noise: FastNoiseLite
var tree_scene: PackedScene = preload("res://Scenes/tree.tscn")
var grid: Array = []

func _ready() -> void:
	noise = FastNoiseLite.new()
	noise.seed = 42
	noise.frequency = 0.05
	
	tree_noise = FastNoiseLite.new()
	tree_noise.seed = noise.seed + 1
	tree_noise.frequency = 0.15
	
		# Slider Setup
	frequency_slider.min_value = 0.01
	frequency_slider.max_value = 0.2
	frequency_slider.step = 0.001
	frequency_slider.value = noise.frequency

	falloff_slider.min_value = 0.0
	falloff_slider.max_value = 2.0
	falloff_slider.step = 0.1
	falloff_slider.value = falloff_strength

	density_slider.min_value = 0.0
	density_slider.max_value = 1.0
	density_slider.step = 0.05
	density_slider.value = tree_density
 
	#Signals
	generate_button.pressed.connect(_on_generate_pressed)
	random_button.pressed.connect(_on_random_pressed)
	frequency_slider.value_changed.connect(_on_frequency_changed)
	falloff_slider.value_changed.connect(_on_falloff_changed)
	density_slider.value_changed.connect(_on_density_changed)
	   
	generate()

func _on_generate_pressed() -> void:
	if seed_input.text != "":
		noise.seed = seed_input.text.to_int()
	generate()

func _on_random_pressed() -> void:
	noise.seed = randi()
	seed_input.text = str(noise.seed)
	generate()

func _on_frequency_changed(value: float) -> void:
	noise.frequency = value
	generate()

func _on_falloff_changed(value: float) -> void:
	falloff_strength = value
	generate()

func _on_density_changed(value: float) -> void:
	tree_density = value
	generate()


func  falloff(x: int, y:int) -> float:
	#Normalisieren auf -1..1
	var nx: float = (float(x) / GRID_W) * 2.0 - 1.0
	var ny: float = (float(y) / GRID_H) * 2.0 - 1.0
	# Euklidische Distanz zur Mitte, auf 0..1 geclampt
	return clamp(sqrt(nx * nx + ny * ny), 0.0, 1.0)

#----------------------------------------------------------
#----------------------------------------------------------
#----------------------------------------------------------
func generate() -> void:
	grid = []
	tile_map_islands.clear()
	tile_map_biome.clear() 
	
	#Pass 1: Water and Coast
	for x in GRID_W:
		grid.append([])
		for y in GRID_H:
			var value: float = noise.get_noise_2d(x, y)
			value -= falloff(x, y) * falloff_strength
			if value < -0.5:
				grid[x].append(Terrain.WATER)
			else:
				grid[x].append(Terrain.COAST)
	force_water_border(2)
	remove_isolated_coast()
				
	#Pass 2: Inland-Biome nur wenn genug Cost-Nachbarn
	for x in GRID_W:
		for y in GRID_H:
			if grid[x][y] != Terrain.COAST:
				continue
			if (count_land_neighbors(x, y) >= 4) and (min_distance_to_water(x, y, 2)):
				var value: float = noise.get_noise_2d(x,y)
				value -= falloff(x,y) * falloff_strength
				grid[x][y] = value_to_terrain_inland(value)
	#Terrain erstellen
	_apply_terrain()
	#Ressourcen erstellen
	spawn_ressources()
	
	move_camera_to_spawn()


func _apply_terrain() -> void:
	#Terrain-Listen aufbauen
	var water_cells: Array[Vector2i] = []
	var coast_cells: Array[Vector2i] = []
	var forest_cells: Array[Vector2i] = []
	var dryearth_cells: Array[Vector2i] = []
	var savanna_cells: Array[Vector2i] = []

	for x in GRID_W:
		for y in GRID_H:
			var coord := Vector2i(x,y)
			match grid[x][y]:
				Terrain.WATER: water_cells.append(coord)
				Terrain.COAST: coast_cells.append(coord)
				Terrain.FOREST: 
					forest_cells.append(coord)
					coast_cells.append(coord)
				Terrain.DRY_EARTH: 
					dryearth_cells.append(coord)
					coast_cells.append(coord)
				Terrain.SAVANNA: 
					savanna_cells.append(coord)
					coast_cells.append(coord)
	
	#Terrain Set 0 (Küste)
	tile_map_islands.set_cells_terrain_connect(water_cells, 0, 1, false)
	tile_map_islands.set_cells_terrain_connect(coast_cells, 0, 0, true)
	#Terrain Set 1 (Inland)
	tile_map_biome.set_cells_terrain_connect(forest_cells, 1, 0, false)
	tile_map_biome.set_cells_terrain_connect(dryearth_cells, 1, 1, false)
	tile_map_biome.set_cells_terrain_connect(savanna_cells, 1, 2, false)
#----------------------------------------------------------
#----------------------------------------------------------
#----------------------------------------------------------

func force_water_border(border: int) -> void:
	for x in GRID_W:
		for y in GRID_H:
			if (x < border) or (x >= GRID_W- border) or (y < border) or (y >= GRID_H - border):
				grid[x][y] = Terrain.WATER

func remove_isolated_coast() -> void:
	for x in GRID_W:
		for y  in GRID_H:
			if grid[x][y] != Terrain.COAST:
				continue
			if not has_nxn_block(x, y, 3):
				grid[x][y] = Terrain.WATER

func check_block(x: int, y: int, start_x: int, start_y: int, size: int) -> bool:
	for dx in size:
		for dy in size:
			var nx = x + start_x + dx
			var ny = y + start_y + dy
			if (nx < 0) or (nx >= GRID_W) or (ny < 0) or (ny >= GRID_H):
				return false
			if grid[nx][ny] == Terrain.WATER:
				return false
	return true

func has_nxn_block(x: int, y: int, size: int) -> bool:
	for start_x in range(-(size - 1), 1):
		for start_y in range(-(size - 1), 1):
			if check_block(x, y, start_x, start_y, size):
				return true
	return false

func min_distance_to_water(x:int, y:int, min_dist: int) -> bool:
	for dx in range(-min_dist, min_dist + 1):
		for dy in range(-min_dist, min_dist + 1):
			var nx: int = x + dx
			var ny: int = y + dy
			if (nx >= 0) and (nx < GRID_W) and (ny >= 0) and (ny < GRID_H):
				if grid[nx][ny] == Terrain.WATER:
					return false
	return true

func count_land_neighbors(x:int, y:int) -> int:
	var count: int = 0
	for offset in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var nx: int = x + offset.x
		var ny: int = y + offset.y
		if (nx >= 0) and (nx < GRID_W) and (ny >= 0) and (ny < GRID_H):
			if grid[nx][ny] != Terrain.WATER:
				count += 1
	return count

func value_to_terrain_inland(value: float) -> Terrain:
	if value < 0.3:
		return Terrain.FOREST
	elif value < 0.6:
		return Terrain.DRY_EARTH
	else:
		return Terrain.SAVANNA
	
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):  #Leertaste
		noise.seed = randi()
		generate()
	if event.is_action_pressed("ui_page_up"):
		$Player/Camera2D.zoom *= 1.5
	if event.is_action_pressed("ui_page_down"):
		$Player/Camera2D.zoom *= 0.8

func spawn_ressources() -> void:
	#Alte Bäume entfernen
	for child in get_children():
		if child.is_in_group("resources"):
			child.queue_free()
	
	for x in GRID_W:
		for y in GRID_H:
			if grid[x][y] != Terrain.FOREST:
				continue
			var cluster_value = tree_noise.get_noise_2d(x,y)
			if cluster_value > tree_threshold and randf() < tree_density:
				var tree = tree_scene.instantiate()
				tree.position = tile_map_islands.map_to_local(Vector2i(x,y))
				tree.add_to_group("resources")
				add_child(tree)

func find_spawn_point() -> Vector2i:
	#Von der Mitte nach außen suchen
	var center := Vector2i(GRID_W/2, GRID_H/2)
	for radius in range(0, GRID_W/2):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				var pos := center + Vector2i(dx, dy)
				if (pos.x < 0) or (pos.x >= GRID_W) or (pos.y < 0) or (pos.y >= GRID_H):
					continue
				if grid[pos.x][pos.x] == Terrain.FOREST:
					return pos
	return center
	
func move_camera_to_spawn() -> void:
	var spawn := find_spawn_point()
	var world_pos := tile_map_islands.map_to_local(spawn)
	player.position = world_pos
