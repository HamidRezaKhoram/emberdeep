class_name SchemaCheck
extends RefCounted
## Checks a value against the GM reply schema (GameMaster.build_schema()) the way a
## strict structured-output decoder would, for the eval harness.
##
## Only the JSON Schema keywords that build_schema() uses are understood: type (object,
## array, string, integer, number, boolean), properties, required, additionalProperties
## (false), items, enum, and description (ignored). Any other keyword makes the check
## fail with "unsupported keyword", so a schema change can never be silently unchecked.
## (We looked for a library first: the Godot JSON-schema validators are GDExtensions
## that need native builds per platform, too heavy for a test-only check of this size.)

const KNOWN := ["type", "properties", "required", "additionalProperties", "items", "enum", "description"]


## The problems found, as "path: what"; empty when the value matches.
static func problems(value: Variant, schema: Dictionary, path: String = "$") -> Array[String]:
	var out: Array[String] = []
	for k in schema:
		if not k in KNOWN:
			out.append("%s: unsupported keyword '%s' in the schema" % [path, k])
			return out
	if schema.has("type") and not _type_ok(value, str(schema["type"])):
		out.append("%s: expected %s, got %s" % [path, schema["type"], type_string(typeof(value))])
		return out
	if schema.has("enum") and not _in_enum(value, schema["enum"]):
		out.append("%s: %s is not one of the allowed values" % [path, JSON.stringify(value).left(40)])
	if typeof(value) == TYPE_DICTIONARY:
		var props: Dictionary = schema.get("properties", {})
		for r in schema.get("required", []):
			if not value.has(r):
				out.append("%s: missing '%s'" % [path, r])
		if schema.get("additionalProperties", true) == false:
			for k in value:
				if not props.has(k):
					out.append("%s: unexpected '%s'" % [path, k])
		for k in props:
			if value.has(k):
				out.append_array(problems(value[k], props[k], "%s.%s" % [path, k]))
	elif typeof(value) == TYPE_ARRAY and schema.has("items"):
		for i in value.size():
			out.append_array(problems(value[i], schema["items"], "%s[%d]" % [path, i]))
	return out


static func _type_ok(value: Variant, type: String) -> bool:
	match type:
		"object":
			return typeof(value) == TYPE_DICTIONARY
		"array":
			return typeof(value) == TYPE_ARRAY
		"string":
			return typeof(value) == TYPE_STRING
		"boolean":
			return typeof(value) == TYPE_BOOL
		"number":
			return typeof(value) in [TYPE_INT, TYPE_FLOAT]
		"integer":
			# JSON numbers parse as floats in Godot: 3.0 is an integer, 3.5 is not.
			return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and float(value) == floorf(float(value)))
	return false


static func _in_enum(value: Variant, allowed: Array) -> bool:
	for a in allowed:
		if typeof(a) == typeof(value) and a == value:
			return true
	return false
