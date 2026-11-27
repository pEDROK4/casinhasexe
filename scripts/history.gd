class_name History
extends RefCounted
## Desfazer / refazer guardando "fotos" (JSON) do estado.

const MAX := 100
var _undo: Array[String] = []
var _redo: Array[String] = []


## Chame com o estado ANTES de uma mudança.
func record(before: String) -> void:
	_undo.append(before)
	if _undo.size() > MAX:
		_undo.pop_front()
	_redo.clear()


## Devolve o estado anterior, ou "" se não houver.
func undo(current: String) -> String:
	if _undo.is_empty():
		return ""
	_redo.append(current)
	return _undo.pop_back()


func redo(current: String) -> String:
	if _redo.is_empty():
		return ""
	_undo.append(current)
	return _redo.pop_back()
