@tool
extends EditorExportPlugin

const PLAY_INTEGRITY := "com.google.android.play:integrity:1.6.0"


func _get_name() -> String:
	return "CoronadosAppCheck"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return PackedStringArray(["res://addons/coronados_appcheck/bin/coronados-appcheck.aar"])


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return PackedStringArray([PLAY_INTEGRITY])
