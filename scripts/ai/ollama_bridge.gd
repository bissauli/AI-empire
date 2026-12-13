class_name OllamaBridge
extends Node

signal response_received(text: String, ok: bool)
signal connection_tested(ok: bool, info: String)

enum RequestMode {
	NONE,
	GENERATE,
	TEST_CONNECTION
}

var _http: HTTPRequest
var _mode: int = RequestMode.NONE

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)

func is_busy() -> bool:
	return _mode != RequestMode.NONE

func test_connection() -> void:
	if _http == null:
		connection_tested.emit(false, "HTTPRequest not initialized")
		return
	if is_busy():
		_http.cancel_request()

	_mode = RequestMode.TEST_CONNECTION
	var url := GameState.ollama_url.rstrip("/") + "/api/tags"
	var err := _http.request(url, [], HTTPClient.METHOD_GET)
	if err != OK:
		_mode = RequestMode.NONE
		connection_tested.emit(false, "Request error (%d)" % err)

func generate(prompt: String, model_override: String = "") -> void:
	if _http == null:
		response_received.emit("OllamaBridge not initialized.", false)
		return
	if is_busy():
		_http.cancel_request()

	_mode = RequestMode.GENERATE
	var model_name := GameState.ollama_model if model_override.is_empty() else model_override
	var url := GameState.ollama_url.rstrip("/") + "/api/generate"
	var payload := JSON.stringify({
		"model": model_name,
		"prompt": prompt,
		"stream": false
	})
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := _http.request(url, headers, HTTPClient.METHOD_POST, payload)
	if err != OK:
		_mode = RequestMode.NONE
		response_received.emit("Failed to send request (%d)." % err, false)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var completed_mode := _mode
	_mode = RequestMode.NONE

	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		var err_msg := "Connection failed (result=%d, status=%d)" % [result, response_code]
		if completed_mode == RequestMode.TEST_CONNECTION:
			connection_tested.emit(false, err_msg)
		elif completed_mode == RequestMode.GENERATE:
			response_received.emit(err_msg, false)
		return

	var text_body := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text_body)
	if not (parsed is Dictionary):
		if completed_mode == RequestMode.TEST_CONNECTION:
			connection_tested.emit(false, "Invalid JSON response from Ollama")
		elif completed_mode == RequestMode.GENERATE:
			response_received.emit("Invalid JSON response from Ollama.", false)
		return

	var data: Dictionary = parsed
	if completed_mode == RequestMode.TEST_CONNECTION:
		var models_arr: Variant = data.get("models", [])
		var count: int = (models_arr as Array).size() if models_arr is Array else 0
		connection_tested.emit(true, "Connected to Ollama (%d models available)" % count)
	elif completed_mode == RequestMode.GENERATE:
		var reply := str(data.get("response", "")).strip_edges()
		if reply.is_empty() and data.has("error"):
			response_received.emit(str(data["error"]), false)
		else:
			response_received.emit(reply, true)
