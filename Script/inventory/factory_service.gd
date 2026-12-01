class_name FactoryService
extends RefCounted

const TREES_PATH := "res://conf/factory/merge_trees.json"
const DROP_WEIGHTS := [[100], [40, 60], [20, 50, 30], [10, 30, 40, 20], [5, 15, 35, 30, 15]]

static var _trees: Dictionary = {}


static func get_trees() -> Dictionary:
	if _trees.is_empty():
		var file := FileAccess.open(TREES_PATH, FileAccess.READ)
		if file == null:
			return {}
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			_trees = parsed
	return _trees


static func get_tree_for_item(item_id: String) -> Dictionary:
	for tree in get_trees().values():
		if item_id in tree.get("items", []) or item_id in tree.get("packages", []):
			return tree
	return {}


static func get_path(item_id: String) -> Array:
	var tree := get_tree_for_item(item_id)
	if tree.is_empty():
		return []
	return tree.get("packages", []) if item_id in tree.get("packages", []) else tree.get("items", [])


static func get_remaining_uses(item: Dictionary) -> int:
	var data: Variant = ItemDB.get_item(str(item.get("id", "")))
	if not data is Dictionary or str(data.get("type", "")) != "SUPPLY_PACKAGE":
		return 0
	return int(item.get("uses_remaining", int(data.get("merge_level", 0)) + 5))


static func can_enter_board(inventory: InventorySaveData, item_uid: String) -> bool:
	var item := WarehouseService.get_item_by_uid(inventory, item_uid)
	var item_id := str(item.get("id", ""))
	if item_id.is_empty() or get_tree_for_item(item_id).is_empty():
		return false
	var data: Variant = ItemDB.get_item(item_id)
	if not data is Dictionary:
		return false
	if str(data.get("type", "")) == "SUPPLY_PACKAGE":
		return get_remaining_uses(item) > 0
	return WarehouseService.can_merge_item(item) and not _has_owned_contents(inventory, item_uid)


static func merge(inventory: InventorySaveData, source_position: int, target_position: int) -> Dictionary:
	if source_position == target_position:
		return {}
	var board := FactoryContainer.new(inventory)
	var source := board.get_item(source_position)
	var target := board.get_item(target_position)
	var item_id := str(source.get("id", ""))
	if item_id.is_empty() or item_id != str(target.get("id", "")):
		return {}
	var path := get_path(item_id)
	var level_index := path.find(item_id)
	if level_index < 0 or level_index + 1 >= path.size():
		return {}
	if not WarehouseService.can_merge_item(source) or not WarehouseService.can_merge_item(target):
		return {}
	if bool(source.get("package_opened", false)) or bool(target.get("package_opened", false)):
		return {}
	var source_data: Variant = ItemDB.get_item(item_id)
	if source_data is Dictionary and str(source_data.get("type", "")) == "SUPPLY_PACKAGE":
		var full_uses := int(source_data.get("merge_level", 0)) + 5
		if get_remaining_uses(source) != full_uses or get_remaining_uses(target) != full_uses:
			return {}
	if _has_owned_contents(inventory, str(source.get("uid", ""))) or _has_owned_contents(inventory, str(target.get("uid", ""))):
		return {}
	var result_id := str(path[level_index + 1])
	var result_data: Variant = ItemDB.get_item(result_id)
	if not result_data is Dictionary:
		return {}
	var result := _new_instance(result_id)
	if result.is_empty():
		return {}
	var source_uid := str(source.get("uid", ""))
	var target_uid := str(target.get("uid", ""))
	var retained: Array[Dictionary] = []
	for item in inventory.warehouse_items:
		if str(item.get("uid", "")) not in [source_uid, target_uid]:
			retained.append(item)
	retained.append(result)
	inventory.warehouse_items = retained
	inventory.factory_items.erase(source_position)
	inventory.factory_items[target_position] = result["uid"]
	WarehouseService._touch(inventory)
	return {"item": result, "level": int(result_data.get("merge_level", 1)), "position": target_position}


