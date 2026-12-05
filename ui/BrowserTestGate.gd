extends RefCounted
## Never enabled by a URL alone with real game data. CI feature is added only to a runner-local export.
static func enabled() -> bool:
	if not OS.has_feature("web"):
		return false
	if str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('m02test')"))!="1":
		return false
	if not DBCManager.get_definition("maps",900001).is_empty():
		return true
	return OS.has_feature("ci_source_probe") and str(JavaScriptBridge.eval("window.location.hostname"))=="127.0.0.1" and not DBCManager.get_definition("maps",489).is_empty()
