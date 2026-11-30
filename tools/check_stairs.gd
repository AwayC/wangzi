extends SceneTree
## 楼梯可走性检查：让玩家沿路线从 1F 走楼梯上到 2F（部分路线一直到顶层 3F），检查最后的高度；
## 另有"台阶"路线：从室外地面走进各楼入口（台基比地面高，靠玩家自动迈台阶）。重建校园（build_campus_v4.py）后跑一遍。
## 用法: $G --headless --path . --script res://tools/check_stairs.gd
## 路线坐标由 tools/blender/campus_arch.py 的 build_stair_flights / build_stair_flights_x 参数算出。

const FLOOR2_Y := 3.65  # 2F 地面高度（0.25 + 3.4）
const FLOOR3_Y := 7.05  # 3F（顶层）地面高度

## 名字 → 路点（x, z），第一个是起点（1F 楼梯口）
const ROUTES := {
	"高三楼南楼梯（西）": [Vector2(109.65, 64.2), Vector2(109.65, 68.1), Vector2(111.55, 68.1), Vector2(111.55, 64.3)],
	"高三楼南楼梯（东）": [Vector2(134.65, 59.8), Vector2(134.65, 63.7), Vector2(136.55, 63.7), Vector2(136.55, 59.9)],
	"高三楼东玻璃楼梯": [Vector2(158.8, 58.3), Vector2(162.85, 58.3), Vector2(162.85, 56.4), Vector2(158.9, 56.4)],
	"萃华楼西楼梯": [Vector2(16.2, 23.7), Vector2(11.6, 23.7), Vector2(11.6, 21.9), Vector2(16.0, 21.9)],
	"萃华楼东玻璃楼梯": [Vector2(41.3, 33.9), Vector2(45.3, 33.9), Vector2(45.3, 31.7), Vector2(41.4, 31.7)],
	# 一直走到顶层：顶层楼梯口的护栏不能挡住从下面上来的那一跑
	"高三楼南楼梯（西）到 3F": [Vector2(109.65, 64.2), Vector2(109.65, 68.1), Vector2(111.55, 68.1), Vector2(111.55, 64.3),
		Vector2(109.65, 64.3), Vector2(109.65, 68.1), Vector2(111.55, 68.1), Vector2(111.55, 64.3)],
	"高三楼东玻璃楼梯到 3F": [Vector2(158.8, 58.3), Vector2(162.85, 58.3), Vector2(162.85, 56.4), Vector2(158.9, 56.4),
		Vector2(158.9, 58.3), Vector2(162.85, 58.3), Vector2(162.85, 56.4), Vector2(158.9, 56.4)],
}

## 室外 → 楼里（台基 / 台阶）：名字 → [路点..., 终点应有的高度]
const ENTRANCES := {
	"高三楼西口": [Vector2(105.5, 62.5), Vector2(110.0, 62.5), 0.25],
	"萃华楼南口": [Vector2(39.8, 38.0), Vector2(39.8, 33.0), 0.25],
	"食堂西门": [Vector2(140.0, 25.1), Vector2(145.0, 25.1), 0.25],
	"食堂南门": [Vector2(157.9, 42.0), Vector2(157.9, 37.0), 0.25],
	"小卖部": [Vector2(151.0, 10.5), Vector2(151.0, 6.0), 0.22],
	"宿舍门厅（西侧卷帘门口）": [Vector2(116.5, 17.5), Vector2(121.5, 17.5), 0.25],
}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await root.get_node("App").wait_ready()
	var level: Node = load("res://scenes/levels/demo/demo_level.tscn").instantiate()
	root.add_child(level)
	await create_timer(0.5).timeout
	var p = level.get_node("Players").get_child(0)
	var fails := 0
	# 门都打开，免得挡路
	for d in level.get("doors"):
		d.set_open(true)
	for i in 30:
		await physics_frame
	var routes := ROUTES.duplicate()
	for k in ENTRANCES:
		routes[k] = ENTRANCES[k].slice(0, ENTRANCES[k].size() - 1)
	for route_name in routes:
		var pts: Array = routes[route_name]
		p.velocity = Vector3.ZERO
		p.global_position = Vector3(pts[0].x, 0.05 if ENTRANCES.has(route_name) else 0.3, pts[0].y)
		await physics_frame
		var ok := true
		for i in range(1, pts.size()):
			var target: Vector2 = pts[i]
			var t := 0.0
			while t < 6.0:
				var cur := Vector2(p.global_position.x, p.global_position.z)
				if cur.distance_to(target) < 0.25:
					break
				var d := target - cur
				p.rotation.y = atan2(-d.x, -d.y)  # 面朝目标（前方 -Z）
				p.scripted_move = Vector2(0, -1)
				await physics_frame
				t += 1.0 / Engine.physics_ticks_per_second
			if t >= 6.0:
				ok = false
				print("  %s：走向第 %d 个路点时卡住，停在 %s" % [route_name, i, p.global_position.snapped(Vector3.ONE * 0.01)])
				break
		p.scripted_move = Vector2.ZERO
		var y: float = p.global_position.y
		var want: float = ENTRANCES[route_name][-1] if ENTRANCES.has(route_name) else (FLOOR3_Y if String(route_name).ends_with("3F") else FLOOR2_Y)
		if ok and absf(y - want) > 0.15:
			ok = false
			print("  %s：走完路线但高度 %.2f，应为 %.2f" % [route_name, y, want])
		print("%s %s（终点 %s）" % ["OK " if ok else "ERR", route_name, p.global_position.snapped(Vector3.ONE * 0.01)])
		if not ok:
			fails += 1
	print("RESULT routes=%d failed=%d" % [routes.size(), fails])
	quit(1 if fails > 0 else 0)
