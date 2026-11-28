extends Control
class_name VNDebugEditor

const SCRIPT_FILES := ["res_script.vn", "res_prologo.vn", "res_cap1.vn"]
const MANIFEST_PATH := "res://data/res_manifest.json"
const SOURCE_LANG := "pt"
const TARGET_LANG := "en"

@onready var file_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/TopBarHBox/FileOption
@onready var label_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/TopBarHBox/LabelOption
@onready var save_reload_btn: Button = $PanelContainer/MarginContainer/VBoxContainer/TopBarHBox/SaveReloadButton
@onready var close_btn: Button = $PanelContainer/MarginContainer/VBoxContainer/TopBarHBox/CloseButton
@onready var status_label: Label = $PanelContainer/MarginContainer/VBoxContainer/StatusLabel
@onready var tab_container: TabContainer = $PanelContainer/MarginContainer/VBoxContainer/TabContainer

@onready var cmd_type_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/Roteiro/CommandBuilderPanel/VBoxContainer/CmdTypeHBox/CmdTypeOption
@onready var param1_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/Roteiro/CommandBuilderPanel/VBoxContainer/CmdTypeHBox/Param1Option
@onready var param2_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/Roteiro/CommandBuilderPanel/VBoxContainer/CmdTypeHBox/Param2Option
@onready var param3_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/Roteiro/CommandBuilderPanel/VBoxContainer/CmdTypeHBox/Param3Option
@onready var insert_cmd_btn: Button = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/Roteiro/CommandBuilderPanel/VBoxContainer/CmdTypeHBox/InsertCmdButton
@onready var cmd_line_edit: LineEdit = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/Roteiro/CommandBuilderPanel/VBoxContainer/CmdTextHBox/CmdLineEdit
@onready var apply_line_btn: Button = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/Roteiro/CommandBuilderPanel/VBoxContainer/CmdTextHBox/ApplyLineButton
@onready var script_lines_vbox: VBoxContainer = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/Roteiro/ScriptLinesScroll/ScriptLinesVBox

@onready var only_untranslated_check: CheckButton = $"PanelContainer/MarginContainer/VBoxContainer/TabContainer/Tradução/TransFilterHBox/OnlyUntranslatedCheck"
@onready var entries_vbox: VBoxContainer = $"PanelContainer/MarginContainer/VBoxContainer/TabContainer/Tradução/TransScroll/EntriesVBox"

@onready var ui_section_option: OptionButton = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/UI/UIFilterHBox/UISectionOption
@onready var ui_only_pending_check: CheckButton = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/UI/UIFilterHBox/UIOnlyPendingCheck
@onready var new_ui_key_edit: LineEdit = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/UI/UIFilterHBox/NewUIKeyEdit
@onready var add_ui_key_btn: Button = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/UI/UIFilterHBox/AddUIKeyButton
@onready var ui_entries_vbox: VBoxContainer = $PanelContainer/MarginContainer/VBoxContainer/TabContainer/UI/UIScroll/UIEntriesVBox

var stage_controller: VNStageController = null

var _manifest: Dictionary = {}
var _pt_lines: PackedStringArray = []
var _en_lines: PackedStringArray = []
var _label_ranges: Dictionary = {}
var _selected_line_idx := -1
var _active_editors: Array[Dictionary] = []

var _pt_ui_data: Dictionary = {}
var _en_ui_data: Dictionary = {}
var _active_ui_editors: Array[Dictionary] = [] # { "section": String, "key": String, "pt_edit": LineEdit, "en_edit": LineEdit }

