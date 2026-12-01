class_name FactoryScreen
extends BaseStorageScreen

var inventory: InventorySaveData
var _warehouse_grid: InventoryGrid
var _factory_grid: InventoryGrid
var _warehouse_slots: Array[InventorySlot] = []
var _factory_slots: Array[InventorySlot] = []
var _warehouse_capacity: Label
var _factory_capacity: Label
var _status: Label
var _path_title: Label
var _path_content: VBoxContainer
var _filter: OptionButton
var _filter_type := ""
var _selected_uid := ""
var _transfer_policy := TransferPolicy.new()


func _ready() -> void:
	if SaveManager.current_data == null:
		SaveManager.create_new_game()
	if SaveManager.current_data.player == null:
		SaveManager.current_data.player = PlayerSaveData.new()
	inventory = WarehouseService.ensure_data(SaveManager.current_data)
	_transfer_policy.configure({
		"warehouse": {"*": [{"target": "factory"}]},
		"factory": {"*": [{"target": "warehouse"}]},
	})
	_build_layout()
	_refresh()


func _exit_tree() -> void:
	persist_storage()


func _build_layout() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color(0.012, 0.035, 0.06)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)
	var header := HBoxContainer.new()
	page.add_child(header)
	var title := _label("工厂 · 物资生产", 29)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var back := Button.new()
	back.text = "返回指挥中心"
	back.custom_minimum_size = Vector2(150, 42)
	back.pressed.connect(return_to_command_center)
	header.add_child(back)
	var orders := _panel()
	orders.custom_minimum_size = Vector2(0, 90)
	page.add_child(orders)
	var order_content := VBoxContainer.new()
	orders.add_child(order_content)
	order_content.add_child(_label("生产订单", 19))
	order_content.add_child(_label("订单交付区域 · 后续开放", 14, Color(0.48, 0.63, 0.71)))
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	page.add_child(body)
	var warehouse_panel := _panel()
	warehouse_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(warehouse_panel)
	var warehouse_content := VBoxContainer.new()
	warehouse_content.add_theme_constant_override("separation", 8)
	warehouse_panel.add_child(warehouse_content)
	var warehouse_header := HBoxContainer.new()
	warehouse_content.add_child(warehouse_header)
	var warehouse_title := _label("仓库", 22)
	warehouse_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	warehouse_header.add_child(warehouse_title)
	_warehouse_capacity = _label("", 15)
	warehouse_header.add_child(_warehouse_capacity)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 10)
	warehouse_content.add_child(controls)
	_filter = OptionButton.new()
	_filter.add_item("全部品类")
	for item_type in ItemDB.VALID_TYPES:
		_filter.add_item(str(ItemDB.VALID_TYPES[item_type]))
	_filter.item_selected.connect(_on_filter_selected)
	controls.add_child(_filter)
	var organize := Button.new()
	organize.text = "自动整理"
	organize.pressed.connect(_on_organize)
	controls.add_child(organize)
	_warehouse_grid = _make_grid(warehouse_content)
	_warehouse_grid.columns = WarehouseService.get_grid_columns(inventory)
	_warehouse_grid.gap_dropped.connect(_on_gap_dropped.bind("warehouse"))
	var factory_panel := _panel()
	factory_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(factory_panel)
	var factory_content := VBoxContainer.new()
	factory_content.add_theme_constant_override("separation", 8)
	factory_panel.add_child(factory_content)
	var factory_header := HBoxContainer.new()
	factory_content.add_child(factory_header)
	var factory_title := _label("生产区", 22)
	factory_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	factory_header.add_child(factory_title)
	_factory_capacity = _label("", 15)
	factory_header.add_child(_factory_capacity)
	factory_content.add_child(_label("右键资源包产出；左键双击转移；拖拽相同物品合成", 14, Color(0.48, 0.63, 0.71)))
	_factory_grid = _make_grid(factory_content)
	_factory_grid.gap_dropped.connect(_on_gap_dropped.bind("factory"))
	var path_panel := _panel()
	path_panel.custom_minimum_size = Vector2(0, 145)
	factory_content.add_child(path_panel)
	_path_content = VBoxContainer.new()
	_path_content.add_theme_constant_override("separation", 5)
	path_panel.add_child(_path_content)
	_path_title = _label("选择物资，查看合成路径", 17)
	_path_content.add_child(_path_title)
	_status = _label("", 14, Color(0.92, 0.76, 0.39))
	page.add_child(_status)


