class_name FactoryContainer
extends ItemContainer


func get_item(position: int) -> Dictionary:
	return WarehouseService.get_item_by_uid(inventory, str(inventory.factory_items.get(position, "")))


func get_capacity() -> int:
	return get_columns() * get_columns()


func get_columns() -> int:
	return maxi(6, inventory.factory_columns)


func can_accept(item_uid: String, position: int) -> bool:
	return can_accept_replacing(item_uid, position) and get_item(position).is_empty()


func can_accept_replacing(item_uid: String, position: int) -> bool:
	return position >= 0 and position < get_capacity() and FactoryService.can_enter_board(inventory, item_uid)


func insert(item_uid: String, position: int) -> bool:
	if not can_accept(item_uid, position):
		return false
	inventory.factory_items[position] = item_uid
	WarehouseService._touch(inventory)
	return true


func remove(position: int) -> String:
	var item_uid := str(inventory.factory_items.get(position, ""))
	if item_uid.is_empty():
		return ""
	inventory.factory_items.erase(position)
	WarehouseService._touch(inventory)
	return item_uid


func swap(source_position: int, target_position: int) -> bool:
	if source_position == target_position or target_position < 0 or target_position >= get_capacity():
		return false
	var source_uid := str(inventory.factory_items.get(source_position, ""))
	if source_uid.is_empty() or not can_accept_replacing(source_uid, target_position):
		return false
	var target_uid := str(inventory.factory_items.get(target_position, ""))
	if not target_uid.is_empty() and not can_accept_replacing(target_uid, source_position):
		return false
	inventory.factory_items[target_position] = source_uid
	if target_uid.is_empty():
		inventory.factory_items.erase(source_position)
	else:
		inventory.factory_items[source_position] = target_uid
	WarehouseService._touch(inventory)
	return true
