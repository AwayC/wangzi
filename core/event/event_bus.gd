extends Node
## 全局事件总线（autoload "Events"）。
## 所有“跨系统”的事件都在这里集中声明成强类型信号：发送方 Events.xxx.emit(...)，接收方 Events.xxx.connect(...)。
## 不用字符串事件名，拼错会直接编译报错。系统内部的事件用该系统自己的信号，不要放这里。
##
## 新增事件的写法（业务层按需添加，并写清楚参数含义）：
##   ## 某学生被老师抓到（student: 学生节点，teacher: 老师节点）
##   signal student_caught(student: Node, teacher: Node)
##
## 当前框架层只定义与业务无关的通用事件。

const SERVICE_DEPS: Array[StringName] = []

## 游戏暂停状态变化
signal pause_changed(paused: bool)
## 界面提示文字（任何系统都可以发，HUD / Toast 负责显示）
signal notice(text: String)
## 世界里发出了一个噪声（供保安等 AI 的听觉用，FW-10）。
## position: 声源位置；loudness: 能被听到的最远距离（米）；source: 发出噪声的节点（可为 null）。
## 联机时只在房主端处理（AI 只在房主端运行）。
signal noise_made(position: Vector3, loudness: float, source: Node)
## 场景切换完成（address: 新场景的地址，直接传 PackedScene 时为空）
signal scene_changed(address: String)
## 时间轴到点的定时事件（id: 事件表 data/defs/timeline/*.tres 里的 id，如 &"evening_study"、&"content_update"）。
## 两端各自按同步的钟点触发；跳钟点时中间的事件按顺序补发。改世界状态的接收方自己判断房主。
signal timeline_event(id: StringName)


func setup() -> void:
	pass
