/*
 * Acoustic event profiles.
 *
 * A sound's pipeline is an event property, not an item property. One item can
 * therefore emit cheap handling sounds and full-propagation report sounds.
 */

/datum/acoustic_event_profile
	/// ACOUSTIC_PIPELINE_DIRECT or ACOUSTIC_PIPELINE_FULL.
	var/pipeline = ACOUSTIC_PIPELINE_DIRECT
	/// Relative energy represented by low/mid/high frequency bands.
	/// Optional distance-tier samples. Empty tiers use the event's primary sample.
	var/near_sound
	var/mid_sound
	var/far_sound
	/// Optional conditional sample substitutions.
	var/occluded_sound
	var/indoor_sound
	var/outdoor_sound
	var/occlusion_threshold = 0.5
	/// Retains authored clarity for routine effects through barriers.
	var/near_level_gain = 1
	var/mid_level_gain = 1
	var/far_level_gain = 1
	/// Optional size-specific tails for explosions and similar events.
	var/small_size_tail
	var/medium_size_tail
	var/large_size_tail
	var/small_size_tail_volume = 35
	var/medium_size_tail_volume = 35
	var/large_size_tail_volume = 35
	var/small_size_tail_range = 0
	var/medium_size_tail_range = 0
	var/large_size_tail_range = 0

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
	transmission_gain_floor = 0

/datum/acoustic_event_profile/machinery
	low_band_weight = 0.35
	mid_band_weight = 0.45
	high_band_weight = 0.20
	transmission_gain_floor = 0.05

/datum/acoustic_event_profile/projectile_impact
	low_band_weight = 0.30
	mid_band_weight = 0.45
	high_band_weight = 0.25
	transmission_gain_floor = 0.02
	near_level_gain = 0.72
	mid_level_gain = 0.56
	far_level_gain = 0.40

/datum/acoustic_event_profile/weapon_report
	pipeline = ACOUSTIC_PIPELINE_FULL
	low_band_weight = 0.38
	mid_band_weight = 0.42
	high_band_weight = 0.20
	range_multiplier = 1.5

/datum/acoustic_event_profile/weapon_tail
	pipeline = ACOUSTIC_PIPELINE_FULL
	low_band_weight = 0.22
	mid_band_weight = 0.38
	high_band_weight = 0.40
	range_multiplier = 1.5

/datum/acoustic_event_profile/explosion
	pipeline = ACOUSTIC_PIPELINE_FULL
	low_band_weight = 0.45
	mid_band_weight = 0.40
	high_band_weight = 0.15
	range_multiplier = 1.5

/datum/acoustic_event_profile/magic
	pipeline = ACOUSTIC_PIPELINE_FULL
	low_band_weight = 0.25
	mid_band_weight = 0.40
	high_band_weight = 0.35
	range_multiplier = 1.25
