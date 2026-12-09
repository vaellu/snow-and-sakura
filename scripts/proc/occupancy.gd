## Shared occupancy registry used to stop objects clipping into each other.
## Street furniture, props and tree trunks register a vertical cylinder
## (centre XZ, radius, height span). Later placements ask `is_free()` and move
## or skip themselves; the verify clip audit re-checks every pair.
extends RefCounted

static var items: Array[Dictionary] = []

static func clear() -> void:
	items.clear()

static func add(p: Vector3, r: float, y0: float, y1: float, tag: String) -> void:
	items.append({"p": Vector2(p.x, p.z), "r": r, "y0": y0, "y1": y1, "tag": tag})

## True if a cylinder (p, r, y0..y1) overlaps nothing already registered.
static func is_free(p: Vector3, r: float, y0 := -1.0, y1 := 3.0, margin := 0.04) -> bool:
	var q := Vector2(p.x, p.z)
	for it in items:
		if y1 < it["y0"] or y0 > it["y1"]:
			continue
		if q.distance_to(it["p"]) < r + float(it["r"]) + margin:
			return false
	return true

## True if no registered item with one of `tags` overlaps the cylinder.
static func is_free_of(p: Vector3, r: float, y0: float, y1: float, tags: Array) -> bool:
	var q := Vector2(p.x, p.z)
	for it in items:
		if not tags.has(it["tag"]) or y1 < it["y0"] or y0 > it["y1"]:
			continue
		if q.distance_to(it["p"]) < r + float(it["r"]):
			return false
	return true

## Pairwise overlap report for the clip audit.
static func overlaps(tolerance := 0.01) -> Array:
	var out: Array = []
	for i in items.size():
		var a: Dictionary = items[i]
		for j in range(i + 1, items.size()):
			var b: Dictionary = items[j]
			if float(a["y1"]) < float(b["y0"]) or float(a["y0"]) > float(b["y1"]):
				continue
			var d := (a["p"] as Vector2).distance_to(b["p"])
			if d + tolerance < float(a["r"]) + float(b["r"]):
				out.append([a["tag"], b["tag"], a["p"], snappedf(float(a["r"]) + float(b["r"]) - d, 0.01)])
	return out
