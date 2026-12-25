class_name GMProvider
extends Node
## Base class for AI game master backends. A provider takes the system prompt, the
## conversation so far and a JSON schema, and answers with one structured turn:
## {narration: String, actions: Array}. See docs/AI_GAME_MASTER.md.
##
## Network behaviour (shared by every HTTP provider):
## - each attempt times out after `timeout_s` seconds (HTTPRequest.timeout);
## - a busy or failing server (408, 409, 429, 5xx, 529) or a dropped connection is tried
##   once more (`max_retries`) after a backoff: the server's `retry-after` header when it
##   sends one (clamped to 0.5-10 s), else `retry_base_s` doubled per attempt;
## - anything else, or a second failure, ends the turn with an error, and GameMaster
##   falls back to the offline storyteller for that turn and logs why.

## result: {ok: bool, data: Dictionary, raw: String, error: String, usage?: Dictionary}
signal completed(result: Dictionary)

## Status codes worth one more try: timeouts, conflicts, rate limits, server errors, overloaded.
const RETRY_CODES: Array[int] = [408, 409, 429, 500, 502, 503, 504, 529]
const MAX_RETRY_AFTER := 10.0

var timeout_s := 120.0
var max_retries := 1
var retry_base_s := 1.5
## How many attempts the last turn took (1 = no retry). For tests and the eval report.
var attempts := 0

var _http: HTTPRequest
var _pending: Dictionary = {}   # {url, headers, body}: the request being tried


func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_http_done)


func display_name() -> String:
	return "provider"


## Whether this provider answers players (an LLM) or only describes the world (offline).
## The eval harness skips the checks that need a real game master when it doesn't.
func answers_players() -> bool:
	return true


## messages: [{role: "user"|"assistant", content: String}], alternating, user first.
## event: the game event being answered (the offline provider uses it directly).
func request_turn(_system_prompt: String, _messages: Array, _schema: Dictionary, _event: Dictionary) -> void:
	_finish_error("request_turn() not implemented")


func _post(url: String, headers: PackedStringArray, body: Dictionary) -> void:
	_pending = {"url": url, "headers": headers, "body": JSON.stringify(body)}
	attempts = 0
	_send()


func _send() -> void:
	attempts += 1
	_http.timeout = timeout_s
	var err := _http.request(str(_pending["url"]), _pending["headers"], HTTPClient.METHOD_POST, str(_pending["body"]))
	if err != OK:
		_finish_error("request could not start (%s)" % error_string(err))


func _on_http_done(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if should_retry(result, code, attempts - 1, max_retries):
		var wait := retry_delay(headers, attempts - 1, retry_base_s)
		print("GM: %s; trying once more in %.1f s" % [describe_failure(result, code), wait])
		get_tree().create_timer(wait).timeout.connect(_send)
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_finish_error(describe_failure(result, code))
		return
	_handle_response(code, body.get_string_from_utf8())


func _handle_response(_code: int, _text: String) -> void:
	_finish_error("_handle_response() not implemented")


## One more try? `retries_done` is how many retries this turn has had.
static func should_retry(result: int, code: int, retries_done: int, retries_allowed: int) -> bool:
	if retries_done >= retries_allowed:
		return false
	if result in [HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE]:
		return true
	return result == HTTPRequest.RESULT_SUCCESS and code in RETRY_CODES


## Seconds to wait before retry number `retries_done + 1`: the server's retry-after
## (seconds) when given, else exponential backoff from `base`.
static func retry_delay(headers: PackedStringArray, retries_done: int, base: float) -> float:
	for h in headers:
		if h.to_lower().begins_with("retry-after:"):
			var v := h.substr(h.find(":") + 1).strip_edges()
			if v.is_valid_float():
				return clampf(v.to_float(), 0.5, MAX_RETRY_AFTER)
	return base * pow(2.0, retries_done)


## A short, key-free description of a failed attempt for the log.
static func describe_failure(result: int, code: int) -> String:
	match result:
		HTTPRequest.RESULT_SUCCESS:
			return "HTTP %d" % code
		HTTPRequest.RESULT_TIMEOUT:
			return "no answer in time (timeout)"
		HTTPRequest.RESULT_CANT_CONNECT:
			return "can't connect to the server"
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "can't find the server (DNS)"
		HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE:
			return "the connection dropped"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "secure connection failed (TLS)"
	return "network error %d" % result


## Parses the model's JSON text. Models are constrained by the schema, but the
## engine still treats the reply as untrusted input (GameState validates actions).
func _finish_json(raw: String, extra: Dictionary = {}) -> void:
	var json := JSON.new()   # not JSON.parse_string: a bad reply is expected here, not an engine error
	var data = json.data if json.parse(raw) == OK else null
	if typeof(data) != TYPE_DICTIONARY:
		_finish_error("reply was not a JSON object")
		return
	var out := {"ok": true, "data": data, "raw": raw, "error": ""}
	out.merge(extra)
	call_deferred("_emit", out)


func _finish_error(message: String) -> void:
	call_deferred("_emit", {"ok": false, "data": {}, "raw": "", "error": message})


func _emit(result: Dictionary) -> void:
	completed.emit(result)
