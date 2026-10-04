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
