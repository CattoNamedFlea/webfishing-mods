extends Node

const MOD_ID = "RarityLock"
const OFF = -1
const LOCK_PATH = "user://rarity_lock.cfg"
const LIMITS = {
	"UnlockPercent": {"default": 70, "min": 50, "max": 100},
	"ExtraBaitPerRarity": {"default": 1, "min": 1, "max": 3},
	"DoubleBaitChance": {"default": 10, "min": 5, "max": 100},
	"GoldenHookMissingChance": {"default": 10, "min": 0, "max": 20},
}
const BAIT_POWER = {
	"worms": 0,
	"cricket": 0,
	"leech": 1,
	"minnow": 2,
	"squid": 3,
	"nautilus": 4,
	"gildedworm": 5,
}
const EXTRA_BAIT_LURES = ["large", "sparkling", "double", "gold"]
const JOURNAL_TABS = {
	"Freshwater": ["lake"],
	"Saltwater": ["ocean"],
	"Misc": ["water_trash", "deep", "rain", "alien", "void"],
}
const GOLD = Color("ffcf40")
const DARK_GOLD = Color("d99a00")
const PALE = Color("ffeed5")
const BROWN = Color("4a2c12")
const SPARKLE = preload("res://Assets/Textures/Particles/sparkle.png")
const GOLD_SHADER = """
shader_type canvas_item;
uniform vec4 gold : hint_color;
void fragment() {
	COLOR = texture(TEXTURE, UV);
	if (COLOR.b < COLOR.g * 0.6 && COLOR.r < COLOR.g * 1.2) {
		COLOR.rgb = gold.rgb * COLOR.g * 1.5;
	}
}
"""

var config = {}
var locked = OFF
var player
var buttons = {}
var trophy
var missing_fish = {}
var counter_margin = 0.0
var labels_queued = false

onready var tackle_box = $"/root/TackleBox"

func _ready():
	var file = ConfigFile.new()
	if file.load(LOCK_PATH) == OK:
		locked = int(clamp(file.get_value("lock", "rarity", OFF), OFF, PlayerData.ITEM_QUALITIES.ALPHA))
	PlayerData.connect("_bait_update", self, "_queue_labels")
	PlayerData.connect("_journal_update", self, "_on_journal_update")
	tackle_box.connect("mod_config_updated", self, "_on_config_updated")
	_on_config_updated(MOD_ID, tackle_box.get_mod_config(MOD_ID))

func _on_config_updated(mod_id, new_config):
	if mod_id != MOD_ID:
		return
	config = {"ShowBaitCost": bool(new_config.get("ShowBaitCost", true))}
	for key in LIMITS:
		var limit = LIMITS[key]
		config[key] = int(clamp(float(new_config.get(key, limit.default)), limit.min, limit.max))
	for key in config:
		if not new_config.has(key) or new_config[key] != config[key]:
			tackle_box.set_mod_config(MOD_ID, config)
			return
	_refresh_menu()
	_queue_labels()

func _physics_process(_delta):
	if is_instance_valid(player):
		return
	var players = get_tree().get_nodes_in_group("controlled_player")
	if players.empty() or not is_instance_valid(players[0].hud):
		return
	player = players[0]
	player.fish_timer.disconnect("timeout", player, "_on_fish_catch_timer_timeout")
	player.fish_timer.connect("timeout", self, "_on_bite_timer")
	counter_margin = player.hud.get_node("main/in_game/bait").margin_left
	player.hud.connect("_minigame_finished", self, "_on_minigame_finished")
	player.hud.connect("child_entered_tree", self, "_on_hud_child")
	player.hud.get_node("%bait_list").connect("child_entered_tree", self, "_on_item_listed")
	player.hud.get_node("%lure_list").connect("child_entered_tree", self, "_on_item_listed")
	_add_menu(player.hud.get_node("main/bait_menu"))
	_on_journal_update()
	_queue_labels()

