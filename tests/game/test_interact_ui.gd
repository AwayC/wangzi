extends TestCase
## 准星对准时的描边（InteractHighlight）和交互提示（InteractPrompt）。


class Stub extends Node3D:
	var part: Node3D

	func highlight_target() -> Node:
		return part


func _mesh() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	return mi


func test_highlight_outlines_target_meshes() -> void:
	var hl := InteractHighlight.new()
	add_node(hl)
	var stub := Stub.new()
	var part := _mesh()
	var child := _mesh()
	part.add_child(child)
	var other := _mesh()
	stub.add_child(part)
	stub.add_child(other)
	stub.part = part
	add_node(stub)
	hl.set_target(stub)
	var got := hl.outlined_meshes()
	check(got.has(part) and got.has(child), "描 highlight_target 返回的节点和它下面的网格")
	check(not got.has(other), "可交互物的其他网格不描")
	check(part.material_overlay != null, "原网格挂写模板的 overlay")
	var shell := part.get_node_or_null(NodePath(InteractHighlight.SHELL_NAME)) as MeshInstance3D
	check(shell != null, "原网格下加了描边外壳")
	eq(hl.color(), InteractHighlight.COLOR_READY, "能操作时描主题色")
	hl.set_target(stub, false)
	eq(hl.color(), InteractHighlight.COLOR_BLOCKED, "不能操作时描灰色")
	eq(hl.outlined_meshes().size(), 2, "只换颜色时不重建")
	hl.set_target(null)
	eq(hl.outlined_meshes().size(), 0, "移开准星后清掉描边")
	check(part.material_overlay == null, "清掉 overlay")
	var plain := Node3D.new()
	var pm := _mesh()
	plain.add_child(pm)
	add_node(plain)
	hl.set_target(plain)
	check(hl.outlined_meshes().has(pm), "没有 highlight_target 时描可交互物自己")
	hl.clear()


func test_smooth_mesh_welds_normals() -> void:
	var box := BoxMesh.new()
	var sm := InteractHighlight.smooth_mesh(box)
	var a := sm.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var by_pos := {}
	var ok := true
	for i in verts.size():
		var k := Vector3i((verts[i] * 1000.0).round())
		if by_pos.has(k) and not (by_pos[k] as Vector3).is_equal_approx(normals[i]):
			ok = false
		by_pos[k] = normals[i]
	check(ok, "同一位置的顶点法线一致（转角外推时面不会分开）")
	var corner := Vector3(0.5, 0.5, 0.5)
	for i in verts.size():
		if verts[i].is_equal_approx(corner):
			check(normals[i].is_equal_approx(corner.normalized()), "盒子转角的法线指向对角线")
			break
	check(InteractHighlight.smooth_mesh(box) == sm, "同一个 Mesh 只生成一次")


func test_prompt_show_hide() -> void:
	var ui := InteractPrompt.new()
	add_node(ui)
	ui.show_prompt("开门", true)
	eq(ui.text(), "开门", "显示提示文字")
	check(ui.is_available(), "能操作")
	ui.show_prompt("锁着", false)
	check(not ui.is_available(), "锁着时标记为不能操作（不显示按键）")
	ui.show_prompt("起身", true, true)
	check(ui.is_corner(), "坐着时的起身提示放左下角")
	ui.show_prompt("")
	eq(ui.text(), "", "移开准星后隐藏")


func test_locked_door_not_available() -> void:
	var d := Door.new()
	d.lock = "key_small_lab"
	var p := PlayerController.new()
	check(not d.interact_available(p), "锁死的门提示不能操作")
	d.lock = ""
	check(d.interact_available(p), "没锁的门能操作")
	d.free()
	p.free()
