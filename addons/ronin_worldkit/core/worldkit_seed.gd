@tool
class_name WorldKitSeed
extends RefCounted
## Deterministic seed derivation for WorldKit stages.
##
## Every stage draws its own seed from the master seed and a fixed salt, so changing one stage never shifts
## the random stream of another. The mixing uses 32-bit lanes and multipliers below 2^27, so no product can
## overflow a 64-bit integer: the result is the same on every platform Godot runs on.

const MASK32: int = 0xFFFFFFFF
const _MUL: int = 0x45d9f3b

## Stage salts. Never change an existing value: it would change every world generated with that stage.
const SALT_CONTINENT: int = 0x0C017
const SALT_MACRO: int = 0x0C023
const SALT_RIDGE: int = 0x0C031
const SALT_BELT: int = 0x0C047
const SALT_ISLAND: int = 0x0C05B
const SALT_CLIMATE: int = 0x1C011
const SALT_RESOURCES: int = 0x2C013
const SALT_SETTLEMENTS: int = 0x3C015
const SALT_NAMES: int = 0x4C019
const SALT_ROADS: int = 0x5C01D


## Mixes a value into a well-spread 32-bit integer (0 .. 2^32 - 1).
static func mix32(value: int) -> int:
	var x: int = value & MASK32
	x = ((((x >> 16) ^ x) & MASK32) * _MUL) & MASK32
	x = ((((x >> 16) ^ x) & MASK32) * _MUL) & MASK32
	x = ((x >> 16) ^ x) & MASK32
	return x


## Derives a 32-bit seed from a 64-bit master seed and a stage salt.
static func derive(master_seed: int, salt: int) -> int:
	var lo: int = master_seed & MASK32
	var hi: int = (master_seed >> 32) & MASK32
	var h: int = mix32(lo ^ mix32(salt))
	h = mix32(h ^ hi ^ 0x9E3779B9)
	return mix32(h ^ (salt & MASK32))


## Seed in the positive 31-bit range expected by FastNoiseLite.
static func noise_seed(master_seed: int, salt: int) -> int:
	return derive(master_seed, salt) & 0x7FFFFFFF


## A RandomNumberGenerator seeded for one stage.
static func rng_for(master_seed: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = derive(master_seed, salt)
	return rng
