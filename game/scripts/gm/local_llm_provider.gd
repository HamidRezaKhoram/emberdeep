class_name LocalLLMProvider
extends GMProvider
## A model running on the host machine (or the LAN), through the OpenAI-compatible
## chat completions endpoint that Ollama, llama.cpp's llama-server and LM Studio all
## serve. JSON-schema constrained output keeps small models on the rails.
## Default: Ollama at http://127.0.0.1:11434. See docs/AI_GAME_MASTER.md.

var url := "http://127.0.0.1:11434/v1/chat/completions"
var model := "llama3.1:8b"


func _init() -> void:
	timeout_s = 180.0   # a local server may load the model into memory on the first turn


func display_name() -> String:
	return "Local LLM (%s)" % model


func request_turn(system_prompt: String, messages: Array, schema: Dictionary, _event: Dictionary) -> void:
	var msgs: Array = [{"role": "system", "content": system_prompt}]
	msgs.append_array(messages)
	var body := {
		"model": model,
		"messages": msgs,
		"stream": false,
		"response_format": {"type": "json_schema", "json_schema": {"name": "gm_turn", "strict": true, "schema": schema}},
	}
	_post(url, PackedStringArray(["content-type: application/json"]), body)


func _handle_response(code: int, text: String) -> void:
	var json := JSON.new()
	var data = json.data if json.parse(text) == OK else null
	var choices = data.get("choices") if typeof(data) == TYPE_DICTIONARY else null
	if code != 200 or typeof(choices) != TYPE_ARRAY or choices.is_empty() or typeof(choices[0]) != TYPE_DICTIONARY:
		_finish_error("HTTP %d: %s" % [code, text.left(200)])
		return
	var message = choices[0].get("message", {})
	if str(choices[0].get("finish_reason", "")) == "length":
		_finish_error("reply was cut off (length)")
		return
	_finish_json(str(message.get("content", "")) if typeof(message) == TYPE_DICTIONARY else "")
