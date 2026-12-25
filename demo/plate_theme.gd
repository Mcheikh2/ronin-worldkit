extends RefCounted
## The demo's Theme: paper and ink with an oxide-red accent, square corners, hairline rules, and the bundled
## OFL fonts. Icons (check boxes, slider grabbers, arrows) are drawn into small images here, so nothing of
## the default editor theme shows.

const Carto := preload("res://demo/carto.gd")


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = Carto.FONT_SANS
	t.default_font_size = 14
	var ink: Color = Carto.INK
	var soft: Color = Carto.INK_SOFT
	var paper: Color = Carto.PAPER
	var accent: Color = Carto.ACCENT

	t.set_color("font_color", "Label", ink)

	# Buttons: hairline box, filled ink when pressed.
	var normal := _box(Color(paper, 0.0), Color(ink, 0.55), 1)
	var hover := _box(Carto.PAPER_DARK, ink, 1)
	var pressed := _box(ink, ink, 1)
	var disabled := _box(Color(paper, 0.0), Carto.RULE, 1)
	var focus := _box(Color(0, 0, 0, 0), accent, 1)
	for type: String in ["Button", "OptionButton", "CheckButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, ink)
		t.set_color("font_hover_color", type, ink)
		t.set_color("font_pressed_color", type, paper)
		t.set_color("font_hover_pressed_color", type, paper)
		t.set_color("font_focus_color", type, ink)
		t.set_color("font_disabled_color", type, Color(soft, 0.6))
		t.set_font("font", type, Carto.FONT_SANS_MEDIUM)
		t.set_font_size("font_size", type, 14)
	t.set_icon("arrow", "OptionButton", _chevron(ink))
	t.set_constant("arrow_margin", "OptionButton", 8)

	# Primary action: solid ink, oxide red on hover.
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", _box(ink, ink, 1))
	t.set_stylebox("hover", "PrimaryButton", _box(accent, accent, 1))
	t.set_stylebox("pressed", "PrimaryButton", _box(accent.darkened(0.2), accent.darkened(0.2), 1))
	t.set_stylebox("disabled", "PrimaryButton", _box(Carto.RULE, Carto.RULE, 1))
	t.set_color("font_color", "PrimaryButton", paper)
	t.set_color("font_hover_color", "PrimaryButton", paper)
	t.set_color("font_pressed_color", "PrimaryButton", paper)
	t.set_color("font_disabled_color", "PrimaryButton", paper)
	t.set_font("font", "PrimaryButton", Carto.tracked(Carto.FONT_SANS_BOLD, 2))

	# Segmented view switch: flat cells, the active one in ink.
	t.set_type_variation("ViewButton", "Button")
	t.set_stylebox("normal", "ViewButton", _box(Color(0, 0, 0, 0), Carto.RULE, 1))
	t.set_stylebox("hover", "ViewButton", _box(Carto.PAPER_DARK, Carto.RULE, 1))
	t.set_stylebox("pressed", "ViewButton", _box(ink, ink, 1))
	t.set_stylebox("hover_pressed", "ViewButton", _box(ink, ink, 1))
	t.set_font_size("font_size", "ViewButton", 13)

	# Fields.
	var field := _underline(Color(ink, 0.6), 1)
	var field_focus := _underline(accent, 2)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_stylebox("read_only", "LineEdit", _underline(Carto.RULE, 1))
	t.set_color("font_color", "LineEdit", ink)
	t.set_color("caret_color", "LineEdit", accent)
	t.set_color("selection_color", "LineEdit", Color(accent, 0.25))
	t.set_font("font", "LineEdit", Carto.FONT_MONO)
	t.set_font_size("font_size", "LineEdit", 14)
	t.set_icon("updown", "SpinBox", _updown(ink))

	# Sliders: hairline track, ink bar for the value, a slim square grabber.
	var track := StyleBoxFlat.new()
	track.bg_color = Carto.RULE
	track.content_margin_top = 1
	track.content_margin_bottom = 1
	t.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = ink
	fill.content_margin_top = 1
	fill.content_margin_bottom = 1
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _grabber(ink))
	t.set_icon("grabber_highlight", "HSlider", _grabber(accent))
	t.set_icon("grabber_disabled", "HSlider", _grabber(Carto.RULE))

	# Check boxes.
	t.set_icon("checked", "CheckBox", _check(true))
	t.set_icon("unchecked", "CheckBox", _check(false))
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(st, "CheckBox", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 2))
	t.set_color("font_color", "CheckBox", ink)
	t.set_color("font_hover_color", "CheckBox", accent)
	t.set_color("font_pressed_color", "CheckBox", ink)
	t.set_color("font_hover_pressed_color", "CheckBox", accent)
	t.set_color("font_focus_color", "CheckBox", ink)
	t.set_constant("h_separation", "CheckBox", 7)

	# Pop-up menus of the option buttons.
	var popup := _box(paper, ink, 1, 6)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", _box(ink, ink, 0))
	t.set_color("font_color", "PopupMenu", ink)
	t.set_color("font_hover_color", "PopupMenu", paper)
	t.set_font("font", "PopupMenu", Carto.FONT_SANS)
	t.set_icon("radio_checked", "PopupMenu", _dot(ink))
	t.set_icon("radio_unchecked", "PopupMenu", _blank())
	t.set_icon("checked", "PopupMenu", _dot(ink))
	t.set_icon("unchecked", "PopupMenu", _blank())

	var rule := StyleBoxLine.new()
	rule.color = Carto.RULE
	rule.thickness = 1
	t.set_stylebox("separator", "HSeparator", rule)
	t.set_constant("separation", "HSeparator", 10)
	t.set_stylebox("panel", "TooltipPanel", _box(paper, ink, 1, 6))
	t.set_color("font_color", "TooltipLabel", ink)

	# Small capitals headings.
	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", Carto.tracked(Carto.FONT_SANS_BOLD, 2))
	t.set_font_size("font_size", "Heading", 12)
	t.set_color("font_color", "Heading", accent)
	t.set_type_variation("Caption", "Label")
	t.set_font_size("font_size", "Caption", 13)
	t.set_color("font_color", "Caption", soft)
	t.set_type_variation("Mono", "Label")
	t.set_font("font", "Mono", Carto.FONT_MONO)
	t.set_font_size("font_size", "Mono", 13)
	t.set_color("font_color", "Mono", ink)
	return t