func _on_bite_timer():
	var bait = player.casted_bait if player.casted_bait != "" else PlayerData.bait_selected
	if locked == OFF or bait == "" or player.state != player.STATES.FISHING:
		player._on_fish_catch_timer_timeout()
		return

	var problem = _lock_problem(bait)
	if problem != "":
		player.fish_timer.start(rand_range(2.0, 3.0))
		player.bait_warn -= 1
		if player.bait_warn <= 0:
			player.bait_warn = 8
			Network._update_chat("[color=#ac0029]" + problem + "[/color]")
		return

	player.casted_bait = bait
	missing_fish = {}
	var before = PlayerData.bait_inv[bait]
	var yaam_config = _yaam_config()
	var auto_refill = yaam_config.BaitAutoRefill
	yaam_config.BaitAutoRefill = false
	var bait_data = player.BAIT_DATA[bait]
	var normal_chances = bait_data.quality
	var locked_chances = []
	for rarity in locked:
		locked_chances.append(0.0)
	locked_chances.append(1000.0)
	bait_data.quality = locked_chances
	var normal_tables = Globals.loot_tables
	if player.rod_cast_data == "gold" and randf() * 100.0 < config.GoldenHookMissingChance:
		Globals.loot_tables = _missing_tables(bait_data.max_tier)
	PlayerData.set_block_signals(not missing_fish.empty())
	player._on_fish_catch_timer_timeout()
	PlayerData.set_block_signals(false)
	bait_data.quality = normal_chances
	Globals.loot_tables = normal_tables

	var used = before - PlayerData.bait_inv[bait]
	if used > 0:
		var total = used * _cost(locked)
		if not player.rod_cast_data in EXTRA_BAIT_LURES and randf() * 100.0 < config.DoubleBaitChance:
			total *= 2
			PlayerData._send_notification("Your rarity lock used extra bait...", 1)
		for i in total - used:
			PlayerData._use_bait(bait)
		PlayerData.emit_signal("_bait_update")
	else:
		missing_fish = {}
	yaam_config.BaitAutoRefill = auto_refill
	if used > 0:
		_auto_refill(bait)

func _on_hud_child(child):
	var params = child.get("params")
	if params and missing_fish.has(params.get("fish")):
		call_deferred("_gild_minigame", child)

func _gild_minigame(minigame):
	var bar = minigame.get_node("main/CenterContainer/texmain")
	var scroll = bar.get_node("scroll")
	var gold = ShaderMaterial.new()
	gold.shader = Shader.new()
	gold.shader.code = GOLD_SHADER
	gold.set_shader_param("gold", GOLD)
	bar.material = gold
	scroll.material = gold
	var area = Control.new()
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.rect_position = scroll.rect_position
	area.rect_rotation = scroll.rect_rotation
	area.rect_size = scroll.texture_progress.get_size()
	bar.add_child(area)
	_add_sparkles(area, 20)

func _on_minigame_finished(success):
	if not missing_fish.empty():
		call_deferred("_announce_catch", success, missing_fish)
		missing_fish = {}

func _announce_catch(success, fish):
	var caught = player.animation_data.caught_item.get("id")
	if success and fish.has(caught):
		_send_gold_notification("Golden Hook luck! You caught a missing " + fish[caught] + "!")
	else:
		PlayerData._send_notification("Your golden lure used extra bait...", 1)

func _missing_tables(max_tier):
	var tables = Globals.loot_tables.duplicate()
	for water in ["lake", "ocean"]:
		var missing = _missing_entries(_misc_here() if _is_water_complete(locked) else [water], max_tier)
		if not missing.empty():
			tables[water] = {"entries": missing, "total": float(missing.size())}
			for item in missing:
				missing_fish[item] = _title(locked) + " " + Globals.item_data[item].file.item_name
	return tables

func _missing_entries(categories, max_tier):
	var common = {}
	var golden = {}
	for category in categories:
		for item in Globals.loot_tables[category].entries:
			var entry = PlayerData.journal_logs[category].get(item)
			var data = Globals.item_data[item].file
			if entry and not entry.quality.has(locked) and data.tier <= max_tier:
				var group = golden if data.rare else common
				group[item] = group.size() + 1.0
	return golden if common.empty() else common

func _misc_here():
	var categories = ["water_trash"]
	if player.in_rain:
		categories.append("rain")
	for zone in player.fishing_area.get_overlapping_areas():
		if zone.is_in_group("fish_zone") and zone.alt_type in JOURNAL_TABS.Misc and not zone.alt_type in categories:
			categories.append(zone.alt_type)
	return categories

func _yaam_config():
	var yaam = get_node_or_null("/root/YAAM")
	return yaam.config if yaam else {"BaitAutoRefill": false, "CatchQualities": {}}

