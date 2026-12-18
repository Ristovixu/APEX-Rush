@tool
class_name ApexSetupPlugin
extends EditorPlugin

const Setup = preload("res://addons/apex_setup/setup_project.gd")


func _enter_tree() -> void:
	add_tool_menu_item("APEX RUSH — Setup", setup_project)


func _exit_tree() -> void:
	remove_tool_menu_item("APEX RUSH — Setup")


func setup_project() -> void:
	var error: Error = await Setup.setup_project()
	if error == OK:
		get_editor_interface().get_resource_filesystem().scan()
		print("APEX RUSH: Setup готов. F5 → Играть. Экспорт: Windows Desktop.")
	else:
		push_error("APEX RUSH: Setup завершился с ошибкой %s." % error_string(error))