static func produce(inventory: InventorySaveData, package_position: int) -> Dictionary:
	var board := FactoryContainer.new(inventory)
	var package := board.get_item(package_position)
	var package_id := str(package.get("id", ""))
	var package_data: Variant = ItemDB.get_item(package_id)
	if not package_data is Dictionary or str(package_data.get("type", "")) != "SUPPLY_PACKAGE":
		return {}
	var tree := get_tree_for_item(package_id)
	var package_level := int(package_data.get("merge_level", 0))
	var uses := get_remaining_uses(package)
	if tree.is_empty() or package_level < 1 or package_level > DROP_WEIGHTS.size() or uses <= 0:
		return {}
	var position := _nearest_empty_position(board, package_position)
	if position < 0:
		return {}
	var roll := randi_range(1, 100)
	var product_level := 0
	for weight in DROP_WEIGHTS[package_level - 1]:
		roll -= int(weight)
		if roll <= 0:
			break
		product_level += 1
	var items: Array = tree.get("items", [])
	if product_level >= items.size():
		return {}
	var product := _new_instance(str(items[product_level]))
	if product.is_empty():
		return {}
	var package_index := WarehouseService.get_item_array_index(inventory, str(package.get("uid", "")))
	if package_index < 0:
		return {}
	if uses == 1:
		inventory.warehouse_items.remove_at(package_index)
		inventory.factory_items.erase(package_position)
	else:
		package["uses_remaining"] = uses - 1
		package["package_opened"] = true
		inventory.warehouse_items[package_index] = package
	inventory.warehouse_items.append(product)
	inventory.factory_items[position] = product["uid"]
	WarehouseService._touch(inventory)
	return {"item": product, "position": position, "remaining": uses - 1, "cue": tree.get("produce_sfx", "")}


static func expand_board(inventory: InventorySaveData, columns: int) -> bool:
	var old_columns := maxi(6, inventory.factory_columns)
	if columns <= old_columns:
		return false
	var remapped := {}
	for position in inventory.factory_items:
		var old_position := int(position)
		var row := old_position / old_columns
		var column := old_position % old_columns
		remapped[row * columns + column] = inventory.factory_items[position]
	inventory.factory_items = remapped
	inventory.factory_columns = columns
	WarehouseService._touch(inventory)
	return true


static func _nearest_empty_position(board: FactoryContainer, origin: int) -> int:
	var columns := board.get_columns()
	var origin_row := origin / columns
	var origin_column := origin % columns
	var best_position := -1
	var best_distance := 2147483647
	for position in board.get_capacity():
		if not board.get_item(position).is_empty():
			continue
		var distance := maxi(absi(position / columns - origin_row), absi(position % columns - origin_column))
		if distance < best_distance:
			best_distance = distance
			best_position = position
	return best_position


static func _new_instance(item_id: String) -> Dictionary:
	var data: Variant = ItemDB.get_item(item_id)
	if not data is Dictionary:
		return {}
	var item := {"uid": WarehouseService._make_uid(), "id": item_id, "position": -1}
	var armor_state := WarehouseService.get_armor_state(item)
	if bool(armor_state.get("tracks_armor", false)):
		item["max_armor"] = int(armor_state.get("max_armor", 0))
		item["current_armor"] = int(armor_state.get("current_armor", 0))
	return item


static func _has_owned_contents(inventory: InventorySaveData, item_uid: String) -> bool:
	for loadout in inventory.operator_loadouts.values():
		var backpacks: Dictionary = loadout.get("backpack_items", {})
		if not (backpacks.get(item_uid, {}) as Dictionary).is_empty():
			return true
		var attachments: Dictionary = loadout.get("attachments", {})
		if not (attachments.get(item_uid, {}) as Dictionary).is_empty():
			return true
	return false