func _auto_refill(bait):
	var stock = PlayerData.bait_inv[bait]
	var needed = _amount_needed(locked, player.rod_cast_data)
	if not _yaam_config().BaitAutoRefill or stock >= needed or PlayerData.max_bait < needed:
		return
	var price = int(ceil(PlayerData.BAIT_DATA[bait].cost * (1.0 - float(stock) / PlayerData.max_bait)))
	if PlayerData.money >= price:
		PlayerData.money -= price
		PlayerData._refill_bait(bait)

func _lock_problem(bait):
	var title = _title(locked)
	var tab = _current_tab()
	var percent = _percent(locked, tab)
	if percent < config.UnlockPercent:
		return "%s lock needs %d%% %s in your %s journal, you have %d%%. Nothing will bite until you change it..." % [title, config.UnlockPercent, title, tab, percent]
	if BAIT_POWER.get(bait, 0) < locked:
		return "This bait is too weak for the %s lock! You need %s..." % [title, _bait_needed(locked)]
	if not _yaam_config().CatchQualities.get(title, true):
		return "YAAM is set to let go of %s fish! Allow them in YAAM or change your lock..." % title
	_auto_refill(bait)
	var needed = _amount_needed(locked, player.rod_cast_data)
	if PlayerData.bait_inv[bait] < needed:
		return "You don't have enough bait for the %s lock! You need %d..." % [title, needed]
	return ""

func _cost(rarity):
	return 1 + rarity * config.ExtraBaitPerRarity

func _amount_needed(rarity, lure_effect):
	return _cost(rarity) * (3 if lure_effect == "gold" else 1)

func _bait_needed(rarity):
	var bait_name = PlayerData.BAIT_DATA[BAIT_POWER.keys()[BAIT_POWER.values().find(rarity)]].name
	return bait_name if rarity == PlayerData.ITEM_QUALITIES.ALPHA else bait_name + " or better"

func _selected_lure():
	return PlayerData.LURE_DATA[PlayerData.lure_selected].effect_id

func _usable_bait(rarity, amount = 0):
	for bait in BAIT_POWER:
		if BAIT_POWER[bait] >= rarity and PlayerData.bait_unlocked.has(bait) and PlayerData.bait_inv[bait] >= amount:
			return bait
	return ""

func _current_tab():
	var type = "ocean"
	var type_lock = false
	for zone in player.fishing_area.get_overlapping_areas():
		if zone.is_in_group("fish_zone"):
			if zone.fish_type != "":
				type = zone.fish_type
			type_lock = zone.type_lock
	if not type_lock:
		type = {"salty": "ocean", "fresh": "lake"}.get(player.rod_cast_data, type)
	for tab in JOURNAL_TABS:
		if type in JOURNAL_TABS[tab]:
			return tab
	return "Misc"

func _title(rarity):
	return PlayerData.QUALITY_DATA[rarity].title.strip_edges()

func _percent(rarity, tab):
	var total = 0
	var caught = 0
	for category in JOURNAL_TABS[tab]:
		for entry in PlayerData.journal_logs.get(category, {}).values():
			total += 1
			if entry.quality.has(rarity):
				caught += 1
	return int(100.0 * caught / total) if total > 0 else 0

func _best_percent(rarity):
	var best = 0
	for tab in JOURNAL_TABS:
		best = max(best, _percent(rarity, tab))
	return best

func _is_water_complete(rarity):
	return _percent(rarity, "Freshwater") == 100 and _percent(rarity, "Saltwater") == 100

func _is_complete(rarity):
	return _is_water_complete(rarity) and _percent(rarity, "Misc") == 100

func _is_everything_complete():
	for rarity in PlayerData.ITEM_QUALITIES.values():
		if not _is_complete(rarity):
			return false
	return true

func _on_journal_update():
	if not is_instance_valid(player):
		return
	if locked != OFF and _is_complete(locked):
		_send_gold_notification(_title(locked) + " is complete! Lock removed.")
		_set_lock(OFF)
	_refresh_menu()
	if _is_everything_complete() and not _was_celebrated():
		get_tree().create_timer(1.5).connect("timeout", self, "_celebrate")

func _was_celebrated():
	var file = ConfigFile.new()
	file.load(LOCK_PATH)
	return file.get_value("celebrated", str(UserSave.current_loaded_slot), false)