func _ready() -> void:
	_load_manifest_data()
	for fname in SCRIPT_FILES:
		file_option.add_item(fname)
	for cmd_label in ["Diálogo", "Narração", "Cenário (scene)", "Personagem (show)", "Ocultar (hide)", "Áudio (play)", "Parar áudio (stop)", "Transição (with)", "Pausa (pause)"]:
		cmd_type_option.add_item(cmd_label)
	file_option.item_selected.connect(func(_i: int): _load_selected_file())
	label_option.item_selected.connect(func(_i: int): _refresh_all_views())
	cmd_type_option.item_selected.connect(func(_i: int): _on_cmd_type_changed())
	param1_option.item_selected.connect(func(_i: int): _on_param1_changed())
	insert_cmd_btn.pressed.connect(_insert_built_command)
	apply_line_btn.pressed.connect(_update_selected_line)
	only_untranslated_check.toggled.connect(func(_b: bool): _rebuild_translation_rows())
	ui_section_option.item_selected.connect(func(_i: int): _rebuild_ui_rows())
	ui_only_pending_check.toggled.connect(func(_b: bool): _rebuild_ui_rows())
	add_ui_key_btn.pressed.connect(_add_new_ui_key)
	save_reload_btn.pressed.connect(_save_and_reload)
	close_btn.pressed.connect(_close_editor)
	_on_cmd_type_changed()
	_load_selected_file()
	_load_ui_json_files()

func bind_stage(stage: VNStageController) -> void:
	stage_controller = stage
	if is_node_ready():
		_sync_to_current_stage()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F12 or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_close_editor()

func _close_editor() -> void:
	if is_instance_valid(stage_controller):
		stage_controller.toggle_debug_editor()
	else:
		queue_free()

func _load_manifest_data() -> void:
	var raw := _read_file_text(MANIFEST_PATH)
	if raw.is_empty():
		return
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		_manifest = parsed

func _sync_to_current_stage() -> void:
	if not is_instance_valid(stage_controller):
		return
	var target_lbl := stage_controller.current_label
	for f_idx in range(SCRIPT_FILES.size()):
		var pt_path := "res://data/%s/%s" % [SOURCE_LANG, SCRIPT_FILES[f_idx]]
		if not FileAccess.file_exists(pt_path):
			continue
		var txt := _read_file_text(pt_path)
		if ("== %s ==" % target_lbl) in txt or ("==%s==" % target_lbl) in txt:
			file_option.select(f_idx)
			_load_selected_file()
			for l_idx in range(label_option.item_count):
				if label_option.get_item_text(l_idx) == target_lbl:
					label_option.select(l_idx)
					_refresh_all_views()
					return

func _load_selected_file() -> void:
	var fname := file_option.get_item_text(file_option.selected)
	var pt_path := "res://data/%s/%s" % [SOURCE_LANG, fname]
	var en_path := "res://data/%s/%s" % [TARGET_LANG, fname]
	_pt_lines = _read_file_text(pt_path).split("\n")
	if FileAccess.file_exists(en_path):
		_en_lines = _read_file_text(en_path).split("\n")
	else:
		_en_lines = _pt_lines.duplicate()

	while _en_lines.size() < _pt_lines.size():
		_en_lines.append(_pt_lines[_en_lines.size()])
	_index_labels()
	_refresh_all_views()

func _index_labels() -> void:
	_label_ranges.clear()
	label_option.clear()
	var current_lbl := ""
	var start_idx := 0
	for i in range(_pt_lines.size()):
		var trimmed := _pt_lines[i].strip_edges()
		if trimmed.begins_with("==") and trimmed.ends_with("=="):
			if not current_lbl.is_empty():
				_label_ranges[current_lbl] = Vector2i(start_idx, i - 1)
			current_lbl = trimmed.trim_prefix("==").trim_suffix("==").strip_edges()
			start_idx = i + 1
			label_option.add_item(current_lbl)
	if not current_lbl.is_empty():
		_label_ranges[current_lbl] = Vector2i(start_idx, _pt_lines.size() - 1)

func _refresh_all_views() -> void:
	_selected_line_idx = -1
	_rebuild_script_rows()
	_rebuild_translation_rows()

