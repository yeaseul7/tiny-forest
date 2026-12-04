extends RefCounted

const VERSION := 1
const MAX_BYTES := 4 * 1024 * 1024
const INTERVAL := 5.0

# 먼저 임시 파일을 완성하고, 마지막으로 읽은 정상본을 백업에 남긴다.
var path := ""
var rotate_primary := false

func read(candidate: String) -> Dictionary:
	var file := FileAccess.open(candidate, FileAccess.READ)
	if file == null or file.get_length() < 12 or file.get_length() > MAX_BYTES:
		return {}
	var magic := file.get_buffer(4).get_string_from_ascii()
	if magic != "TFRM":
		file.close()
		return {}
	var version := file.get_32()
	if version != VERSION:
		file.close()
		return {"unsupported_version": version}
	var checksum := file.get_32()
	var bytes := file.get_buffer(file.get_length() - file.get_position())
	file.close()
	if bytes.is_empty() or hash(bytes) != checksum:
		return {}
	var data = bytes_to_var(bytes)
	return data if data is Dictionary else {}

func write(data: Dictionary) -> bool:
	var bytes := var_to_bytes(data)
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer("TFRM".to_ascii_buffer())
	file.store_32(VERSION)
	file.store_32(hash(bytes))
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok:
		DirAccess.remove_absolute(temporary)
		return false
	if read(temporary) != data:
		DirAccess.remove_absolute(temporary)
		return false
	if rotate_primary and FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			DirAccess.remove_absolute(temporary)
			return false
		rotate_primary = false
	if DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)
		return false
	rotate_primary = true
	return true
