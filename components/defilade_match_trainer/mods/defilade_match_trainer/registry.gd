extends RefCounted
## Public API v1. Providers own their rules. Only namespaced action IDs cross
## the local simulator boundary, never callbacks or data supplied by a peer.
var _providers := {}


func register(id: String, provider: Node, kind := "extra") -> bool:
	if not id.is_valid_ascii_identifier() or kind not in ["default", "mode", "extra"]:
		return false
	if not is_instance_valid(provider) or not provider.has_method("trainer_actions") or not provider.has_method("trainer_apply"):
		return false
	if _providers.has(id) and is_instance_valid(_providers[id].node) and _providers[id].node != provider:
		return false
	_providers[id] = {"node": provider, "kind": kind}
	return true


func unregister(id: String, provider: Node) -> void:
	if _providers.has(id) and _providers[id].node == provider:
		_providers.erase(id)


func actions(game: Node) -> Dictionary:
	var groups := {"default": {}, "mode": {}, "extra": {}}
	for id: String in _providers.keys():
		var source: Dictionary = _providers[id]
		if not is_instance_valid(source.node) or source.node.is_queued_for_deletion():
			_providers.erase(id)
			continue
		var rows: Variant = source.node.call("trainer_actions", game)
		if not rows is Dictionary:
			continue
		for key in rows:
			if not key is String or not key.is_valid_ascii_identifier():
				continue
			var row: Variant = rows[key]
			if not row is Array or row.size() != 2 or not row[0] is String or row[0].strip_edges().is_empty():
				continue
			if row[1] not in ["seat", "team", "match"]:
				continue
			groups[source.kind][id + ":" + key] = {"node":source.node, "key":key, "text":row[0], "scope":row[1]}
	var result: Dictionary = groups.default if groups.mode.is_empty() else groups.mode
	result.merge(groups.extra)
	return result