func _on_cmd_type_changed() -> void:
	param1_option.clear()
	param2_option.clear()
	param3_option.clear()
	param1_option.visible = true
	param2_option.visible = false
	param3_option.visible = false
	cmd_line_edit.visible = false
	match cmd_type_option.selected:
		0: # Diálogo
			var chars: Dictionary = _manifest.get("characters", {})
			for c_id in chars.keys():
				param1_option.add_item(str(c_id))
			cmd_line_edit.visible = true
			cmd_line_edit.placeholder_text = "Texto da fala do personagem..."
		1: # Narração
			param1_option.visible = false
			cmd_line_edit.visible = true
			cmd_line_edit.placeholder_text = "Texto da narração..."
		2: # Cenário (scene)
			param1_option.add_item("black")
			for bg_id in (_manifest.get("backgrounds", {}) as Dictionary).keys():
				param1_option.add_item(str(bg_id))
			for cg_id in (_manifest.get("cgs", {}) as Dictionary).keys():
				param1_option.add_item(str(cg_id))
			param2_option.visible = true
			for tr_name in ["(sem transição)", "fade", "dissolve", "fade(0.5, 0.2, 0.5)"]:
				param2_option.add_item(tr_name)
		3: # Personagem (show)
			for c_id in (_manifest.get("layered_characters", {}) as Dictionary).keys():
				param1_option.add_item(str(c_id))
			for ov_id in (_manifest.get("overlays", {}) as Dictionary).keys():
				param1_option.add_item(str(ov_id))
			param2_option.visible = true
			param3_option.visible = true
			for pos_id in ["(manter posição)", "center", "left", "right", "ladoEsquerdo"]:
				param3_option.add_item(pos_id)
			_on_param1_changed()
		4: # Ocultar (hide)
			for c_id in (_manifest.get("layered_characters", {}) as Dictionary).keys():
				param1_option.add_item(str(c_id))
			param2_option.visible = true
			param2_option.add_item("(sem transição)")
			param2_option.add_item("dissolve")
		5: # Áudio (play)
			param1_option.add_item("music")
			param1_option.add_item("sound")
			param2_option.visible = true
			for track_id in (_manifest.get("audio", {}) as Dictionary).keys():
				param2_option.add_item(str(track_id))
			param3_option.visible = true
			param3_option.add_item("loop")
			param3_option.add_item("noloop")
		6: # Parar áudio (stop)
			param1_option.add_item("music")
			param1_option.add_item("sound")
			param2_option.visible = true
			param2_option.add_item("fadeout 1.0")
			param2_option.add_item("(imediato)")
		7: # Transição (with)
			for tr_name in ["dissolve", "fade", "fade(0.4, 0.1, 0.4)"]:
				param1_option.add_item(tr_name)
		8: # Pausa (pause)
			for dur in ["0.5", "1.0", "2.0", "(aguardar clique)"]:
				param1_option.add_item(dur)

func _on_param1_changed() -> void:
	if cmd_type_option.selected != 3 or param1_option.item_count == 0:
		return
	param2_option.clear()
	param2_option.add_item("(padrão)")
	var char_id := param1_option.get_item_text(param1_option.selected)
	var layered: Dictionary = _manifest.get("layered_characters", {}).get(char_id, {})
	var groups: Dictionary = layered.get("groups", {})
	for grp_name in groups.keys():
		var items: Dictionary = (groups[grp_name] as Dictionary).get("items", {})
		for attr_name in items.keys():
			param2_option.add_item(str(attr_name))

