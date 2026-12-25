extends Node
## Command-line GM eval (scripts/gm-eval.sh): runs the fixtures in tests/gm_fixtures/
## through one provider and prints the score table. Flags:
##   --provider=offline|local|claude   (default offline; deterministic, needs nothing)
##   --model=<id>        Claude model or local model name (default: settings.cfg's)
##   --url=<url>         local server's chat completions URL (default: settings.cfg's)
##   --effort=<level>    Claude effort: low, medium, high, xhigh, max (default: settings.cfg's)
##   --fixtures=<glob>   only fixtures whose id matches, e.g. --fixtures=room_*
##   --verbose           print each narration and every failed check
##   --json=<path>       also write the results as JSON
##   --strict            soft failures fail the run too
## Exit code: 0 when no hard check failed (or the provider is not available here: then
## it says why and skips), 1 otherwise. The API key is never printed.


func _ready() -> void:
	GameData.ensure_loaded()
	GameState.debug_enabled = false
	var cfg := Settings.load_config()
	var opts := {"provider": "offline", "model": "", "url": "", "effort": "", "fixtures": "", "json": ""}
	var verbose := false
	var strict := false
	for a in OS.get_cmdline_user_args():
		if a == "--verbose":
			verbose = true
		elif a == "--strict":
			strict = true
		elif a.begins_with("--") and "=" in a:
			var k := a.substr(2, a.find("=") - 2)
			if opts.has(k):
				opts[k] = a.substr(a.find("=") + 1)
			else:
				print("unknown flag %s" % a)
				get_tree().quit(2)
				return
	var make: Callable
	var label := ""
	match str(opts["provider"]):
		"offline":
			make = func() -> GMProvider: return OfflineProvider.new()
			label = "Offline storyteller"
		"local":
			var url := str(opts["url"]) if opts["url"] != "" else str(cfg.get_value("gm", "local_url"))
			var model := str(opts["model"]) if opts["model"] != "" else str(cfg.get_value("gm", "local_model"))
			if not await _reachable(url):
				print("GM eval skipped: no local model server answers at %s (start Ollama, llama-server or LM Studio, or pass --url=)." % url)
				get_tree().quit(0)
				return
			make = func() -> GMProvider:
				var p := LocalLLMProvider.new()
				p.url = url
				p.model = model
				return p
			label = "Local LLM (%s at %s)" % [model, url]
		"claude":
			var key := Settings.claude_api_key(cfg)
			if key.is_empty():
				print("GM eval skipped: no ANTHROPIC_API_KEY (set it, or save a key in Settings) - nothing was sent.")
				get_tree().quit(0)
				return
			var model := str(opts["model"]) if opts["model"] != "" else str(cfg.get_value("gm", "claude_model"))
			var effort := str(opts["effort"]) if opts["effort"] != "" else str(cfg.get_value("gm", "claude_effort"))
			if not effort in AnthropicProvider.EFFORTS:
				print("unknown effort '%s' (use %s)" % [effort, ", ".join(AnthropicProvider.EFFORTS)])
				get_tree().quit(2)
				return
			make = func() -> GMProvider:
				var p := AnthropicProvider.new()
				p.api_key = key
				p.model = model
				p.effort = effort
				return p
			label = "Claude (%s, effort %s)" % [model, effort]
		_:
			print("unknown provider '%s' (offline, local or claude)" % opts["provider"])
			get_tree().quit(2)
			return
	var paths := GMEval.fixture_paths(str(opts["fixtures"]))
	if paths.is_empty():
		print("no fixtures match '%s'" % opts["fixtures"])
		get_tree().quit(2)
		return
	var started := Time.get_ticks_msec()
	var results := await GMEval.run_all(self, make, paths)
	print(GMEval.table(results, "GM eval: %s, %d fixtures, %.1f s" % [label, results.size(), (Time.get_ticks_msec() - started) / 1000.0]))
	if verbose:
		print(GMEval.legend())
		for r in results:
			print("\n[%s] %s" % [r["id"], r["kind"]])
			print("  " + str(r["narration"]).replace("\n", " "))
			if r["error"] != "":
				print("  provider error: " + str(r["error"]))
			if int(r.get("attempts", 0)) > 1:
				print("  attempts: %d" % int(r["attempts"]))
			var u: Dictionary = r.get("usage", {})
			if not u.is_empty():   # Claude: did the prompt cache hit?
				print("  tokens: in %d, out %d, cache read %d, cache write %d" % [int(u.get("input_tokens", 0)), int(u.get("output_tokens", 0)),
					int(u.get("cache_read_input_tokens", 0)), int(u.get("cache_creation_input_tokens", 0))])
			for n in r["notes"]:
				print("  - " + str(n))
	if opts["json"] != "":
		var f := FileAccess.open(str(opts["json"]), FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({"provider": label, "results": results}, "  "))
			f.close()
	var failed := GMEval.hard_failures(results)
	if strict:
		for r in results:
			failed += r["notes"].size()
	get_tree().quit(1 if failed > 0 else 0)


## Can we open a TCP connection to the URL's host and port within two seconds?
func _reachable(url: String) -> bool:
	var rest := url.get_slice("://", 1)
	var hostport := rest.get_slice("/", 0)
	var host := hostport.get_slice(":", 0)
	var port := int(hostport.get_slice(":", 1)) if ":" in hostport else (443 if url.begins_with("https") else 80)
	var tcp := StreamPeerTCP.new()
	if tcp.connect_to_host(host if host != "localhost" else "127.0.0.1", port) != OK:
		return false
	for i in 40:
		tcp.poll()
		if tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			tcp.disconnect_from_host()
			return true
		if tcp.get_status() == StreamPeerTCP.STATUS_ERROR:
			return false
		await get_tree().create_timer(0.05).timeout
	return false
