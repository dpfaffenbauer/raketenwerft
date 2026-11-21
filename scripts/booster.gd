extends "res://scripts/vessel.gd"
## Die erste Stufe der Falcon nach der Stufentrennung (SpaceX-Modus): fliegt allein weiter, ohne Kapsel obendrauf.
## Mit Gitterflossen (mehr Luftwiderstand, zum Lenken) und Landebeinen; die Modelle kommen aus spacex_gfx.gd.

const G := preload("res://scripts/spacex_gfx.gd")
const CD_FINS := 5.0     # Luftwiderstand (m²) mit ausgeklappten Gitterflossen – die Stufe fällt mit dem Triebwerk voran

var fins_out := 0.0      # 0 = angeklappt … 1 = ausgeklappt
var legs_out := 0.0
var fin_pivots: Array = []
var legs: Array = []
var puffs: Array = []    # Kaltgasdüsen

func _init(d: Dictionary, parent: Node3D) -> void:
	super(d, parent)
	cap.visible = false   # keine Kapsel: die Stufe endet oben am schwarzen Zwischenring
	relayout()
	var sg: Node3D = stage_nodes[0]
	G.paint_falcon(stage_nodes)
	fin_pivots = G.add_grid_fins(sg)
	legs = G.add_legs(sg)
	puffs = G.add_cold_gas(sg, st[0].h - 0.9)

func height() -> float:
	var hh := 0.0
	for i in range(s, st.size()):
		hh += st[i].h
	return hh

func mass() -> float:
	var mm := 0.0
	for i in range(s, st.size()):
		mm += st[i].dry + st[i].fuel
	return mm * 1000.0

func cd_a() -> float:
	var base := 0.4 * PI * Parts.RC * Parts.RC
	return lerpf(base, CD_FINS, fins_out) + legs_out * 0.6

func dv_left() -> float:
	var sd: Dictionary = st[0]
	return sd.e.isp_vac * P.G0 * log((sd.dry + sd.fuel) / sd.dry)

func set_fins(k: float) -> void:
	fins_out = clampf(k, 0.0, 1.0)
	G.set_fins(fin_pivots, fins_out)

func set_legs(k: float) -> void:
	legs_out = clampf(k, 0.0, 1.0)
	G.set_legs(legs, legs_out)

func cold_gas(on: bool) -> void:
	for p in puffs:
		if is_instance_valid(p):
			p.emitting = on