func _build_command_string() -> String:
	var p1 := param1_option.get_item_text(param1_option.selected) if param1_option.visible and param1_option.item_count > 0 else ""
	var p2 := param2_option.get_item_text(param2_option.selected) if param2_option.visible and param2_option.item_count > 0 else ""
	var p3 := param3_option.get_item_text(param3_option.selected) if param3_option.visible and param3_option.item_count > 0 else ""
	var txt := cmd_line_edit.text.strip_edges().replace('"', '\\"')
	match cmd_type_option.selected:
		0:
			return '%s "%s"' % [p1, txt]
		1:
			return '"%s"' % txt
		2:
			return "scene %s" % p1 if p2.begins_with("(") else "scene %s with %s" % [p1, p2]
		3:
			var out := "show %s" % p1
			if not p2.begins_with("("):
				out += " %s" % p2
			if not p3.begins_with("("):
				out += " at %s" % p3
			return out
		4:
			return "hide %s" % p1 if p2.begins_with("(") else "hide %s with %s" % [p1, p2]
		5:
			return "play %s %s %s" % [p1, p2, p3]
		6:
			return "stop %s" % p1 if p2.begins_with("(") else "stop %s %s" % [p1, p2]
		7:
			return "with %s" % p1
		8:
			return "pause" if p1.begins_with("(") else "pause %s" % p1
	return ""

func _insert_built_command() -> void:
	if label_option.item_count == 0:
		return
	var new_line := _build_command_string()
	if new_line.is_empty():
		return
	var lbl_name := label_option.get_item_text(label_option.selected)
	var bounds: Vector2i = _label_ranges[lbl_name]
	var insert_at := _selected_line_idx + 1 if _selected_line_idx >= bounds.x else bounds.y + 1
	var indent := ""
	if insert_at - 1 >= bounds.x and insert_at - 1 < _pt_lines.size():
		var prev := _pt_lines[insert_at - 1]
		var trimmed_prev := prev.strip_edges()
		indent = prev.substr(0, prev.length() - prev.lstrip(" \t").length())
		if trimmed_prev.ends_with(":") or trimmed_prev.begins_with(">"):
			indent += "\t"
	var formatted_line := indent + new_line
	_pt_lines.insert(insert_at, formatted_line)
	_en_lines.insert(insert_at, formatted_line)
	cmd_line_edit.text = ""
	_index_labels()
	for l_idx in range(label_option.item_count):
		if label_option.get_item_text(l_idx) == lbl_name:
			label_option.select(l_idx)
			break
	_selected_line_idx = insert_at
	_rebuild_script_rows()
	_rebuild_translation_rows()

func _update_selected_line() -> void:
	if _selected_line_idx < 0 or _selected_line_idx >= _pt_lines.size():
		status_label.text = "Selecione uma linha na lista abaixo antes de atualizar."
		return
	var old_line := _pt_lines[_selected_line_idx]
	var indent := old_line.substr(0, old_line.length() - old_line.lstrip(" \t").length())
	var raw_input := cmd_line_edit.text.strip_edges()
	if raw_input.is_empty():
		return
	_pt_lines[_selected_line_idx] = indent + raw_input
	if _extract_translatable_line(indent + raw_input).is_empty():
		_en_lines[_selected_line_idx] = indent + raw_input
	_rebuild_script_rows()
	_rebuild_translation_rows()

func _delete_script_line(line_idx: int) -> void:
	if line_idx < 0 or line_idx >= _pt_lines.size():
		return
	var lbl_name := label_option.get_item_text(label_option.selected)
	_pt_lines.remove_at(line_idx)
	if line_idx < _en_lines.size():
		_en_lines.remove_at(line_idx)
	_index_labels()
	for l_idx in range(label_option.item_count):
		if label_option.get_item_text(l_idx) == lbl_name:
			label_option.select(l_idx)
			break
	_selected_line_idx = -1
	_rebuild_script_rows()
	_rebuild_translation_rows()

