@tool
extends EditorPlugin

#var loader = null
var settings = null

#the default text file extensions just as a fallback
var text_file_extensions = "txt,md,cfg,ini,log,json,yml,yaml,toml,xml"

func _enter_tree():
	#add out custom type
	add_custom_type("SmplscriptInterpreter", "Node3D", 
	preload("res://addons/smplscript/interpreter.gd"), preload("res://addons/smplscript/icon.png"))
	
	
	
	settings = EditorInterface.get_editor_settings()
	
	#get our current extensions string
	text_file_extensions = settings.get_setting("docks/filesystem/textfile_extensions")
	
	#add our custom text file script extension
	settings.set_setting("docks/filesystem/textfile_extensions", (text_file_extensions + ",txt"))




#cleans up plugin deactivation
func _exit_tree():
	remove_custom_type("SmplscriptInterpreter")
	#ResourceLoader.remove_resource_format_loader(loader)
	
	settings.set_setting("docks/filesystem/textfile_extensions", text_file_extensions)
