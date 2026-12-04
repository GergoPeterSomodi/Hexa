## The user-folder guard of every GUT run (issue 502). Godot's user folder (user://: the player's saves, settings and logs) is
## %APPDATA%\Hexa on Windows and $XDG_DATA_HOME/Hexa elsewhere, and the tests write scratch saves, lock files and rotated logs
## there. tools/run_gut.py points that folder at a scratch folder for each process and names it in HEXA_TEST_SANDBOX (see
## user_data_env). A run without that (a single file started by hand) is refused here, before any test runs, with a message
## that says how to start it. godot/.gutconfig.json loads this script as the pre-run hook, so every gut_cmdln run reads it.
## The refusal exits with 1: GUT would end an aborted run with 0, since no test failed.
extends GutHookScript


func run() -> void:
	var main := gut as GutMain
	if not is_same(main.get_pre_run_script_instance(), self):
		return
	var problem := _problem()
	if problem == "":
		return
	print(problem)
	push_error(problem)
	var tree := Engine.get_main_loop() as SceneTree
	tree.quit(1)
	await tree.create_timer(3600.0).timeout  # never resumes: the engine quits with 1 at the end of this frame


## "" when the user folder is inside the sandbox the run named; else what is wrong, for the log.
func _problem() -> String:
	var sandbox := _normal(OS.get_environment("HEXA_TEST_SANDBOX"))
	var user_dir := _normal(OS.get_user_data_dir())
	if sandbox != "" and user_dir.begins_with(sandbox + "/"):
		return ""
	return ("The GUT tests would write into the player's own user folder (%s), so the run is refused. Start them with "
		+ "python tools/run_gut.py --godot <engine>, or set APPDATA (Windows) or XDG_DATA_HOME (Linux) to an empty scratch "
		+ "folder and HEXA_TEST_SANDBOX to the same folder.") % OS.get_user_data_dir()


## A path as one comparable text: forward slashes, no trailing slash, lower case (Windows paths are not case-sensitive).
func _normal(path: String) -> String:
	return path.replace("\\", "/").trim_suffix("/").to_lower()