func _rebuild_script_rows() -> void:
	for child in script_lines_vbox.get_children():
		child.queue_free()
	if label_option.item_count == 0:
		return
	var lbl_name := label_option.get_item_text(label_option.selected)
	var bounds: Vector2i = _label_ranges.get(lbl_name, Vector2i.ZERO)
	for i in range(bounds.x, bounds.y + 1):
		var raw_line := _pt_lines[i]
		if raw_line.strip_edges().is_empty():
			continue
		var row_hbox := HBoxContainer.new()
		row_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_hbox.add_theme_constant_override("separation", 8)
		var line_btn := Button.new()
		line_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line_btn.custom_minimum_size.x = 0
		line_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		line_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var marker := "▶ " if i == _selected_line_idx else "   "
		line_btn.text = "%s%03d | %s" % [marker, i + 1, raw_line]
		var target_i := i
		line_btn.pressed.connect(func():
			_selected_line_idx = target_i
			cmd_line_edit.visible = true
			cmd_line_edit.text = _pt_lines[target_i].strip_edges()
			_rebuild_script_rows()
		)
		row_hbox.add_child(line_btn)
		if is_instance_valid(stage_controller):
			var play_btn := Button.new()
			play_btn.text = "Testar"
			play_btn.pressed.connect(func(): _preview_line_in_stage(lbl_name, target_i))
			row_hbox.add_child(play_btn)
		var del_btn := Button.new()
		del_btn.text = "X"
		del_btn.pressed.connect(func(): _delete_script_line(target_i))
		row_hbox.add_child(del_btn)
		script_lines_vbox.add_child(row_hbox)

func _rebuild_translation_rows() -> void:
	for child in entries_vbox.get_children():
		child.queue_free()
	_active_editors.clear()
	if label_option.item_count == 0:
		status_label.text = "Nenhuma label encontrada neste arquivo."
		return
	var lbl_name := label_option.get_item_text(label_option.selected)
	var bounds: Vector2i = _label_ranges.get(lbl_name, Vector2i.ZERO)
	var only_pending := only_untranslated_check.button_pressed
	var total_translatable := 0
	var pending_count := 0
	for i in range(bounds.x, bounds.y + 1):
		var pt_parsed := _extract_translatable_line(_pt_lines[i])
		if pt_parsed.is_empty():
			continue
		total_translatable += 1
		var en_parsed := _extract_translatable_line(_en_lines[i])
		var pt_text: String = pt_parsed["text"]
		var en_text: String = en_parsed.get("text", pt_text)
		var is_pending := (en_text == pt_text or en_text.strip_edges().is_empty())
		if is_pending:
			pending_count += 1
		if only_pending and not is_pending:
			continue
		var row_panel := PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row_vbox := VBoxContainer.new()
		row_vbox.add_theme_constant_override("separation", 6)
		row_panel.add_child(row_vbox)
		var header_hbox := HBoxContainer.new()
		row_vbox.add_child(header_hbox)
		var tag_lbl := Label.new()
		tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var spk: String = pt_parsed["speaker"]
		tag_lbl.text = "Linha %d  |  %s" % [i + 1, spk if not spk.is_empty() else pt_parsed["kind"]]
		header_hbox.add_child(tag_lbl)
		if is_instance_valid(stage_controller):
			var preview_btn := Button.new()
			preview_btn.text = "Testar cena"
			var target_line := i
			preview_btn.pressed.connect(func(): _preview_line_in_stage(lbl_name, target_line))
			header_hbox.add_child(preview_btn)
		var cols_hbox := HBoxContainer.new()
		cols_hbox.add_theme_constant_override("separation", 12)
		row_vbox.add_child(cols_hbox)
		var pt_box := TextEdit.new()
		pt_box.text = pt_text
		pt_box.editable = false
		pt_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		pt_box.custom_minimum_size = Vector2(0, 68)
		pt_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols_hbox.add_child(pt_box)
		var en_box := TextEdit.new()
		en_box.text = en_text
		en_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		en_box.custom_minimum_size = Vector2(0, 68)
		en_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols_hbox.add_child(en_box)
		entries_vbox.add_child(row_panel)
		_active_editors.append({"line_idx": i, "text_edit": en_box})
	status_label.text = "Label '%s': %d falas traduzíveis (%d pendentes em EN)" % [lbl_name, total_translatable, pending_count]