func _celebrate():
	if not is_instance_valid(player) or not is_instance_valid(player.hud) or not _is_everything_complete() or _was_celebrated():
		return
	_save_value("celebrated", str(UserSave.current_loaded_slot), true)
	_send_gold_notification("You caught everything. Every fish, every rarity. Go touch some grass!")
	GlobalAudio._play_sound("jingle_win")
	var layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var screen = Control.new()
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.set_anchors_preset(Control.PRESET_WIDE)
	layer.add_child(screen)
	_add_sparkles(screen, 150, 3.0)
	var tween = layer.create_tween()
	tween.tween_property(screen, "modulate:a", 0.0, 1.5).set_delay(3.5)
	tween.tween_callback(layer, "queue_free")

func _add_menu(bait_menu):
	var row = HBoxContainer.new()
	row.anchor_top = 1.0
	row.anchor_right = 1.0
	row.anchor_bottom = 1.0
	row.margin_top = 8
	row.margin_bottom = 56
	bait_menu.add_child(row)

	for rarity in range(OFF, PlayerData.ITEM_QUALITIES.size()):
		var button = Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.connect("pressed", self, "_on_button_pressed", [rarity])
		button.connect("mouse_entered", self, "_on_button_hover", [rarity])
		row.add_child(button)
		buttons[rarity] = button
	trophy = Button.new()
	trophy.disabled = true
	trophy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(trophy)
	_style_button(trophy, DARK_GOLD)
	bait_menu.connect("visibility_changed", self, "_refresh_menu")
	_refresh_menu()

func _refresh_menu():
	if not is_instance_valid(player):
		return
	var everything = _is_everything_complete()
	trophy.visible = everything
	trophy.text = "Journal Complete  -  %d fish caught" % PlayerData.fish_caught
	for rarity in buttons:
		var button = buttons[rarity]
		button.visible = not everything
		button.modulate = Color.white if rarity == locked else Color(0.7, 0.7, 0.7)
		if rarity == OFF:
			button.text = "No lock"
			continue
		var percent = _best_percent(rarity)
		var unlocked = percent >= config.UnlockPercent
		var complete = _is_complete(rarity)
		button.text = _title(rarity) + ("" if unlocked else " %d%%" % percent)
		button.disabled = complete or not unlocked or _usable_bait(rarity) == ""
		if _is_water_complete(rarity):
			_style_button(button, DARK_GOLD if complete else PALE)
			button.modulate = Color.white if complete or rarity == locked else Color(0.85, 0.85, 0.85)

func _style_button(button, color):
	var states = {"disabled": "font_color_disabled"}
	if color == PALE:
		states = {"normal": "font_color", "hover": "font_color_hover", "pressed": "font_color_pressed", "focus": "font_color_focus"}
	for state in states:
		button.add_stylebox_override(state, _rounded_box(color))
		button.add_color_override(states[state], BROWN)
	if button.get_child_count() == 0:
		_add_sparkles(button)

func _set_lock(rarity):
	locked = rarity
	_save_value("lock", "rarity", locked)
	_refresh_menu()
	PlayerData.emit_signal("_bait_update")

func _save_value(section, key, value):
	var file = ConfigFile.new()
	file.load(LOCK_PATH)
	file.set_value(section, key, value)
	file.save(LOCK_PATH)

func _on_button_pressed(rarity):
	if rarity != OFF:
		var bait = _usable_bait(rarity, _amount_needed(rarity, _selected_lure()))
		PlayerData.bait_selected = bait if bait != "" else _usable_bait(rarity)
	_set_lock(rarity)

