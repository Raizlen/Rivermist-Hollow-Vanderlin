/*
 * Acoustic room profiles.
 *
 * Room character and physical connectivity are separate concerns.
 * A manual room profile changes acoustic character; it does not create
 * or remove a physical connection between turfs.
 *
 * room_sound_tail is a semantic key. Ammunition-owned soundbanks decide
 * whether they provide a sound for that key. A missing bank entry remains
 * silent; there is no global soundtail fallback.
 */

/area
	/// Optional room profile path. Null uses the default profile.
	var/acoustic_room_profile = /datum/acoustic_room_profile/default


/turf
	/// Optional turf-level profile overriding the area's profile.
	var/acoustic_room_profile


/datum/acoustic_room_profile
	/// BYOND sound environment override. Null preserves the area's soundenv.
	var/sound_environment

	/// Gain applied to events originating in this room.
	var/room_level_gain = 1

	/// Whether this room is acoustically classified as an outdoor environment.
	var/is_outdoor = FALSE

	/// Frequency transmission coefficients.
	var/low_band_transmission = 1
	var/mid_band_transmission = 1
	var/high_band_transmission = 1

	/// Semantic key used by ammunition-owned soundbank tail resolution.
	var/room_sound_tail


/datum/acoustic_room_profile/default
	room_level_gain = 1
	room_sound_tail = "middle"


/// General enclosed rooms. More specific map areas can override this profile.
/datum/acoustic_room_profile/indoor
	room_level_gain = 1.04
	room_sound_tail = "indoors_small_close"


/// Open natural environments; the matching soundbank entry is optional.
/datum/acoustic_room_profile/outdoor
	room_level_gain = 0.96
	is_outdoor = TRUE
	room_sound_tail = "noise_field_mid_end"


/// Dense urban exterior ambience. Applied only where map area types identify it.
/datum/acoustic_room_profile/urban_town
	room_level_gain = 1
	is_outdoor = TRUE
	room_sound_tail = "urban_town_mid"


/// City-scale urban ambience. Available for explicit map assignment.
/datum/acoustic_room_profile/urban_city
	room_level_gain = 1
	is_outdoor = TRUE
	room_sound_tail = "urban_city_close"


/// Large enclosed spaces. Requires explicit map assignment; area size is not inferred.
/datum/acoustic_room_profile/large
	room_level_gain = 1
	room_sound_tail = "indoors_large_close"


/// Highly reflective spaces. Requires explicit map assignment.
/datum/acoustic_room_profile/reflective
	room_sound_tail = "reflection_sniper"


/// Retained semantic classes for future banks; no supplied asset is assumed.
/datum/acoustic_room_profile/tunnel
	room_sound_tail = "tunnel"


/datum/acoustic_room_profile/dull
	room_sound_tail = "dull"
