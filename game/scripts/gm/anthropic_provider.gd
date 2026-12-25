class_name AnthropicProvider
extends GMProvider
## Claude as game master, over the Messages API.
## Godot has no official Anthropic SDK, so this is raw HTTPS with HTTPRequest
## (anthropic-version 2026-10-21: no temperature/top_p/top_k are sent).
##
## - Structured outputs (output_config.format) force the reply into the GM schema; the
##   JSON is read from the last text block, and only when stop_reason is end_turn.
## - Prompt caching: an explicit breakpoint on the system prompt (rules + this world's
##   section, identical every turn of a delve) plus top-level automatic caching, which
##   moves forward along the history as it grows (append-only until it is trimmed).
## - Effort is validated (low, medium, high, xhigh, max); Opus 5.5's default would be
##   medium, so it is always sent. Thinking is left to the model (adaptive by default).
## - Server-side fallbacks ("default") retry on another model if a safety classifier
##   declines a turn (dark fantasy combat can occasionally trip one), on the models that
##   offer them; other models' refusals end the turn and the offline storyteller answers.
## - Busy servers (429, 5xx, 529 overloaded) get one retry (GMProvider), honouring retry-after.
## - History is kept as text only (no thinking blocks are replayed), so trimming old
##   turns is safe. See docs/AI_GAME_MASTER.md.

const URL := "https://api.anthropic.com/v1/messages"
const API_VERSION := "2026-10-21"
const FALLBACK_BETA := "server-side-fallback-2026-07-01"
const EFFORTS: Array[String] = ["low", "medium", "high", "xhigh", "max"]
## Models that take server-side `fallbacks` (Claude Haiku 5.5 and 4.x models don't).
const FALLBACK_MODELS: Array[String] = ["claude-fable-5-2", "claude-fable-5-1", "claude-mythos-5-2", "claude-mythos-5-1",
	"claude-opus-5-6", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-6", "claude-sonnet-5-5"]

var api_key := ""
var model := "claude-opus-5-5"
## An unknown effort (a typo in settings.cfg) becomes "low" instead of a 400 every turn.
var effort := "low":
	set(v):
		effort = v if v in EFFORTS else "low"
var url := URL                  # tests point this at a local fake server
## Token usage of the last reply, for the eval report: input, output and cache fields.
var last_usage: Dictionary = {}


func display_name() -> String:
	return "Claude (%s)" % model


## The request body for one turn. Pure, so tests can check it without a network.
func build_body(system_prompt: String, messages: Array, schema: Dictionary) -> Dictionary:
	var body := {
		"model": model,
		"max_tokens": 16000,
		"system": [{"type": "text", "text": system_prompt, "cache_control": {"type": "ephemeral"}}],
		"messages": messages,
		"cache_control": {"type": "ephemeral"},   # automatic caching for the growing history
		"output_config": {"effort": effort, "format": {"type": "json_schema", "schema": schema}},
	}
	if model in FALLBACK_MODELS:
		body["fallbacks"] = "default"
	return body


func headers() -> PackedStringArray:
	var h := PackedStringArray([
		"content-type: application/json",
		"x-api-key: " + api_key,
		"anthropic-version: " + API_VERSION,
	])
	if model in FALLBACK_MODELS:
		h.append("anthropic-beta: " + FALLBACK_BETA)
	return h


func request_turn(system_prompt: String, messages: Array, schema: Dictionary, _event: Dictionary) -> void:
	if api_key.is_empty():
		_finish_error("no API key: set ANTHROPIC_API_KEY")
		return
	_post(url, headers(), build_body(system_prompt, messages, schema))


func _handle_response(code: int, text: String) -> void:
	var json := JSON.new()
	var data = json.data if json.parse(text) == OK else null
	if code != 200 or typeof(data) != TYPE_DICTIONARY:
		_finish_error(describe_error(code, data, text))
		return
	last_usage = data.get("usage", {}) if typeof(data.get("usage")) == TYPE_DICTIONARY else {}
	var stop := str(data.get("stop_reason", ""))
	match stop:
		"refusal":
			_finish_error("the model declined this turn")
			return
		"max_tokens":
			_finish_error("reply was cut off (max_tokens)")
			return
		"schema_enforcement_failed":
			_finish_error("the reply didn't match the schema")
			return
	# Structured output: the JSON is the last text block (thinking blocks come first).
	var out := ""
	for block in data.get("content", []):
		if typeof(block) == TYPE_DICTIONARY and block.get("type") == "text":
			out = str(block.get("text", ""))
	_finish_json(out, {"usage": last_usage})


## "HTTP 529 overloaded_error: Overloaded" from an API error body; never includes the key.
static func describe_error(code: int, data: Variant, text: String) -> String:
	if typeof(data) == TYPE_DICTIONARY and typeof(data.get("error")) == TYPE_DICTIONARY:
		var e: Dictionary = data["error"]
		return "HTTP %d %s: %s" % [code, str(e.get("type", "error")), str(e.get("message", "")).left(200)]
	return "HTTP %d: %s" % [code, text.left(200)]
