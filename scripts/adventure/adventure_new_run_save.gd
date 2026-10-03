extends RefCounted
class_name AdventureNewRunSave

# 仅用于已确认的新冒险：先写好新文件，再暂存旧文件，提交后删除旧进度。
# 普通自动保存不走此入口，仍保留版本保护与当前冒险的备份轮换。
static func replace(store: AdventureSaveStore, contents: String) -> Error:
	store.cleanup_message = ""
	var staged := store.save_path + ".new_run"
	while FileAccess.file_exists(staged) or DirAccess.dir_exists_absolute(staged):
		staged += "_"
	var error := _write_verified(staged, contents)
	if error != OK:
		_discard_stage(staged)
		return error
	var moved := {}
	for path in store.get_slot_paths():
		# 槽位处的目录不属于存档，不递归删除；让玩家检查文件权限/目录冲突。
		if DirAccess.dir_exists_absolute(path):
			return _abort(store, staged, moved, ERR_ALREADY_EXISTS)
		# 主档留在原位直到最终原子替换，避免两次重命名之间出现主档空窗。
		if path == store.save_path:
			continue
		if not FileAccess.file_exists(path):
			continue
		var held := staged + ".previous_%d" % moved.size()
		while FileAccess.file_exists(held) or DirAccess.dir_exists_absolute(held):
			held += "_"
		error = DirAccess.rename_absolute(path, held)
		if error != OK:
			return _abort(store, staged, moved, error)
		moved[path] = held
	error = DirAccess.rename_absolute(staged, store.save_path)
	if error != OK:
		return _abort(store, staged, moved, error)
	# 新主档已提交，不能再报告“创建失败”并保留旧内存状态。
	# 清理失败的文件保留原字节，明确报告位置，且不再参与 Continue 的备份恢复。
	var retained := PackedStringArray()
	for held in moved.values():
		if DirAccess.remove_absolute(held) != OK:
			retained.append(ProjectSettings.globalize_path(held))
	if not retained.is_empty():
		store.cleanup_message = "新冒险已保存；以下旧档清理失败，请检查：\n" + "\n".join(retained)
		push_warning(store.cleanup_message)
	store.load_status = AdventureSaveSchema.LoadStatus.LOADED_PRIMARY
	store.legacy_save_detected = false
	return OK


static func _write_verified(path: String, contents: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if not file.store_string(contents):
		file.close()
		return ERR_FILE_CANT_WRITE
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	return OK if FileAccess.get_file_as_string(path) == contents else ERR_FILE_CANT_WRITE


static func _abort(store: AdventureSaveStore, staged: String, moved: Dictionary, error: Error) -> Error:
	var paths := moved.keys()
	paths.reverse()
	var retained := PackedStringArray()
	for path in paths:
		# 如有外部写入，不覆盖新出现的内容；保留可恢复的旧文件并报告路径。
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path) or DirAccess.rename_absolute(moved[path], path) != OK:
			retained.append(ProjectSettings.globalize_path(moved[path]))
	_discard_stage(staged)
	if not retained.is_empty():
		store.cleanup_message = "恢复旧档失败，原文件保留在：\n" + "\n".join(retained)
		push_warning(store.cleanup_message)
	return error


static func _discard_stage(path: String) -> void:
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
		push_warning("新冒险临时文件未能清理：" + ProjectSettings.globalize_path(path))