func _on_button_hover(rarity):
	_clear_highlights()
	var info = player.hud.get_node("main/bait_menu/Panel3/bait_info")
	if rarity == OFF:
		info.bbcode_text = "[color=#6a4420]No lock[/color]\nEvery rarity can be caught."
		return
	var title = _title(rarity)
	var text = "[color=#6a4420]" + title + " lock[/color]"
	for tab in JOURNAL_TABS:
		var percent = _percent(rarity, tab)
		var line = "%s %d%%" % [tab, percent]
		if percent == 100:
			line = "  " + line
			_add_highlight(info, line, text.count("\n") + 1)
			line = "[color=#%s]%s[/color]" % [GOLD.to_html(false), line]
		text += "\n" + line
	if _is_complete(rarity):
		text += "\n\nCompleted! Nothing left to catch."
	else:
		var lure = _selected_lure()
		var needed = _amount_needed(rarity, lure)
		text += "\n\nNeeds: %s\nBait per catch: %d" % [_bait_needed(rarity), needed]
		if lure != "gold":
			text += "\n%d%% chance to use %d" % [25 if lure in EXTRA_BAIT_LURES else config.DoubleBaitChance, needed * 2]
		elif config.GoldenHookMissingChance > 0:
			text += "\n%d%% chance of a missing %s" % [config.GoldenHookMissingChance, "Misc catch" if _is_water_complete(rarity) else "fish"]
		if _best_percent(rarity) < config.UnlockPercent:
			text += "\nUnlocks at %d%%" % config.UnlockPercent
	info.bbcode_text = text

func _add_highlight(info, line, index):
	var font = info.get_font("normal_font")
	var highlight = Panel.new()
	highlight.show_behind_parent = true
	highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	highlight.add_stylebox_override("panel", _rounded_box(BROWN))
	highlight.rect_position = Vector2(0, index * (font.get_height() + info.get_constant("line_separation")))
	highlight.rect_size = Vector2(font.get_string_size(line).x + 8, font.get_height())
	info.add_child(highlight)
	highlight.add_to_group("rarity_lock_highlight")
	_add_sparkles(highlight)

func _clear_highlights():
	get_tree().call_group("rarity_lock_highlight", "queue_free")

func _rounded_box(color):
	var box = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(12)
	return box

func _add_sparkles(control, amount = 8, size = 1.2):
	var fade = Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.5, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var sparkles = CPUParticles2D.new()
	sparkles.texture = SPARKLE
	sparkles.color = Color("fff0a0")
	sparkles.amount = amount
	sparkles.lifetime = 1.5
	sparkles.preprocess = 2.0
	sparkles.gravity = Vector2.ZERO
	sparkles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	sparkles.scale_amount = size
	sparkles.scale_amount_random = 0.6
	sparkles.scale_amount_curve = fade
	control.add_child(sparkles)
	control.connect("resized", self, "_fit_sparkles", [control, sparkles])
	_fit_sparkles(control, sparkles)

func _fit_sparkles(control, sparkles):
	sparkles.position = control.rect_size / 2.0
	sparkles.emission_rect_extents = control.rect_size / 2.0

func _send_gold_notification(text):
	PlayerData._send_notification(text)
	var popups = player.hud.get_node("notif_popup/Control/VBoxContainer")
	var label = popups.get_child(popups.get_child_count() - 1).get_node("RichTextLabel")
	label.add_color_override("font_color", BROWN)
	var panel = label.get_node("Panel")
	panel.add_stylebox_override("panel", _rounded_box(DARK_GOLD))
	_add_sparkles(panel)

func _on_item_listed(button):
	button.connect("mouse_entered", self, "_clear_highlights")
	_queue_labels()

func _queue_labels():
	if not labels_queued:
		labels_queued = true
		call_deferred("_update_labels")

func _update_labels():
	labels_queued = false
	if not is_instance_valid(player) or not is_instance_valid(player.hud):
		return
	var selected = PlayerData.bait_selected
	var suffix = ""
	if locked != OFF and config.ShowBaitCost:
		suffix = "/%d" % _amount_needed(locked, _selected_lure())

	var counter = player.hud.get_node("main/in_game/bait")
	counter.margin_left = counter_margin
	if selected != "":
		counter.get_node("HBoxContainer/Label").text = "x%d%s" % [PlayerData.bait_inv[selected], suffix]
		if suffix != "":
			counter.margin_left -= 50

	var listed = []
	for button in player.hud.get_node("%bait_list").get_children():
		if not button.is_queued_for_deletion():
			listed.append(button)
	for bait in PlayerData.bait_inv:
		if listed.empty():
			return
		if not PlayerData.bait_unlocked.has(bait):
			continue
		var button = listed.pop_front()
		if bait != "":
			button.text = "%s x%d%s" % [PlayerData.BAIT_DATA[bait].name, PlayerData.bait_inv[bait], suffix]
			if bait == selected:
				button.text += " (selected)"
			if BAIT_POWER.get(bait, 0) < locked:
				button.disabled = true
