
/*
 * Acoustic event profiles.
 *
 * Pipeline selection belongs to the emitted event, not to the item that
 * emitted it. An item can therefore produce direct handling sounds and
 * full-propagation reports.
 */

/// Ammunition-owned room-tail collection. Missing room keys intentionally produce no tail.
/datum/acoustic_soundbank
	var/list/room_tails = list()
	var/tail_volume = 40
	var/tail_range = 0
	var/tail_acoustic_profile = /datum/acoustic_event_profile/weapon_tail

/datum/acoustic_event_profile
	/// Selects the event's propagation algorithm.
	var/pipeline = ACOUSTIC_PIPELINE_DIRECT

	/// Relative energy represented by low, mid and high frequency bands.
	var/low_band_weight = 0.30
	var/mid_band_weight = 0.45
	var/high_band_weight = 0.25

	/// Minimum gain retained by the direct route.
	var/transmission_gain_floor = 0

	/// Additional source-room gain multiplier.
	var/room_gain_multiplier = 1

	/// Event-specific range scaling.
	var/range_multiplier = 1

	/// Optional reference volume used only to calculate propagation coverage.
	/// Playback volume remains event-specific. Related events can share one route map.
	var/propagation_reference_volume = 0

	/// Distance boundaries for sound sample selection.
	var/near_distance = 5
	var/mid_distance = 12

	/// Optional distance-tier samples.
	var/near_sound
	var/mid_sound
	var/far_sound

	/// Optional conditional sample substitutions.
	var/occluded_sound
	var/indoor_sound
	var/outdoor_sound
	var/occlusion_threshold = 0.5

	/// Gain retained by distance-tier samples.
	var/near_level_gain = 1
	var/mid_level_gain = 1
	var/far_level_gain = 1

	/// Optional size-specific tails.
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
	propagation_reference_volume = 50
	low_band_weight = 0.38
	mid_band_weight = 0.42
	high_band_weight = 0.20
	range_multiplier = 1.5

/datum/acoustic_event_profile/weapon_tail
	pipeline = ACOUSTIC_PIPELINE_FULL
	propagation_reference_volume = 50
	// Match report route weighting so same-tick report/tail events can reuse
	// the report's Pareto propagation result without changing physical loss.
	low_band_weight = 0.38
	mid_band_weight = 0.42
	high_band_weight = 0.20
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
