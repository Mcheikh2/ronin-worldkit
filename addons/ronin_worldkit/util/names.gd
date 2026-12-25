@tool
class_name WorldKitNames
extends RefCounted
## Seeded place names. Each world draws one "tongue" (a small sound inventory and syllable pattern) from
## its seed, so its towns, rivers and lakes sound related. No real-language word lists are used.

const _ONSETS: PackedStringArray = ["b", "br", "c", "d", "dr", "f", "g", "gr", "h", "k", "kr", "l", "m", "n",
	"p", "r", "s", "sk", "st", "t", "th", "tr", "v", "w", "y", "z", "sh", "ch", "ph", "j"]
const _VOWELS: PackedStringArray = ["a", "e", "i", "o", "u", "ae", "ai", "au", "ei", "ia", "io", "ou", "y", "ea"]
const _CODAS: PackedStringArray = ["", "", "", "n", "r", "l", "s", "th", "nd", "rn", "st", "m", "sk", "x", "k", "rd"]
const _ENDINGS: PackedStringArray = ["a", "or", "en", "is", "ar", "um", "eth", "ion", "ova", "ane", "ire", "orn",
	"ach", "ul", "ast", "eve", "ir", "os", "ya", "esh"]


## A world's sound inventory.
class Tongue:
	extends RefCounted
	var onsets := PackedStringArray()
	var vowels := PackedStringArray()
	var codas := PackedStringArray()
	var endings := PackedStringArray()
	## Chance that a name has three syllables instead of two.
	var long_chance: float = 0.3


## The tongue of a world (a pure function of the seed).
static func tongue_for(world_seed: int) -> Tongue:
	var rng: RandomNumberGenerator = WorldKitSeed.rng_for(world_seed, WorldKitSeed.SALT_NAMES)
	var t := Tongue.new()
	t.onsets = _subset(_ONSETS, 12, rng)
	t.vowels = _subset(_VOWELS, 6, rng)
	t.codas = _subset(_CODAS, 7, rng)
	t.endings = _subset(_ENDINGS, 6, rng)
	t.long_chance = rng.randf_range(0.15, 0.45)
	return t


## One name: two or three syllables plus an ending, capitalised.
static func make(t: Tongue, rng: RandomNumberGenerator) -> String:
	var syllables: int = 3 if rng.randf() < t.long_chance else 2
	var s: String = ""
	for k in syllables:
		s += t.onsets[rng.randi_range(0, t.onsets.size() - 1)]
		s += t.vowels[rng.randi_range(0, t.vowels.size() - 1)]
		if k < syllables - 1 and rng.randf() < 0.35:
			s += t.codas[rng.randi_range(0, t.codas.size() - 1)]
	if rng.randf() < 0.55:
		var ending: String = t.endings[rng.randi_range(0, t.endings.size() - 1)]
		if _is_vowel(s.right(1)) and _is_vowel(ending.left(1)):
			s = s.left(s.length() - 1)
		s += ending
	return s.capitalize().replace(" ", "")


## A name not yet in `used` (tries a few times, then appends a numeral-free variant).
static func unique(t: Tongue, rng: RandomNumberGenerator, used: Dictionary) -> String:
	var name: String = ""
	for attempt in 12:
		name = make(t, rng)
		if name.length() >= 4 and name.length() <= 11 and not used.has(name):
			used[name] = true
			return name
	name = make(t, rng) + t.endings[0]
	used[name] = true
	return name


static func _subset(source: PackedStringArray, count: int, rng: RandomNumberGenerator) -> PackedStringArray:
	var pool: PackedStringArray = source.duplicate()
	var out := PackedStringArray()
	for k in mini(count, pool.size()):
		var j: int = rng.randi_range(0, pool.size() - 1)
		out.append(pool[j])
		pool.remove_at(j)
	return out


static func _is_vowel(c: String) -> bool:
	return "aeiouy".contains(c)
