extends Node2D

const GRID_W = 80
const GRID_H = 60
const TILE_SIZE = 4

enum Terrain {WATER, COAST, FOREST, DRY_EARTH, SAVANNA}


const SCHWELLEN = [
	[-0.2, Terrain.WATER],
	[0.1, Terrain.COAST],
	[0.4, Terrain.FOREST],
	[0.7, Terrain.DRY_EARTH],
	[1.1, Terrain.SAVANNA],	
]

@onready var tile_map: TileMapLayer = $TileMapLayer
@export var fallof_staerke: float = 1.0

var noise: FastNoiseLite
var grid: Array = []

func _ready() -> void:
	noise = FastNoiseLite.new()
	noise.seed = 42
	noise.frequency = 0.05
	generate()

func  falloff(x: int, y:int) -> float:
	#Normalisieren auf -1..1
	var nx: float = (float(x) / GRID_W) * 2.0 - 1.0
	var ny: float = (float(y) / GRID_H) * 2.0 - 1.0
	# Euklidische Distanz zur Mitte, auf 0..1 geclampt
	return clamp(sqrt(nx * nx + ny * ny), 0.0, 1.0)

func generate() -> void:
	grid = []
	tile_map.clear()
	
	#Grid befüllen
	for x in GRID_W:
		grid.append([])
		for y in GRID_H:
			var wert: float = noise.get_noise_2d(x,y)
			wert -= falloff(x, y) * fallof_staerke
			grid[x].append(wert_zu_terrain(wert))
			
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
				Terrain.FOREST: forest_cells.append(coord)
				Terrain.DRY_EARTH: dryearth_cells.append(coord)
				Terrain.SAVANNA: savanna_cells.append(coord)
	
	#Terrain Set 0 (Küste)
	tile_map.set_cells_terrain_connect(water_cells, 0, 1, true)
	tile_map.set_cells_terrain_connect(coast_cells, 0, 0, true)
	
	#Terrain Set 1 (Inland)
	tile_map.set_cells_terrain_connect(forest_cells, 1, 0, true)
	tile_map.set_cells_terrain_connect(dryearth_cells, 1, 1, true)
	tile_map.set_cells_terrain_connect(savanna_cells, 1, 1, true)
	
	
func wert_zu_terrain(wert: float) -> Terrain:
	for eintrag in SCHWELLEN:
		if wert < eintrag[0]:
			return eintrag[1]
	return Terrain.SAVANNA


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):  #Leertaste
		noise.seed = randi()
		generate()
	if event.is_action_pressed("primary_action"):
		$Player/Camera2D.zoom *= 3
	if event.is_action_pressed("ui_page_down"):
		$Player/Camera2D.zoom *= 0.8
