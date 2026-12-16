class_name HouseFiles
extends RefCounted
## Gravação das casas no disco: sem risco de arquivo pela metade, com cópia da versão
## anterior (.bak) e com o salvamento automático, que recupera a casa se o jogo fechar do nada.

const AUTOSAVE := "user://autosave.json"      # a casa aberta agora, ainda não salva
const RECOVERY := "user://recuperacao.json"   # o autosave que sobrou da última vez


## Grava num arquivo ao lado e só troca pelo definitivo se deu tudo certo. A versão que
## estava lá vira "<nome>.bak".
static func write(path: String, text: String, keep_backup := true) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok or FileAccess.get_file_as_string(tmp) != text: # disco cheio, por exemplo
		DirAccess.remove_absolute(tmp)
		return false
	if keep_backup and FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, backup_path(path))
	return DirAccess.rename_absolute(tmp, path) == OK


static func backup_path(path: String) -> String:
	return path.get_basename() + ".bak"


# ---------- Salvamento automático ----------

static func autosave(house: String, name: String) -> bool:
	return write(AUTOSAVE, JSON.stringify({"name": name, "house": house}), false)


static func clear_autosave() -> void:
	if FileAccess.file_exists(AUTOSAVE):
		DirAccess.remove_absolute(AUTOSAVE)


## Ao abrir o jogo: se sobrou um autosave, o jogo não foi fechado direito. Ele sai do caminho
## do próximo autosave e fica guardado até ser recuperado.
static func keep_leftover() -> void:
	if FileAccess.file_exists(AUTOSAVE):
		DirAccess.rename_absolute(AUTOSAVE, RECOVERY)


## A casa a recuperar: {"name", "house", "time"}, ou {} se não há.
static func recovery() -> Dictionary:
	if not FileAccess.file_exists(RECOVERY):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(RECOVERY))
	if typeof(d) != TYPE_DICTIONARY or not d.has("house"):
		return {}
	return {"name": String(d.get("name", "")), "house": String(d["house"]), "time": FileAccess.get_modified_time(RECOVERY)}


static func clear_recovery() -> void:
	if FileAccess.file_exists(RECOVERY):
		DirAccess.remove_absolute(RECOVERY)
