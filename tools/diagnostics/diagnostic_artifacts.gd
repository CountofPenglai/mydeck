extends RefCounted
class_name DiagnosticArtifacts

# Development outputs share one directory beside the project, outside Godot imports.
static func path(relative_path: String) -> String:
	var project_root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var output := project_root.get_base_dir().path_join("mydeck-artifacts").path_join(relative_path)
	var error := DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	if error != OK:
		push_error("Cannot create diagnostic output directory: %s" % error_string(error))
	return output


## 只给诊断用的独立存档目录，拒绝污染玩家的 user://。
static func chapter_store(slot: String, legacy := "") -> AdventureSaveStore:
	var store := AdventureSaveStore.new(slot, legacy)
	for key in ["save_path", "temp_path", "backup_path", "legacy_save_path", "legacy_backup_path"]:
		store.set(key, path("workspaces/chapter-events/saves/" + str(store.get(key)).get_file()))
	return store
