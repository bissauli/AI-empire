class_name CableConnectionData
extends RefCounted

var cable_id: String = ""
var part_id: String = ""
var from_container_id: String = ""
var from_connector_id: String = ""
var to_container_id: String = ""
var to_connector_id: String = ""


static func create(
	p_cable_id: String,
	p_part_id: String,
	p_from_container: String,
	p_from_connector: String,
	p_to_container: String,
	p_to_connector: String
) -> CableConnectionData:
	var c := CableConnectionData.new()
	c.cable_id = p_cable_id
	c.part_id = p_part_id
	c.from_container_id = p_from_container
	c.from_connector_id = p_from_connector
	c.to_container_id = p_to_container
	c.to_connector_id = p_to_connector
	return c


func connects_endpoint(container_id: String, connector_id: String) -> bool:
	return (
		(from_container_id == container_id and from_connector_id == connector_id)
		or (to_container_id == container_id and to_connector_id == connector_id)
	)


func connects_container(container_id: String) -> bool:
	return from_container_id == container_id or to_container_id == container_id


func to_dict() -> Dictionary:
	return {
		"cable_id": cable_id,
		"part_id": part_id,
		"from_container_id": from_container_id,
		"from_connector_id": from_connector_id,
		"to_container_id": to_container_id,
		"to_connector_id": to_connector_id
	}


static func from_dict(d: Dictionary) -> CableConnectionData:
	return create(
		str(d.get("cable_id", "")),
		str(d.get("part_id", "")),
		str(d.get("from_container_id", "")),
		str(d.get("from_connector_id", "")),
		str(d.get("to_container_id", "")),
		str(d.get("to_connector_id", ""))
	)


func equals_data(other: CableConnectionData) -> bool:
	if other == null:
		return false
	return (
		cable_id == other.cable_id
		and part_id == other.part_id
		and from_container_id == other.from_container_id
		and from_connector_id == other.from_connector_id
		and to_container_id == other.to_container_id
		and to_connector_id == other.to_connector_id
	)
