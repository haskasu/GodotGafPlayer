extends RefCounted
## Parse tests: compares the GDScript parser output against tools/gen_golden.py.

const GafDump = preload("res://tests/gaf_dump.gd")
const ASSETS := ["test", "hero", "cover", "text"]


static func run() -> int:
    var failures := 0
    for name in ASSETS:
        var gaf_path := "res://demo/assets/%s.gaf" % name
        var golden_path := "res://tests/golden/%s.json" % name
        var config := GafParser.parse_file(gaf_path, name + ".gaf")
        if not config.error_message.is_empty():
            print("[FAIL] parse %s: %s" % [name, config.error_message])
            failures += 1
            continue
        var golden_text := FileAccess.get_file_as_string(golden_path)
        var golden: Variant = JSON.parse_string(golden_text)
        if not (golden is Dictionary):
            print("[FAIL] parse %s: cannot read golden %s" % [name, golden_path])
            failures += 1
            continue
        var actual := GafDump.dump(config)
        var errors: Array = []
        _compare(golden, actual, name, errors)
        if errors.is_empty():
            print("[PASS] parse %s (timelines=%d)" % [name, config.timelines.size()])
        else:
            failures += 1
            print("[FAIL] parse %s: %d difference(s)" % [name, errors.size()])
            var limit: int = mini(errors.size(), 15)
            for i in range(limit):
                print("    ", errors[i])
    return failures


static func _compare(expected: Variant, actual: Variant, path: String, errors: Array) -> void:
    if expected == null or actual == null:
        if expected != actual:
            errors.append("%s: expected %s, got %s" % [path, str(expected), str(actual)])
        return
    var expected_numeric := expected is int or expected is float
    var actual_numeric := actual is int or actual is float
    if expected_numeric and actual_numeric:
        var a := float(expected)
        var b := float(actual)
        var tolerance: float = maxf(0.001, 0.000001 * maxf(absf(a), absf(b)))
        if absf(a - b) > tolerance:
            errors.append("%s: expected %s, got %s" % [path, str(a), str(b)])
        return
    if expected is Dictionary and actual is Dictionary:
        for key in expected.keys():
            if not actual.has(key):
                errors.append("%s.%s: missing in actual" % [path, str(key)])
                continue
            _compare(expected[key], actual[key], "%s.%s" % [path, str(key)], errors)
        for key in actual.keys():
            if not expected.has(key):
                errors.append("%s.%s: unexpected in actual" % [path, str(key)])
        return
    if expected is Array and actual is Array:
        if expected.size() != actual.size():
            errors.append("%s: expected array size %d, got %d" % [path, expected.size(), actual.size()])
            return
        for i in range(expected.size()):
            _compare(expected[i], actual[i], "%s[%d]" % [path, i], errors)
        return
    if typeof(expected) != typeof(actual):
        if str(expected) != str(actual):
            errors.append("%s: expected %s (%s), got %s (%s)" % [path, str(expected), type_string(typeof(expected)), str(actual), type_string(typeof(actual))])
        return
    if expected != actual:
        errors.append("%s: expected %s, got %s" % [path, str(expected), str(actual)])