func _make_grid(parent: Control) -> InventoryGrid:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var grid := InventoryGrid.new()
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(grid)
	return grid


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.09, 0.13, 0.98)
	style.border_color = Color(0.2, 0.46, 0.58, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _label(value: String, font_size: int, color: Color = Color(0.86, 0.96, 1.0)) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _refresh() -> void:
	_refresh_warehouse()
	_refresh_factory()
	_refresh_path()


func _ensure_slots(grid: InventoryGrid, slots: Array[InventorySlot], count: int, area: String) -> void:
	while slots.size() < count:
		var slot := InventorySlot.new()
		slot.show_empty_border = true
		slot.suppress_double_click_activation = true
		slot.slot_activated.connect(_on_slot_activated.bind(area))
		slot.item_double_clicked.connect(_on_item_double_clicked.bind(area))
		slot.item_dropped.connect(_on_item_dropped.bind(area))
		slot.drag_started.connect(_on_drag_started)
		if area == "factory":
			slot.item_right_clicked.connect(_on_factory_item_right_clicked)
		grid.add_child(slot)
		slots.append(slot)
	while slots.size() > count:
		var slot: InventorySlot = slots.pop_back()
		grid.remove_child(slot)
		slot.queue_free()


func _refresh_warehouse() -> void:
	var capacity := WarehouseService.get_grid_capacity(inventory)
	_ensure_slots(_warehouse_grid, _warehouse_slots, capacity, "warehouse")
	var positions := WarehouseService.get_warehouse_position_index(inventory)
	var filtered: Array[Dictionary] = []
	if not _filter_type.is_empty():
		for position in range(capacity):
			var item := WarehouseService.get_item_by_uid(inventory, str(positions.get(position, "")))
			var data: Variant = ItemDB.get_item(str(item.get("id", "")))
			if data is Dictionary and str(data.get("type", "")) == _filter_type:
				filtered.append(item)
	for position in capacity:
		var item := WarehouseService.get_item_by_uid(inventory, str(positions.get(position, "")))
		var actual_position := position
		if not _filter_type.is_empty():
			item = filtered[position] if position < filtered.size() else {}
			actual_position = int(item.get("position", -1))
		_warehouse_slots[position].configure(actual_position, item, str(item.get("uid", "")) == _selected_uid)
	_warehouse_capacity.text = "%d / %d" % [positions.size(), capacity]


func _refresh_factory() -> void:
	var board := FactoryContainer.new(inventory)
	var capacity := board.get_capacity()
	_factory_grid.columns = board.get_columns()
	_ensure_slots(_factory_grid, _factory_slots, capacity, "factory")
	for position in capacity:
		var item := board.get_item(position)
		_factory_slots[position].configure(position, item, str(item.get("uid", "")) == _selected_uid)
		if str(_factory_slots[position].item_data.get("type", "")) == "SUPPLY_PACKAGE":
			_factory_slots[position].tooltip_text += "\n右键：产出物资"
	_factory_capacity.text = "%d × %d  ·  %d / %d" % [board.get_columns(), board.get_columns(), inventory.factory_items.size(), capacity]


func _refresh_path() -> void:
	for child in _path_content.get_children():
		if child != _path_title:
			_path_content.remove_child(child)
			child.queue_free()
	var item := WarehouseService.get_item_by_uid(inventory, _selected_uid)
	var item_id := str(item.get("id", ""))
	var tree := FactoryService.get_tree_for_item(item_id)
	if tree.is_empty():
		_path_title.text = "选择物资，查看合成路径"
		return
	var data: Dictionary = ItemDB.get_item(item_id)
	_path_title.text = "%s · %s" % [tree.get("name", ""), data.get("name", "")]
	if str(data.get("type", "")) == "SUPPLY_PACKAGE":
		_path_title.text += "  ·  剩余 %d 次" % FactoryService.get_remaining_uses(item)
		var location := WarehouseService.get_item_location(inventory, _selected_uid)
		if location != null and location.container_id == ItemLocation.FACTORY:
			_path_title.text += "  ·  右键产出"
		_add_path_row("物资包", tree.get("packages", []), item_id)
		_add_path_row("产物", tree.get("items", []), "")
	else:
		_add_path_row("产物", tree.get("items", []), item_id)


func _add_path_row(title: String, path: Array, selected_id: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	_path_content.add_child(row)
	var label := _label(title, 13)
	label.custom_minimum_size = Vector2(48, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	for item_id in path:
		var data: Variant = ItemDB.get_item(str(item_id))
		if not data is Dictionary:
			continue
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(49, 49)
		icon.texture = load(str(data.get("icon", "")))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = "%s · Lv%d" % [data.get("name", ""), data.get("merge_level", 0)]
		icon.modulate = Color.WHITE if selected_id.is_empty() or str(item_id) == selected_id else Color(0.58, 0.65, 0.7)
		row.add_child(icon)


func _on_slot_activated(_position: int, item_uid: String, _area: String) -> void:
	_selected_uid = item_uid
	_refresh()


func _on_factory_item_right_clicked(item_uid: String, _screen_position: Vector2) -> void:
	var location := WarehouseService.get_item_location(inventory, item_uid)
	if location == null or location.container_id != ItemLocation.FACTORY:
		return
	var item := WarehouseService.get_item_by_uid(inventory, item_uid)
	var data: Variant = ItemDB.get_item(str(item.get("id", "")))
	if not data is Dictionary or str(data.get("type", "")) != "SUPPLY_PACKAGE":
		return
	_selected_uid = item_uid
	var result := FactoryService.produce(inventory, location.position)
	if result.is_empty():
		_show_error("无法产出：生产区已满或资源包不可用。")
	else:
		UiSfx.play(StringName(str(result.get("cue", ""))))
		_status.text = "已产出 %s；资源包剩余 %d 次。" % [ItemDB.get_item(str(result["item"]["id"])).get("name", ""), result["remaining"]]
		if int(result["remaining"]) == 0 and _selected_uid == item_uid:
			_selected_uid = str(result["item"]["uid"])
		_save_change()
	_refresh()


func _on_drag_started(data: Dictionary) -> void:
	var item_uid := str(data.get("uid", ""))
	_selected_uid = item_uid
	_refresh()


func _on_item_double_clicked(item_uid: String, area: String) -> void:
	var source := WarehouseService.get_item_location(inventory, item_uid)
	if source == null or str(source.container_id) != area:
		return
	_selected_uid = item_uid
	if area == "warehouse" and not FactoryService.can_enter_board(inventory, item_uid):
		_show_error("该物品不能放入生产区。")
		_refresh()
		return
	var item := WarehouseService.get_item_by_uid(inventory, item_uid)
	var data: Variant = ItemDB.get_item(str(item.get("id", "")))
	var item_type := str(data.get("type", "")) if data is Dictionary else ""
	for rule in _transfer_policy.get_double_click_targets(area, item_type):
		var target_area := str(rule.get("target", ""))
		var position := _first_empty_position(target_area)
		if position < 0:
			_show_error("生产区已满。" if target_area == "factory" else "仓库已满。")
			_refresh()
			return
		var target := ItemLocation.factory(position) if target_area == "factory" else ItemLocation.warehouse(position)
		if WarehouseService.transfer_item(inventory, source, target):
			_status.text = "物品已移入生产区。" if target_area == "factory" else "物品已移回仓库。"
			_save_change()
		else:
			_show_error("无法移动该物品。")
		_refresh()
		return


func _first_empty_position(area: String) -> int:
	if area == "factory":
		var board := FactoryContainer.new(inventory)
		for position in board.get_capacity():
			if board.get_item(position).is_empty():
				return position
	elif area == "warehouse":
		var occupied := WarehouseService.get_warehouse_position_index(inventory)
		for position in WarehouseService.get_grid_capacity(inventory):
			if not occupied.has(position):
				return position
	return -1


func _show_error(message: String) -> void:
	_status.text = message
	UiSfx.play(&"ui_error")


func _on_item_dropped(data: Dictionary, target_uid: String, target_position: int, area: String) -> void:
	var source_uid := str(data.get("uid", ""))
	var source := WarehouseService.get_item_location(inventory, source_uid)
	if source == null or source.container_id not in [ItemLocation.WAREHOUSE, ItemLocation.FACTORY] or target_position < 0:
		return
	_selected_uid = source_uid
	if area == "warehouse" and not _filter_type.is_empty():
		_show_error("请先切换到全部品类，再移动到仓库。")
		_refresh()
		return
	var target := ItemLocation.factory(target_position) if area == "factory" else ItemLocation.warehouse(target_position)
	if source.matches(target):
		_refresh()
		return
	if target.container_id == ItemLocation.FACTORY and not FactoryService.can_enter_board(inventory, source_uid):
		_show_error("该物品不能放入生产区。")
		_refresh()
		return
	if source.container_id == ItemLocation.FACTORY and target.container_id == ItemLocation.WAREHOUSE \
			and not target_uid.is_empty() and not FactoryService.can_enter_board(inventory, target_uid):
		_show_error("目标物品不能放入生产区，无法交换。")
		_refresh()
		return
	if source.container_id == ItemLocation.FACTORY and target.container_id == ItemLocation.FACTORY and not target_uid.is_empty():
		var source_item := WarehouseService.get_item_by_uid(inventory, source_uid)
		var target_item := WarehouseService.get_item_by_uid(inventory, target_uid)
		if str(source_item.get("id", "")) == str(target_item.get("id", "")):
			var result := FactoryService.merge(inventory, source.position, target_position)
			if result.is_empty():
				_show_error("无法合成：已达最高级、物品受损、资源包已开启或背包中有物品。")
				_refresh()
				return
			_selected_uid = str(result["item"]["uid"])
			UiSfx.play(StringName("item_merge_lv%d" % int(result["level"])))
			_status.text = "合成成功。"
			_save_change()
			_refresh()
			return
	if WarehouseService.transfer_item(inventory, source, target):
		_selected_uid = source_uid
		_status.text = "物品已移动。"
		_save_change()
		_refresh()
	else:
		_show_error("无法移动该物品。")
		_refresh()


func _on_gap_dropped(data: Dictionary, area: String) -> void:
	var slots := _factory_slots if area == "factory" else _warehouse_slots
	var mouse := get_viewport().get_mouse_position()
	var nearest: InventorySlot = null
	var distance := INF
	for slot in slots:
		var current := slot.get_global_rect().get_center().distance_squared_to(mouse)
		if current < distance:
			distance = current
			nearest = slot
	if nearest != null:
		_on_item_dropped(data, nearest.item_uid, nearest.position_index, area)


func _on_filter_selected(index: int) -> void:
	var keys := ItemDB.VALID_TYPES.keys()
	_filter_type = "" if index == 0 else str(keys[index - 1])
	_refresh_warehouse()


func _on_organize() -> void:
	WarehouseService.organize(inventory)
	_status.text = "仓库已整理。"
	_save_change()
	_refresh()


func _save_change() -> void:
	if not SaveManager.save_current_or_create():
		_status.text += " 未能写入存档，本次变更暂存于内存；请检查日志。"
