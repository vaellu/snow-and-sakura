## Map-wide lighting standards so the main crossing, the side alleys and the
## shopfronts share one exposure and colour-temperature language.
extends RefCounted

## Sodium-tinted 3200 K street lighting, everywhere.
const STREET_COLOR := Color(1.0, 0.72, 0.45)
## Reference: a lamp head at 6.8 m gets STREET_ENERGY; lower heads are scaled
## by (h / 6.8)^2 so illuminance on the ground is identical on every street.
const STREET_ENERGY := 2.6
const STREET_REF_HEIGHT := 6.8
const STREET_FOG := 2.0
## Warm 2700 K interiors (shoji, shops, izakaya).
const INTERIOR_COLOR := Color(1.0, 0.64, 0.34)
const SHOJI_SPILL_ENERGY := 0.3
const SHOP_SPILL_ENERGY := 0.55
## Paper lanterns.
const LANTERN_COLOR := Color(1.0, 0.62, 0.4)

static func street_energy(h: float) -> float:
	return STREET_ENERGY * pow(h / STREET_REF_HEIGHT, 2.0)
