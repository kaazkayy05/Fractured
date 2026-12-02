extends Node
## Dev probe: for each room exit, cast rays outward through the doorway at several heights and report
## whether the collision has an opening, and how far until something solid.

const EXITS := [
	["N1_ResearchFacility", Vector3(0, -9, 0), Vector3(0, -1, 0)],
	["N1_ResearchFacility", Vector3(14, -7, 0), Vector3(1, 0, 0)],
	["V1_ReclaimedResearchFacility", Vector3(0, -9, 0), Vector3(0, -1, 0)],
	["V1_ReclaimedResearchFacility", Vector3(14, -7, 0), Vector3(1, 0, 0)],
	["N2_TransitStation", Vector3(18, -7, 0), Vector3(1, 0, 0)],
	["N2_TransitStation", Vector3(-18, 7, 0), Vector3(-1, 0, 0)],
	["V2_FloodedTransitStation", Vector3(18, -7, 0), Vector3(1, 0, 0)],
	["V2_FloodedTransitStation", Vector3(-18, 7, 0), Vector3(-1, 0, 0)],
	["N3_ResidentialAtrium", Vector3(0, -11, 0), Vector3(0, -1, 0)],
	["N3_ResidentialAtrium", Vector3(-15, -1, 0), Vector3(-1, 0, 0)],
	["V3_SurvivorSanctuary", Vector3(0, -11, 0), Vector3(0, -1, 0)],
	["V3_SurvivorSanctuary", Vector3(-15, -1, 0), Vector3(-1, 0, 0)],
	["N4_CanalMarket", Vector3(-18, 6.5, 0), Vector3(-1, 0, 0)],
	["N4_CanalMarket", Vector3(18, -6.2, 0), Vector3(1, 0, 0)],
	["R1_ReactorControlHall", Vector3(-12, -3, 0), Vector3(-1, 0, 0)],
	["R1_ReactorControlHall", Vector3(12, -3, 0), Vector3(1, 0, 0)],
	["R2_TurbineChasm", Vector3(-20, 0, 0), Vector3(-1, 0, 0)],
	["R2_TurbineChasm", Vector3(20, 0, 0), Vector3(1, 0, 0)],
	["R3_ConvergenceChamber", Vector3(-13.86, 0, 0), Vector3(-1, 0, 0)],
]


func _ready() -> void:
	var x := 0.0
	var rooms := {}
	for e in EXITS:
		if not rooms.has(e[0]):
			var r := (load("res://export/Fractured_%s.glb" % e[0]) as PackedScene).instantiate() as Node3D
			r.position = Vector3(x, 0, 0)
			x += 200.0
			add_child(r)
			rooms[e[0]] = r
	for i in 3:
		await get_tree().physics_frame
	var space := get_viewport().world_3d.direct_space_state
	for e in EXITS:
		var room: Node3D = rooms[e[0]]
		var p := room.position + Palette.bl(e[1].x, e[1].y, e[1].z)
		var d := Palette.bl(e[2].x, e[2].y, e[2].z)
		var start := p - d * 3.0
		var out := []
		for h in [0.5, 1.2, 2.0, 2.8]:
			var q := PhysicsRayQueryParameters3D.create(start + Vector3(0, h, 0), start + Vector3(0, h, 0) + d * 12.0)
			var hit := space.intersect_ray(q)
			out.append("h%.1f:%s" % [h, ("%.2f" % (hit.position - start).dot(d)) if hit else "open"])
		# lateral width of the doorway at 1.2 m
		var side := d.cross(Vector3.UP)
		var w := []
		for s in [-1.0, 1.0]:
			var q2 := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p + Vector3(0, 1.2, 0) + side * s * 6.0)
			var h2 := space.intersect_ray(q2)
			w.append("%.2f" % (h2.position - p).length() if h2 else "6+")
		# floor just outside
		var q3 := PhysicsRayQueryParameters3D.create(p + d * 1.0 + Vector3(0, 2, 0), p + d * 1.0 + Vector3(0, -3, 0))
		var h3 := space.intersect_ray(q3)
		print("DOOR %-30s %s  fwd[%s]  side[%s]  floorOut=%s" % [e[0], e[1], " ".join(out), ",".join(w), ("%.2f" % h3.position.y) if h3 else "none"])
	get_tree().quit()
