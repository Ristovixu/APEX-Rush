extends SceneTree

const Setup = preload("res://addons/apex_setup/setup_project.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var result: Error = await Setup.setup_project()
	await create_timer(0.3).timeout
	quit(0 if result == OK else 1)
