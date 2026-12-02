# UIStack — single owner for modal UI open/close, Esc-to-close, and lock depth.
# Panels register a closer; GameManager still owns the actual input lock / mouse.
extends Node

var _stack: Array[String] = []
var _closers: Dictionary = {}  # id -> Callable

func depth() -> int:
	return _stack.size()

func is_open(id: String) -> bool:
	return id in _stack

func top() -> String:
	return _stack[_stack.size() - 1] if not _stack.is_empty() else ""

## Open a named panel. Returns false if another modal already owns the stack
## and exclusive is true (default).
func push(id: String, closer: Callable = Callable(), exclusive: bool = true) -> bool:
	if id.is_empty():
		return false
	if id in _stack:
		return true
	if exclusive and not _stack.is_empty():
		return false
	if exclusive and not GameManager.can_open_ui():
		return false
	_stack.append(id)
	if closer.is_valid():
		_closers[id] = closer
	GameManager.push_ui_lock()
	return true

func pop(id: String) -> void:
	if id not in _stack:
		return
	_stack.erase(id)
	_closers.erase(id)
	GameManager.pop_ui_lock()

## Close the top panel via its registered closer (preferred) or pop only.
func close_top() -> bool:
	if _stack.is_empty():
		return false
	var id: String = _stack[_stack.size() - 1]
	var closer: Callable = _closers.get(id, Callable())
	if closer.is_valid():
		closer.call()
	else:
		pop(id)
	return true

func close_all() -> void:
	while not _stack.is_empty():
		if not close_top():
			break
	# Safety if a closer forgot to pop
	_stack.clear()
	_closers.clear()
	GameManager.force_clear_ui_locks()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if UIKit.event_key(event) != KEY_ESCAPE:
		return
	if _stack.is_empty():
		return
	# Top modal consumes Esc before pause menu / free-cursor toggle.
	if close_top():
		get_viewport().set_input_as_handled()
