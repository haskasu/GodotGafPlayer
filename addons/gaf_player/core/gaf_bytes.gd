class_name GafBytes
extends RefCounted
## Little-endian binary reader used by [GafParser].
## Mirrors the Pixi implementation's GAFBytesInput.

var _sp := StreamPeerBuffer.new()
var _size := 0
var _failed := false
var _error := ""


func _init(bytes: PackedByteArray = PackedByteArray()) -> void:
    _sp.data_array = bytes
    _sp.big_endian = false
    _sp.seek(0)
    _size = bytes.size()


func position() -> int:
    return _sp.get_position()


func size() -> int:
    return _size


func remaining() -> int:
    return maxi(0, _size - _sp.get_position())


func has_error() -> bool:
    return _failed


func error_message() -> String:
    return _error


func seek(p_position: int) -> void:
    _sp.seek(clampi(p_position, 0, _size))


func skip(count: int) -> void:
    seek(_sp.get_position() + count)


func _ensure(count: int) -> bool:
    if _failed:
        return false
    if count < 0 or _sp.get_position() + count > _size:
        _failed = true
        _error = "GAF: unexpected end of file at %d (need %d, size %d)" % [_sp.get_position(), count, _size]
        _sp.seek(_size)
        return false
    return true


func read_u8() -> int:
    if not _ensure(1):
        return 0
    return _sp.get_u8()


func read_u16() -> int:
    if not _ensure(2):
        return 0
    return _sp.get_u16()


func read_u32() -> int:
    if not _ensure(4):
        return 0
    return _sp.get_u32()


func read_s16() -> int:
    if not _ensure(2):
        return 0
    return _sp.get_16()


func read_s32() -> int:
    if not _ensure(4):
        return 0
    return _sp.get_32()


func read_float() -> float:
    if not _ensure(4):
        return 0.0
    return _sp.get_float()


func read_bool() -> bool:
    return read_u8() != 0


func read_bytes(count: int) -> PackedByteArray:
    if count <= 0:
        return PackedByteArray()
    if not _ensure(count):
        return PackedByteArray()
    var result: Array = _sp.get_data(count)
    if int(result[0]) != OK:
        _failed = true
        _error = "GAF: failed to read %d bytes" % count
        return PackedByteArray()
    return result[1] as PackedByteArray


func read_utf() -> String:
    var length := read_u16()
    if length <= 0:
        return ""
    return read_bytes(length).get_string_from_utf8()
