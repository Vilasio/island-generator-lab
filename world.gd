extends Node2D

@export var fallof_staerke: float = 1.0

const GRID_W = 180
const GRID_H = 180
const TILE_SIZE = 4

enum Terrain {WASSER, SAND, GRAS, BRACHLAND}

const TERRAIN_FARBEN = {
	Terrain.WASSER: Color(0.1,0.3,0.8),
	Terrain.SAND: Color(0.9,0.8,0.5),
	Terrain.GRAS: Color(0.2,0.6,0.2),
	Terrain.BRACHLAND: Color(0.4,0.3,0.2)
}

const SCHWELLEN = [
	[-0.2, Terrain.WASSER],
	[0.1, Terrain.SAND],
	[0.5, Terrain.GRAS],
	[1.1, Terrain.BRACHLAND],	
]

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
	for x in GRID_W:
		grid.append([])
		for y in GRID_H:
			var wert: float = noise.get_noise_2d(x,y)
			wert -= falloff(x, y) * fallof_staerke
			grid[x].append(wert_zu_terrain(wert))
	queue_redraw()
	
func wert_zu_terrain(wert: float) -> Terrain:
	for eintrag in SCHWELLEN:
		if wert < eintrag[0]:
			return eintrag[1]
	return Terrain.BRACHLAND

func _draw() -> void:
	for x in GRID_W:
		for y in GRID_H:
			var farbe: Color = TERRAIN_FARBEN[grid[x][y]]
			draw_rect(Rect2(x * TILE_SIZE, y * TILE_SIZE, TILE_SIZE, TILE_SIZE), farbe)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):  #Leertaste
		noise.seed = randi()
		generate()
