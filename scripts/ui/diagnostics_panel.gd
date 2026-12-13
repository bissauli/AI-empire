class_name DiagnosticsPanel
extends CanvasLayer

signal closed()

const SCENE_PATH: String = "res://scenes/ui/diagnostics_panel.tscn"

var _title_lbl: Label = null
var _close_btn: Button = null
var _power_header: Label = null
var _power_lbl: Label = null
var _power_bar: ProgressBar = null
var _thermal_header: Label = null
var _thermal_lbl: Label = null
var _thermal_status_lbl: Label = null
var _issues_header: Label = null
var _issues_list: VBoxContainer = null
var _conn_header: Label = null
var _conn_list: VBoxContainer = null


static func create_instance() -> DiagnosticsPanel:
	var packed := ResourceLoader.load(SCENE_PATH) as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		if inst is DiagnosticsPanel:
			return inst as DiagnosticsPanel
	return DiagnosticsPanel.new()


func _ready() -> void:
	layer = 28
	visible = false
	Loc.ensure_loaded()
	_bind_nodes()
	if _close_btn != null:
		_close_btn.pressed.connect(close_panel)
	if GameEvents != null and not GameEvents.input_bindings_changed.is_connected(_refresh_headers):
		GameEvents.input_bindings_changed.connect(_refresh_headers)
	_refresh_headers()


func _bind_nodes() -> void:
	var p := get_node_or_null("Dimmer/Panel/VBox")
	if p == null:
		return
	_title_lbl = p.get_node_or_null("Header/TitleLabel") as Label
	_close_btn = p.get_node_or_null("Header/BtnClose") as Button
	_power_header = p.get_node_or_null("SummaryRow/PowerBox/PowerHeader") as Label
	_power_lbl = p.get_node_or_null("SummaryRow/PowerBox/PowerLabel") as Label
	_power_bar = p.get_node_or_null("SummaryRow/PowerBox/PowerBar") as ProgressBar
	_thermal_header = p.get_node_or_null("SummaryRow/ThermalBox/ThermalHeader") as Label
	_thermal_lbl = p.get_node_or_null("SummaryRow/ThermalBox/ThermalLabel") as Label
	_thermal_status_lbl = p.get_node_or_null("SummaryRow/ThermalBox/ThermalStatusLabel") as Label
	_issues_header = p.get_node_or_null("IssuesHeader") as Label
	_issues_list = p.get_node_or_null("IssuesScroll/IssuesList") as VBoxContainer
	_conn_header = p.get_node_or_null("ConnectionsHeader") as Label
	_conn_list = p.get_node_or_null("ConnScroll/ConnList") as VBoxContainer


func _refresh_headers() -> void:
	if _title_lbl != null:
		_title_lbl.text = Loc.t("DIAG_TITLE")
	if _close_btn != null:
		_close_btn.text = Loc.t("DIAG_CLOSE", [BuildInput.get_action_key_label(&"toggle_diagnostics")])
	if _power_header != null:
		_power_header.text = Loc.t("DIAG_POWER_HEADER")
	if _thermal_header != null:
		_thermal_header.text = Loc.t("DIAG_THERMAL_HEADER")
	if _issues_header != null:
		_issues_header.text = Loc.t("DIAG_ISSUES_HEADER")


func toggle_panel() -> bool:
	if visible:
		close_panel()
	else:
		visible = true
	return visible


func close_panel() -> void:
	visible = false
	closed.emit()


func refresh(root_model: ContainerModel, graph: ConnectionGraph, all_models: Array[ContainerModel] = []) -> Dictionary:
	var models := _collect_unique_models(root_model, all_models)
	var total_draw := 0.0
	var total_cap := 0.0
	var total_heat := 0.0
	var total_cool := 0.0
	var issues: Array[String] = []

	for m in models:
		var pd := m.get_part_data()
		if pd == null:
			continue
		if m.is_rack():
			total_cap += m.get_total_power_capacity_w()
			total_draw += m.get_total_power_draw_w()
			total_heat += m.get_total_heat_w()
			total_cool += m.get_total_cooling_power()
		elif pd.category == PartData.Category.CHASSIS:
			# Avoid double counting chassis already nested inside rack
			if root_model == null or root_model.find_instance(m.instance_id) == null:
				total_draw += m.get_total_power_draw_w()
				total_cap += m.get_total_power_capacity_w()
				total_heat += m.get_total_heat_w()
				total_cool += m.get_total_cooling_power()
			var energized: bool = _is_container_energized(m.instance_id, graph)
			var boot_errs := CompatibilityEngine.diagnose_boot(m, energized)
			for err in boot_errs:
				issues.append("[%s] %s" % [pd.display_name, err])
			if not m.is_powered and boot_errs.is_empty():
				issues.append("[%s] Ready to power ON (currently OFF)." % pd.display_name)
			if pd.has_access_panel and m.panel_open:
				issues.append("[%s] Access panel is currently open." % pd.display_name)

	if graph != null:
		for edge in graph.edges:
			var fk := edge.from_key()
			var tk := edge.to_key()
			if edge.min_bend_violated:
				issues.append("[Cable %s] Bend radius violated (%s -> %s)." % [edge.cable_data_id, fk, tk])
			var pa: ConnectionGraph.PortNode = graph.ports.get(fk, null) as ConnectionGraph.PortNode
			if pa != null and pa.link_state == "polarity_err":
				issues.append("[Fiber %s] Polarity mismatch (%s -> %s)." % [edge.cable_data_id, fk, tk])

	if _power_lbl != null:
		_power_lbl.text = "%.0fW / %.0fW" % [total_draw, total_cap]
	if _power_bar != null:
		var pct := clampf((total_draw / maxf(total_cap, 1.0)) * 100.0, 0.0, 100.0) if total_cap > 0.0 else 0.0
		_power_bar.value = pct
		_power_bar.modulate = Color(1.0, 0.34, 0.34) if (total_cap > 0.0 and total_draw > total_cap) else Color(0.28, 0.90, 0.56)

	if _thermal_lbl != null:
		_thermal_lbl.text = "%.0fW heat / %.0fW cooling" % [total_heat, total_cool]
	if _thermal_status_lbl != null:
		var ratio := total_heat / maxf(total_cool, 1.0)
		if total_heat <= 0.1 or ratio <= 0.85:
			_thermal_status_lbl.text = Loc.t("DIAG_THERMAL_NOMINAL")
			_thermal_status_lbl.add_theme_color_override("font_color", Color(0.32, 0.95, 0.62))
		elif ratio <= 1.15:
			_thermal_status_lbl.text = Loc.t("DIAG_THERMAL_WARM")
			_thermal_status_lbl.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
		else:
			_thermal_status_lbl.text = Loc.t("DIAG_THERMAL_HOT")
			_thermal_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.34, 0.34))

	_populate_issues(issues)
	var conn_count := _populate_connections(graph)

	return {
		"power_draw_w": total_draw,
		"power_cap_w": total_cap,
		"heat_w": total_heat,
		"cooling_w": total_cool,
		"issues": issues,
		"connection_count": conn_count
	}


