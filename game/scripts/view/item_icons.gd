class_name ItemIcons
extends RefCounted
## Item icons by file name (0.11.0 T5; docs/ASSETS.md, "Item icons"): for any item key, the
## picture the inventory, the shop, the item card, the loot mark and the dev panel draw.
##
## `ItemIcons.texture(key)` takes, in this order, the first file that exists under art/items/:
##   1. `<key>.png`                     the item's own icon ("potion_of_healing_greater")
##   2. `_family_<family>.png`          a shape shared by many keys, by words in the key
##                                       (FAMILIES: "*sword*" -> sword, "cloak_*" -> cloak ...)
##   3. `_category_<category>.png`      the catalogue's category (GameData.item(key).category)
##   4. `_generic.png`                  anything else
## and, should even that be gone, a plain drawn square (never null). World items
## ("hollow_hill__rowan_twist") also try their own key without the world ("rowan_twist") at
## step 1, then trinket (`_category_trinket`) for a curio of the world's table.
## Today's files are original stand-ins drawn by scripts/make-item-icons.py; the owner drops in
## their own by saving a PNG (32x32, or any square size) under the same name.

const ART_ROOT := "res://art/"
const DIR := "items/"
## Words in a key -> the family icon it falls back to, first match wins (so "crossbow" before
## "bow", "greatsword" before "sword"). Families are files `_family_<name>.png`.
const FAMILIES := [
	["potion_of_healing", "potion"], ["potion", "potion"], ["elixir", "potion"], ["philter", "potion"], ["oil_of", "flask"],
	["crossbow", "crossbow"], ["bow", "bow"], ["arrow", "arrows"], ["bolt", "bolts"], ["sling_bullet", "sling_bullets"], ["sling", "sling"],
	["sword", "sword"], ["scimitar", "sword"], ["rapier", "sword"], ["blade", "sword"], ["dagger", "dagger"], ["sickle", "dagger"],
	["axe", "axe"], ["hammer", "hammer"], ["maul", "hammer"], ["mace", "mace"], ["morningstar", "mace"], ["flail", "mace"],
	["spear", "spear"], ["javelin", "spear"], ["trident", "spear"], ["pike", "spear"], ["halberd", "spear"], ["glaive", "spear"], ["lance", "spear"],
	["club", "club"], ["quarterstaff", "staff"], ["whip", "whip"],
	["plate", "heavy_armor"], ["splint", "heavy_armor"], ["chain_mail", "heavy_armor"], ["ring_mail", "heavy_armor"],
	["chain_shirt", "medium_armor"], ["scale", "medium_armor"], ["breastplate", "medium_armor"], ["hide", "medium_armor"],
	["leather", "light_armor"], ["padded", "light_armor"], ["armor", "medium_armor"],
	["scroll", "scroll"], ["ring_of", "ring"], ["ring", "ring"], ["wand", "wand"], ["rod", "rod"], ["staff", "magic_staff"],
	["cloak", "cloak"], ["cape", "cloak"], ["mantle", "cloak"], ["robe", "cloak"],
	["boots", "boots"], ["slippers", "boots"], ["gloves", "gloves"], ["gauntlets", "gloves"],
	["bracers", "bracers"], ["circlet", "circlet"], ["headband", "headband"], ["goggles", "goggles"], ["eyes_of", "goggles"],
	["belt", "belt"], ["amulet", "amulet"], ["necklace", "amulet"], ["periapt", "amulet"], ["medallion", "amulet"], ["brooch", "amulet"],
	["dust", "dust"], ["bag", "bag"], ["sack", "bag"], ["pouch", "bag"], ["backpack", "bag"], ["quiver", "bag"],
	["coin", "coin_pile"], ["hoard", "coin_pile"], ["treasure", "coin_pile"],
	["rope", "rope"], ["chain", "chain"], ["lantern", "lantern"], ["lamp", "lantern"], ["candle", "lantern"],
	["flask", "flask"], ["vial", "flask"], ["bottle", "flask"], ["jug", "flask"],
	["kit", "kit"], ["supplies", "tools"], ["tools", "tools"], ["key", "key"], ["book", "book"], ["tome", "book"], ["manual", "book"],
	["holy_symbol", "holy_symbol"], ["amulet", "amulet"], ["lute", "instrument"], ["flute", "instrument"], ["drum", "instrument"],
	["horn", "instrument"], ["lyre", "instrument"], ["harp", "instrument"], ["bagpipes", "instrument"], ["viol", "instrument"],
]

static var _art: AssetLibrary = null
static var _cache: Dictionary = {}     # key -> Texture2D
static var _fallback: Texture2D = null


## The icon for an item key; never null.
static func texture(key: String) -> Texture2D:
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = null
	for stem in stems(key):
		var found := _lib().textures(DIR + stem)
		if not found.is_empty():
			tex = found[0]
			break
	if tex == null:
		tex = _drawn()
	_cache[key] = tex
	return tex


## The file names (without .png) texture() tries for `key`, in order. Pure apart from the
## catalogue read, so tests can check the order without files.
static func stems(key: String) -> Array[String]:
	var out: Array[String] = []
	var bare := key.get_slice("__", 1) if "__" in key else key
	for k in [key, bare]:
		if k != "" and not k in out:
			out.append(k)
	var fam := family_of(bare)
	if fam != "":
		out.append("_family_" + fam)
	var it := ItemLookup.item(key)
	var cat := str(it.get("category", ""))
	if "__" in key and (cat in ["", "gear", "trinket"] or str(it.get("rarity", "")) == "mundane"):
		out.append("_category_trinket")   # a world's curio
	if cat != "":
		out.append("_category_" + cat)
	out.append("_generic")
	return out


## The family a key's words fall into ("" if none): FAMILIES, first match.
static func family_of(key: String) -> String:
	for pair in FAMILIES:
		if str(pair[0]) in key:
			return str(pair[1])
	return ""


## Forgets every loaded icon (debug F8: new or edited art shows at once).
static func reload() -> void:
	_cache.clear()
	if _art != null:
		_art.clear()


static func _lib() -> AssetLibrary:
	if _art == null:
		_art = AssetLibrary.new(ART_ROOT)
	return _art


## The last resort, should every file be gone: a parchment square with a dark rim.
static func _drawn() -> Texture2D:
	if _fallback == null:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		img.fill_rect(Rect2i(6, 6, 20, 20), Color8(24, 16, 14))
		img.fill_rect(Rect2i(8, 8, 16, 16), Color8(190, 170, 130))
		_fallback = ImageTexture.create_from_image(img)
	return _fallback
