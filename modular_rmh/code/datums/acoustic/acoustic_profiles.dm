/*
 * Rimstation acoustic backport — Milestone 1
 *
 * Shared acoustic profile definitions.
 * Physical compartments, portals and graph propagation are M2.
 */

/area
	/// Optional room profile. Defaults to the neutral acoustic profile.
	var/acoustic_room_profile = /datum/acoustic_room_profile/default

/turf
	/// Optional room profile overriding the area's profile.
	var/acoustic_room_profile

/datum/acoustic_room_profile
	/// Optional BYOND sound environment override.
	/// Null preserves the area's native soundenv.
	var/sound_environment

	/// Gain applied to events originating in this room.
	var/room_level_gain = 1

	/// Frequency transmission coefficients reserved for M2.
	var/low_band_transmission = 1
	var/mid_band_transmission = 1
	var/high_band_transmission = 1

	/// Semantic room classification for future soundbank tail lookup.
	var/room_sound_tail

/datum/acoustic_room_profile/default
	room_level_gain = 1

/datum/acoustic_room_profile/indoor
	room_level_gain = 1.04

/datum/acoustic_room_profile/outdoor
	room_level_gain = 0.96


/datum/acoustic_event_profile
	/// TRUE identifies events that require full propagation.
	var/use_full_propagation = FALSE

	/// Relative event energy by frequency band.
	var/low_band_weight = 0.30
	var/mid_band_weight = 0.45
	var/high_band_weight = 0.25

	/// Minimum gain retained by the direct route.
	var/transmission_gain_floor = 0

	/// Additional source-room gain multiplier.
	var/room_gain_multiplier = 1

	/// Distance boundaries for later sample selection.
	var/near_distance = 5
	var/mid_distance = 12

	/// Event-specific range scaling.
	var/range_multiplier = 1


/datum/acoustic_event_profile/world_sound
	transmission_gain_floor = 0.10

/datum/acoustic_event_profile/item_interaction
	low_band_weight = 0.25
	mid_band_weight = 0.40
	high_band_weight = 0.35
	transmission_gain_floor = 0.08

/datum/acoustic_event_profile/weapon_handling
	low_band_weight = 0.30
	mid_band_weight = 0.42
	high_band_weight = 0.28

/datum/acoustic_event_profile/weapon_report
	use_full_propagation = TRUE
	low_band_weight = 0.38
	mid_band_weight = 0.42
	high_band_weight = 0.20
	range_multiplier = 1.5

/datum/acoustic_event_profile/weapon_tail
	use_full_propagation = TRUE
	low_band_weight = 0.22
	mid_band_weight = 0.38
	high_band_weight = 0.40
	range_multiplier = 1.5

/datum/acoustic_event_profile/explosion
	use_full_propagation = TRUE
	low_band_weight = 0.45
	mid_band_weight = 0.40
	high_band_weight = 0.15
	range_multiplier = 1.5