func _is_container_energized(container_id: String, graph: ConnectionGraph) -> bool:
	if graph == null:
		return false
	for pk in graph.ports.keys():
		var pn: ConnectionGraph.PortNode = graph.ports[pk] as ConnectionGraph.PortNode
		if pn != null and pn.container_id == container_id and pn.is_energized and pn.port_data != null:
			if pn.port_data.family == PortData.Family.POWER_AC or pn.port_data.family == PortData.Family.POWER_DC_INTERNAL:
				if pn.port_data.role == PortData.Role.SINK:
					return true
	return false


func _collect_unique_models(root_model: ContainerModel, extra: Array[ContainerModel]) -> Array[ContainerModel]:
	var out: Array[ContainerModel] = []
	var seen: Dictionary = {}
	var queue: Array[ContainerModel] = []
	if root_model != null:
		queue.append(root_model)
	for m in extra:
		if m != null:
			queue.append(m)
	while not queue.is_empty():
		var cur := queue.pop_front() as ContainerModel
		if cur == null or seen.has(cur.instance_id):
			continue
		seen[cur.instance_id] = true
		out.append(cur)
		for child in cur.installed_slots.values():
			if child is ContainerModel:
				queue.append(child as ContainerModel)
	return out


func _populate_issues(issues: Array[String]) -> void:
	if _issues_list == null:
		return
	for c in _issues_list.get_children():
		_issues_list.remove_child(c)
		c.queue_free()
	if issues.is_empty():
		var ok_lbl := Label.new()
		ok_lbl.text = Loc.t("DIAG_ALL_NOMINAL")
		ok_lbl.add_theme_color_override("font_color", Color(0.32, 0.96, 0.62))
		_issues_list.add_child(ok_lbl)
		return
	for iss in issues:
		var lbl := Label.new()
		lbl.text = "• " + iss
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.36))
		lbl.add_theme_font_size_override("font_size", 12)
		_issues_list.add_child(lbl)


func _populate_connections(graph: ConnectionGraph) -> int:
	if _conn_list == null:
		return 0
	for c in _conn_list.get_children():
		_conn_list.remove_child(c)
		c.queue_free()
	var edges: Array[ConnectionGraph.CableEdge] = []
	if graph != null:
		edges = graph.edges
	if _conn_header != null:
		_conn_header.text = Loc.t("DIAG_CONNECTIONS_HEADER", [edges.size()])
	if edges.is_empty():
		var none_lbl := Label.new()
		none_lbl.text = Loc.t("DIAG_NO_CONNECTIONS")
		none_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82))
		_conn_list.add_child(none_lbl)
		return 0
	for edge in edges:
		var fk := edge.from_key()
		var tk := edge.to_key()
		var cab: CableData = PartRegistry.get_cable_data(edge.cable_data_id)
		var cname: String = cab.display_name if cab != null else edge.cable_data_id
		var pa: ConnectionGraph.PortNode = graph.ports.get(fk, null) as ConnectionGraph.PortNode
		var state_txt: String = pa.link_state.to_upper() if pa != null else "UP"
		if pa != null and pa.negotiated_speed_gbps > 0.0:
			state_txt += " (%.1f Gbps)" % pa.negotiated_speed_gbps
		elif pa != null and pa.is_energized:
			state_txt = "ENERGIZED"
		var row := Label.new()
		row.text = "• %s : %s -> %s  [%s]" % [cname, fk, tk, state_txt]
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_theme_font_size_override("font_size", 12)
		_conn_list.add_child(row)
	return edges.size()