func _extract_translatable_line(raw_line: String) -> Dictionary:
	var trimmed := raw_line.strip_edges()
	if trimmed.is_empty() or trimmed.begins_with("#"):
		return {}
	var first_q := raw_line.find('"')
	var last_q := raw_line.rfind('"')
	if first_q == -1 or last_q <= first_q:
		return {}
	var prefix := raw_line.substr(0, first_q).strip_edges()
	var inner_text := raw_line.substr(first_q + 1, last_q - first_q - 1).replace('\\"', '"')
	if prefix.is_empty():
		return {"kind": "Narração", "speaker": "", "text": inner_text}
	if prefix.begins_with(">"):
		return {"kind": "Opção de menu", "speaker": "", "text": inner_text}
	if prefix == "show text":
		return {"kind": "Texto central", "speaker": "", "text": inner_text}
	if prefix.begins_with("input "):
		return {"kind": "Input prompt", "speaker": "", "text": inner_text}
	if not " " in prefix and not prefix.begins_with("$"):
		return {"kind": "Diálogo", "speaker": prefix, "text": inner_text}
	return {}

func _replace_quoted_text(raw_line: String, new_text: String) -> String:
	var first_q := raw_line.find('"')
	var last_q := raw_line.rfind('"')
	if first_q == -1 or last_q <= first_q:
		return raw_line
	var clean_single_line := new_text.replace("\n", " ").replace('"', '\\"')
	return raw_line.substr(0, first_q + 1) + clean_single_line + raw_line.substr(last_q)

func _load_ui_json_files() -> void:
	var pt_raw := _read_file_text("res://data/%s/ui.json" % SOURCE_LANG)
	var en_raw := _read_file_text("res://data/%s/ui.json" % TARGET_LANG)
	var pt_parsed: Variant = JSON.parse_string(pt_raw)
	var en_parsed: Variant = JSON.parse_string(en_raw)
	_pt_ui_data = pt_parsed.duplicate(true) if pt_parsed is Dictionary else {}
	_en_ui_data = en_parsed.duplicate(true) if en_parsed is Dictionary else {}
	ui_section_option.clear()
	for sec_key in _pt_ui_data.keys():
		if _pt_ui_data[sec_key] is Dictionary:
			ui_section_option.add_item(str(sec_key))
	_rebuild_ui_rows()

func _flush_active_ui_edits() -> void:
	for item in _active_ui_editors:
		var sec: String = item["section"]
		var k: String = item["key"]
		var pt_val: String = (item["pt_edit"] as LineEdit).text
		var en_val: String = (item["en_edit"] as LineEdit).text
		if not _pt_ui_data.has(sec):
			_pt_ui_data[sec] = {}
		if not _en_ui_data.has(sec):
			_en_ui_data[sec] = {}
		(_pt_ui_data[sec] as Dictionary)[k] = pt_val
		(_en_ui_data[sec] as Dictionary)[k] = en_val

func _rebuild_ui_rows() -> void:
	_flush_active_ui_edits()
	for child in ui_entries_vbox.get_children():
		child.queue_free()
	_active_ui_editors.clear()
	if ui_section_option.item_count == 0:
		return
	var sec_name := ui_section_option.get_item_text(ui_section_option.selected)
	var pt_sec: Dictionary = _pt_ui_data.get(sec_name, {})
	var en_sec: Dictionary = _en_ui_data.get(sec_name, {})
	var only_pending := ui_only_pending_check.button_pressed
	for k in pt_sec.keys():
		var key_str := str(k)
		var pt_val := str(pt_sec[k])
		var en_val := str(en_sec.get(k, pt_val))
		var is_pending := (en_val == pt_val or en_val.strip_edges().is_empty())
		if only_pending and not is_pending:
			continue
		var row_hbox := HBoxContainer.new()
		row_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_hbox.add_theme_constant_override("separation", 10)
		var key_lbl := Label.new()
		key_lbl.text = key_str
		key_lbl.custom_minimum_size = Vector2(180, 0)
		row_hbox.add_child(key_lbl)
		var pt_edit := LineEdit.new()
		pt_edit.text = pt_val
		pt_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_hbox.add_child(pt_edit)
		var en_edit := LineEdit.new()
		en_edit.text = en_val
		en_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_hbox.add_child(en_edit)
		ui_entries_vbox.add_child(row_hbox)
		_active_ui_editors.append({
			"section": sec_name,
			"key": key_str,
			"pt_edit": pt_edit,
			"en_edit": en_edit
		})

