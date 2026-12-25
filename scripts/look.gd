class_name Look
extends CanvasLayer
## The look of the whole picture: colour grading and stronger colours, with shaders of Post Effect Stack by Hot Spud Lab (addons/post_effect_stack, MIT).
## Lies under everything that is written on the screen. --raw leaves it out.
var _grade: ShaderMaterial
var night := 0.0:
	set(k): night = k; if _grade: _grade.set_shader_parameter("intensity", lerpf(1.0, 0.55, k))

func _init() -> void: layer = -10

func _ready() -> void:
	# soft S-curves: deeper darks, warm lights, a touch of blue in the shadows
	_grade = _effect("color_grading", { "lut_r": _curve([0.0, 0.25, 0.56, 0.83, 1.0]), "lut_g": _curve([0.0, 0.25, 0.55, 0.815, 1.0]), "lut_b": _curve([0.02, 0.26, 0.535, 0.785, 0.97]) })
	_effect("basic_adjust", { "saturation": 0.16, "contrast": 0.03 })

func _effect(id: String, values: Dictionary) -> ShaderMaterial:
	var copy := BackBufferCopy.new(); copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT; add_child(copy)
	var m := ShaderMaterial.new(); m.shader = load("res://addons/post_effect_stack/%s_canvas.gdshader" % id)
	for k: String in values: m.set_shader_parameter(k, values[k])
	var r := ColorRect.new(); r.material = m; r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(r)
	return m

func _curve(v: Array) -> GradientTexture1D:
	var g := Gradient.new(); var at := PackedFloat32Array(); var c := PackedColorArray()
	for i in v.size(): at.append(float(i) / (v.size() - 1)); c.append(Color(v[i], v[i], v[i]))
	g.offsets = at; g.colors = c; g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var t := GradientTexture1D.new(); t.gradient = g; t.width = 256; return t