static func _box(bg: Color, border: Color, width: int, margin: int = 7) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(0)
	s.content_margin_left = margin + 3
	s.content_margin_right = margin + 3
	s.content_margin_top = margin - 2
	s.content_margin_bottom = margin - 2
	s.anti_aliasing = false
	return s


static func _underline(color: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(Carto.PAPER_DARK, 0.6)
	s.border_color = color
	s.border_width_bottom = width
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


static func _image(w: int, h: int) -> Image:
	return Image.create_empty(w, h, false, Image.FORMAT_RGBA8)


static func _check(on: bool) -> ImageTexture:
	var img := _image(14, 14)
	img.fill(Color(0, 0, 0, 0))
	for k in 14:
		img.set_pixel(k, 0, Carto.INK)
		img.set_pixel(k, 13, Carto.INK)
		img.set_pixel(0, k, Carto.INK)
		img.set_pixel(13, k, Carto.INK)
	img.fill_rect(Rect2i(1, 1, 12, 12), Carto.PAPER)
	if on:
		img.fill_rect(Rect2i(3, 3, 8, 8), Carto.ACCENT)
	return ImageTexture.create_from_image(img)


static func _grabber(color: Color) -> ImageTexture:
	var img := _image(8, 16)
	img.fill(color)
	img.fill_rect(Rect2i(3, 3, 2, 10), Carto.PAPER)
	return ImageTexture.create_from_image(img)


static func _chevron(color: Color) -> ImageTexture:
	var img := _image(10, 6)
	img.fill(Color(0, 0, 0, 0))
	for k in 5:
		img.set_pixel(k, k, color)
		img.set_pixel(9 - k, k, color)
		if k < 4:
			img.set_pixel(k + 1, k, color)
			img.set_pixel(8 - k, k, color)
	return ImageTexture.create_from_image(img)


static func _updown(color: Color) -> ImageTexture:
	var img := _image(10, 16)
	img.fill(Color(0, 0, 0, 0))
	for k in 5:
		for x in range(4 - k, 6 + k):
			img.set_pixel(x, 2 + k, color)
			img.set_pixel(x, 13 - k, color)
	return ImageTexture.create_from_image(img)


static func _dot(color: Color) -> ImageTexture:
	var img := _image(12, 12)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(3, 3, 6, 6), color)
	return ImageTexture.create_from_image(img)


static func _blank() -> ImageTexture:
	var img := _image(12, 12)
	img.fill(Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)