func _add_new_ui_key() -> void:
	if ui_section_option.item_count == 0:
		return
	var new_key := new_ui_key_edit.text.strip_edges()
	if new_key.is_empty():
		return
	_flush_active_ui_edits()
	var sec_name := ui_section_option.get_item_text(ui_section_option.selected)
	if not _pt_ui_data.has(sec_name):
		_pt_ui_data[sec_name] = {}
	if not _en_ui_data.has(sec_name):
		_en_ui_data[sec_name] = {}
	(_pt_ui_data[sec_name] as Dictionary)[new_key] = ""
	(_en_ui_data[sec_name] as Dictionary)[new_key] = ""
	new_ui_key_edit.text = ""
	_rebuild_ui_rows()

func _save_and_reload() -> void:
	for item in _active_editors:
		var idx: int = item["line_idx"]
		var edit: TextEdit = item["text_edit"]
		var base_line := _en_lines[idx] if idx < _en_lines.size() else _pt_lines[idx]
		if _extract_translatable_line(base_line).is_empty():
			base_line = _pt_lines[idx]
		_en_lines[idx] = _replace_quoted_text(base_line, edit.text)
	_flush_active_ui_edits()
	var fname := file_option.get_item_text(file_option.selected)
	_write_global_file("res://data/%s/%s" % [SOURCE_LANG, fname], "\n".join(_pt_lines))
	_write_global_file("res://data/%s/%s" % [TARGET_LANG, fname], "\n".join(_en_lines))
	if not _pt_ui_data.is_empty():
		_write_global_file("res://data/%s/ui.json" % SOURCE_LANG, JSON.stringify(_pt_ui_data, "\t"))
	if not _en_ui_data.is_empty():
		_write_global_file("res://data/%s/ui.json" % TARGET_LANG, JSON.stringify(_en_ui_data, "\t"))
	GlobalData.set_language(GlobalData.settings.get("language", SOURCE_LANG))
	if is_instance_valid(stage_controller):
		stage_controller.hot_reload_current_script()
	status_label.text = "Salvo (%s + ui.json) e recarregado!" % fname
	_rebuild_script_rows()
	_rebuild_translation_rows()
	_rebuild_ui_rows()

func _write_global_file(res_path: String, content: String) -> void:
	var global_path := ProjectSettings.globalize_path(res_path)
	DirAccess.make_dir_recursive_absolute(global_path.get_base_dir())
	var file := FileAccess.open(global_path, FileAccess.WRITE)
	if file:
		file.store_string(content)
		file.close()

func _preview_line_in_stage(lbl_name: String, target_line: int) -> void:
	if not is_instance_valid(stage_controller):
		return
	var bounds: Vector2i = _label_ranges.get(lbl_name, Vector2i.ZERO)
	var event_idx := 0
	for i in range(bounds.x, target_line):
		var trimmed := _pt_lines[i].strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#") or trimmed.begins_with(">"):
			continue
		event_idx += 1
	stage_controller.hot_reload_current_script(lbl_name, event_idx)

func _read_file_text(res_path: String) -> String:
	var file := FileAccess.open(res_path, FileAccess.READ)
	if not file:
		return ""
	var txt := file.get_as_text()
	file.close()
	return txt
