class_name NpcState
extends State
## NPC 行为状态基类：State + 方便取 NPC 身体和感知。只在房主端运行（NpcDirector 在客户端关掉状态机）。

var npc: Npc:
	get:
		return machine.get_parent() as Npc

var senses: NpcPerception:
	get:
		return npc.senses


## 调试显示用的一句话（当前在干什么）
func debug_text() -> String:
	return String(name)
