extends CanvasLayer

## 纯展示层。HUD 不持有任何游戏状态：game.gd 通过 set_score / set_lives /
## show_pause / show_result 驱动它显示，HUD 只把用户意图用信号回报给 game.gd。
##
## 本层使用 PROCESS_MODE_ALWAYS（始终处理），所以即使 SceneTree.paused 为 true，
## 它的按钮和 Esc 快捷键依然可以工作。

# ---- 对外信号：全部是"用户想做什么"，由 game.gd 接住并决定怎么处理 ----
signal pause_pressed          # 点了顶栏的暂停按钮
signal resume_pressed         # 点了暂停面板的"继续"
signal restart_pressed        # 点了暂停面板的"重开"
signal menu_pressed           # 点了"返回标题"（暂停面板和结算面板共用）
signal retry_pressed          # 点了结算面板的"再来一局"
signal toggle_pause_requested # 按了 Esc，请求切换暂停状态

# ---- 生命值（爱心）贴图：16x16 像素画，满心 / 空心 ----
const HEART_FULL: Texture2D = preload("res://graphics/ui/heart_full.png")
const HEART_EMPTY: Texture2D = preload("res://graphics/ui/heart_empty.png")

## 爱心原图是 16x16，放在 1280x774 的界面上显示成 2x 左右才看得清，这里取 26x26。
const HEART_DISPLAY_SIZE := Vector2(26, 26)

# ---- 节点引用：顶栏读数、两个全屏遮罩面板、以及受伤红闪层 ----
@onready var _score_value: Label = $TopBar/Row/ScoreBlock/ScoreValue   # 当前用时读数
@onready var _best_value: Label = $TopBar/Row/BestBlock/BestValue      # 历史最佳读数
@onready var _lives_box: HBoxContainer = $TopBar/Row/Lives             # 爱心容器（运行时动态生成）
@onready var _pause_button: Button = $TopBar/Row/PauseButton           # 顶栏暂停按钮
@onready var _pause_overlay: Control = $PauseOverlay                   # 暂停遮罩
@onready var _result_overlay: Control = $ResultOverlay                 # 结算遮罩
@onready var _result_title: Label = $ResultOverlay/Center/Panel/Box/Title        # 结算标题（通关/失败）
@onready var _result_final: Label = $ResultOverlay/Center/Panel/Box/FinalLabel   # 本次用时
@onready var _result_record: Label = $ResultOverlay/Center/Panel/Box/RecordLabel # 历史最佳
@onready var _result_new_record: Label = $ResultOverlay/Center/Panel/Box/NewRecordLabel # "新纪录"标记
@onready var _damage_flash: ColorRect = $DamageFlash                   # 受伤红闪层

## 红闪淡出用的 Tween。缓存起来是为了在连续受伤时先 kill 掉旧动画，避免叠加。
var _flash_tween: Tween

func _ready() -> void:
	# 安装中文字体回退（像素字体只有拉丁字形，中文要靠 Noto 子集兜底）
	UiFont.install()

	# 用匿名函数把按钮的 pressed 转发成本节点的信号，HUD 自己不处理业务逻辑
	_pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	$PauseOverlay/Center/Panel/Box/ResumeButton.pressed.connect(
		func() -> void: resume_pressed.emit()
	)
	$PauseOverlay/Center/Panel/Box/RestartButton.pressed.connect(
		func() -> void: restart_pressed.emit()
	)
	$PauseOverlay/Center/Panel/Box/MenuButton.pressed.connect(
		func() -> void: menu_pressed.emit()
	)
	$ResultOverlay/Center/Panel/Box/RetryButton.pressed.connect(
		func() -> void: retry_pressed.emit()
	)
	$ResultOverlay/Center/Panel/Box/MenuButton.pressed.connect(
		func() -> void: menu_pressed.emit()
	)

	# 初始状态：两个面板都藏起来，读数归零，最佳成绩从存档读一次
	show_pause(false)
	hide_result()
	set_score(0.0)
	set_lives(0, 0)
	refresh_best()

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	# Esc 必须在树被暂停时也能传到 game.gd，这正是它放在"始终处理"的 HUD 层
	# 而不是 game.gd 上的原因。
	# 结算面板开着时不响应 Esc，避免在结算界面上又弹暂停框。
	if _result_overlay.visible:
		return
	toggle_pause_requested.emit()
	get_viewport().set_input_as_handled()

## 刷新顶栏的"用时"读数（秒 → 分:秒.百分秒）
func set_score(seconds: float) -> void:
	_score_value.text = Global.format_time(seconds)

## 刷新顶栏的"最佳"读数；没有记录时显示 "--"
func refresh_best() -> void:
	_best_value.text = Global.format_time(Global.best_time) if Global.has_best() else "--"

## 重建爱心行：先清空旧爱心，再按 maximum 个数生成，前 current 个是满心、其余空心。
func set_lives(current: int, maximum: int) -> void:
	for child in _lives_box.get_children():
		_lives_box.remove_child(child)
		child.queue_free()
	for i in maximum:
		var heart := TextureRect.new()
		heart.texture = HEART_FULL if i < current else HEART_EMPTY
		heart.custom_minimum_size = HEART_DISPLAY_SIZE
		# 忽略贴图原始尺寸，按等比缩放居中，保证爱心不会被拉变形
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		# 爱心只是装饰，不要吃掉鼠标/触摸事件
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lives_box.add_child(heart)

## 显示 / 隐藏暂停面板
func show_pause(visible_now: bool) -> void:
	_pause_overlay.visible = visible_now

## 显示结算面板：标题（通关还是失败）、本次用时、历史最佳、是否破纪录
func show_result(title: String, final_seconds: float, is_record: bool) -> void:
	_result_title.text = title
	_result_final.text = "用时  " + Global.format_time(final_seconds)
	_result_record.text = "最佳  " + (
		Global.format_time(Global.best_time) if Global.has_best() else "--"
	)
	_result_new_record.visible = is_record
	_result_overlay.visible = true
	refresh_best()

## 隐藏结算面板
func hide_result() -> void:
	_result_overlay.visible = false

## 青蛙被撞时全屏扫一层红色。
## Tween 由 HUD（PROCESS_MODE_ALWAYS）创建，所以即使 SceneTree.paused 为 true
## 它照样能淡出——最后一条命结束时正好会进暂停状态并弹出结算面板。
func flash_damage() -> void:
	# 连续受伤时先杀掉上一个 Tween，否则透明度会被两个动画抢着改
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_damage_flash.visible = true
	_damage_flash.modulate = Color(1, 1, 1, 0.55)
	_flash_tween = create_tween()
	# 0.35 秒把透明度从 0.55 淡到 0，然后隐藏节点
	_flash_tween.tween_property(_damage_flash, "modulate:a", 0.0, 0.35)
	_flash_tween.tween_callback(func() -> void: _damage_flash.visible = false)
