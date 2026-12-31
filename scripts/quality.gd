class_name Quality
extends RefCounted

# ---------------------------------------------------------------------------
# Quality ladder: one place that decides what the renderer can afford.
# The web export (GitHub Pages, WebGL) gets the cheaper path; desktop
# and editor runs get the full GI/particle treatment. Everything else in
# the codebase asks here instead of scattering OS.has_feature checks.
# ---------------------------------------------------------------------------

static func is_web() -> bool:
	return OS.has_feature("web")


static func use_gi() -> bool:
	# SDFGI + SSIL + volumetric fog: desktop only.
	return not is_web()


static func shadow_distance() -> float:
	return 300.0 if is_web() else 450.0


static func wake_interval() -> float:
	return 0.28 if is_web() else 0.18


static func contrail_amount() -> int:
	return 12 if is_web() else 24
