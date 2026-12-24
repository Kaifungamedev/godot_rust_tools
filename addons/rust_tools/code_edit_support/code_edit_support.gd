extends RefCounted
class_name RustToolsCodeEditSupport
var syntax_highlighter:RustToolsSyntaxHighlighter
var _plugin_added_rs:bool = false

func _init() -> void:
	var settings:EditorSettings = EditorInterface.get_editor_settings()
	var registered_extentions:PackedStringArray = settings.get("docks/filesystem/textfile_extensions").split(",")
	syntax_highlighter = RustToolsSyntaxHighlighter.new()
	if not "rs" in registered_extentions:
		registered_extentions.append("rs")
		settings.set_setting("docks/filesystem/textfile_extensions",",".join(registered_extentions))
		_plugin_added_rs = true
		_notify_editor()
	EditorInterface.get_script_editor().register_syntax_highlighter.call_deferred(syntax_highlighter)

func remove()-> void:
	# remove rs extension only if the plugin added it
	if _plugin_added_rs:
		var settings:EditorSettings = EditorInterface.get_editor_settings()
		var registered_extentions:PackedStringArray = settings.get("docks/filesystem/textfile_extensions").split(",")
		registered_extentions.erase("rs")
		settings.set_setting("docks/filesystem/textfile_extensions",",".join(registered_extentions))
	if syntax_highlighter:
		EditorInterface.get_script_editor().unregister_syntax_highlighter(syntax_highlighter)

func _notify_editor() -> void:
	EditorInterface.get_base_control().get_tree().root.propagate_notification.call_deferred(
		EditorSettings.NOTIFICATION_EDITOR_SETTINGS_CHANGED
	)
