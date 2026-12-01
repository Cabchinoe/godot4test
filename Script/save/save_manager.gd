extends Node

const SLOT_COUNT: int = 10
const SAVE_DIR: String = "user://saves/"
const SAVE_FILE: String = "save.res"

var _providers: Array[SaveProvider] = []
var current_data: SaveData = null
var current_slot_id: int = -1

func register_provider(provider: SaveProvider) -> void:
	if _providers.has(provider):
		return
	_providers.append(provider)
	if current_data:
		provider.read_from(current_data)

func unregister_provider(provider: SaveProvider) -> void:
	_providers.erase(provider)

func save(slot_id: int) -> bool:
	var data := current_data if current_data else SaveData.new()
	var previous_slot_id := data.slot_id
	var previous_timestamp := data.timestamp
	data.slot_id = slot_id
	data.timestamp = Time.get_datetime_string_from_system()
	for provider in _providers:
		provider.write_to(data)
	if _write_data(slot_id, data) != OK:
		data.slot_id = previous_slot_id
		data.timestamp = previous_timestamp
		return false
	current_data = data
	current_slot_id = slot_id
	return true

func save_current() -> bool:
	if current_data == null or current_slot_id < 0:
		return false
	current_data.timestamp = Time.get_datetime_string_from_system()
	for provider in _providers:
		provider.write_to(current_data)
	return _write_data(current_slot_id, current_data) == OK


func save_current_or_create() -> bool:
	if current_data == null:
		return false
	if current_slot_id >= 0:
		return save_current()
	for slot_id in SLOT_COUNT:
		if not slot_exists(slot_id):
			return save(slot_id)
	var slot_id := SLOT_COUNT
	while DirAccess.dir_exists_absolute(_get_save_dir().path_join("slot_%d" % slot_id)):
		slot_id += 1
	return save(slot_id)

func load(slot_id: int, force_reload: bool = false) -> SaveData:
	return _load_slot(slot_id, force_reload)

func _load_slot(slot_id: int, force_reload: bool = false) -> SaveData:
	var path = _get_slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return null
	var cache_mode := ResourceLoader.CACHE_MODE_REPLACE if force_reload else ResourceLoader.CACHE_MODE_REUSE
	var data := ResourceLoader.load(path, "", cache_mode) as SaveData
	if data == null:
		return null
	if data.version < SaveData.CURRENT_VERSION:
		data = _migrate(data)
	for provider in _providers:
		provider.read_from(data)
	current_data = data
	current_slot_id = slot_id
	return data

func reload_current() -> SaveData:
	if current_slot_id < 0:
		return current_data
	return _load_slot(current_slot_id, true)

func create_new_game() -> SaveData:
	current_data = SaveData.new()
	current_data.player = PlayerSaveData.new()
	current_data.inventory = InventorySaveData.new()
	current_slot_id = -1
	return current_data

func delete_slot(slot_id: int) -> void:
	var dir_path = _get_save_dir().path_join("slot_%d" % slot_id)
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var dir = DirAccess.open(dir_path)
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			dir.remove(file_name)
			file_name = dir.get_next()
		dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)
	if current_slot_id == slot_id:
		current_data = null
		current_slot_id = -1

func slot_exists(slot_id: int) -> bool:
	return FileAccess.file_exists(_get_slot_path(slot_id))

func list_slots() -> Array:
	var slots: Array = []
	var slot_ids: Array[int] = []
	for slot_id in SLOT_COUNT:
		slot_ids.append(slot_id)
	var extra_ids: Array[int] = []
	var dir := DirAccess.open(_get_save_dir())
	if dir:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while not entry.is_empty():
			if dir.current_is_dir() and entry.begins_with("slot_"):
				var suffix := entry.trim_prefix("slot_")
				if suffix.is_valid_int():
					var extra_id := int(suffix)
					if extra_id >= SLOT_COUNT and str(extra_id) == suffix and slot_exists(extra_id):
						extra_ids.append(extra_id)
			entry = dir.get_next()
		dir.list_dir_end()
	extra_ids.sort()
	slot_ids.append_array(extra_ids)
	for i in slot_ids:
		if slot_exists(i):
			var data = ResourceLoader.load(_get_slot_path(i))
			if data:
				var summary = _build_summary(data)
				slots.append(SlotInfo.new(i, true, data.timestamp, data.days, summary))
			else:
				slots.append(SlotInfo.new(i, false))
		else:
			slots.append(SlotInfo.new(i, false))
	return slots

func has_current_data() -> bool:
	return current_data != null

func _get_slot_path(slot_id: int) -> String:
	return _get_save_dir().path_join("slot_%d" % slot_id).path_join(SAVE_FILE)

func _get_save_dir() -> String:
	return SAVE_DIR

func _migrate(data: SaveData) -> SaveData:
	if data.version < 2:
		if data.player == null:
			data.player = PlayerSaveData.new()
		else:
			data.player.operator_id = "benny"
			data.player.operator_level = clampi(data.player.level, 1, 60)
			data.player.version = PlayerSaveData.CURRENT_VERSION
		data.version = 2
	if data.version < 3:
		if data.player == null:
			data.player = PlayerSaveData.new()
		else:
			var saved_level := data.player.operator_level if data.player.operator_level > 0 else data.player.level
			data.player.operator_level = clampi(saved_level, 1, 60)
			data.player.level = data.player.operator_level
			data.player.version = PlayerSaveData.CURRENT_VERSION
		data.version = 3
	if data.version < 4:
		if data.player == null:
			data.player = PlayerSaveData.new()
		else:
			data.player.version = PlayerSaveData.CURRENT_VERSION
		if data.inventory == null:
			data.inventory = InventorySaveData.new()
		data.version = 4
	if data.version < 5:
		if data.inventory == null:
			data.inventory = InventorySaveData.new()
		data.version = 5
	return data

func _build_summary(data: SaveData) -> Dictionary:
	var summary = {}
	if data.player:
		summary["level"] = data.player.operator_level
	return summary

func _write_data(slot_id: int, data: SaveData) -> Error:
	var path := _get_slot_path(slot_id)
	var result := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if result == OK:
		result = ResourceSaver.save(data, path)
	if result != OK:
		push_error("SaveManager: failed to save %s: %s" % [path, error_string(result)])
	return result
