extends RefCounted
## Minimal .env reader for the optional tests (Godot has no built-in dotenv support).
##
## Values come from the gitignored .env at the project root when the key is there, and
## fall back to the process environment otherwise - so `tools/godot.cmd` runs, plain
## `godot` runs and the VS Code debugger all see the same configuration.
## Format: KEY=value, one per line; lines starting with # are comments; quotes optional.

const FILE := "res://.env"

static var _values: Dictionary = {}
static var _loaded := false


static func get_value(var_name: String, fallback: String = "") -> String:
    if not _loaded:
        _load()
    var value: String = _values.get(var_name, "")
    if value != "":
        return value
    var env := OS.get_environment(var_name)
    return env if env != "" else fallback


static func _load() -> void:
    _loaded = true
    _values.clear()
    if not FileAccess.file_exists(FILE):
        return
    for raw in FileAccess.get_file_as_string(FILE).split("\n"):
        var line := raw.strip_edges()
        if line.is_empty() or line.begins_with("#"):
            continue
        var sep := line.find("=")
        if sep <= 0:
            continue
        var key := line.substr(0, sep).strip_edges()
        if key.is_empty():
            continue
        _values[key] = _parse_value(line.substr(sep + 1))


static func _parse_value(text: String) -> String:
    var value := text.strip_edges()
    if value.begins_with("\"") or value.begins_with("'"):
        var quote := value.substr(0, 1)
        var end := value.find(quote, 1)
        return value.substr(1, end - 1) if end > 0 else value.substr(1)
    var comment := value.find(" #")
    if comment >= 0:
        value = value.substr(0, comment)
    return value.strip_edges()
