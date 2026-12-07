extends RefCounted
## Keep browser/device decisions in one place; desktop preferences stay intact.

static func touch_device() -> bool:
	if "--touch-test" in OS.get_cmdline_user_args(): return true
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("window.blackwardTouch === true || (navigator.maxTouchPoints > 0 && matchMedia('(pointer: coarse)').matches)"))
	return OS.has_feature("android") or OS.has_feature("ios")

static func compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"
