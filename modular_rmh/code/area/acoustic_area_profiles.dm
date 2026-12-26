/*
 * Rivermist Hollow acoustic area classification.
 *
 * These are deliberately broad defaults based on the existing area type
 * hierarchy. Individual map areas may override acoustic_room_profile when
 * their geometry or intended acoustic character differs from the parent.
 *
 * Do not infer room size or reflectivity from area names. Assign /large or
 * /reflective explicitly where the map warrants it.
 */

/area/indoors
	acoustic_room_profile = /datum/acoustic_room_profile/indoor


/area/outdoors
	acoustic_room_profile = /datum/acoustic_room_profile/outdoor


/// Town streets use the town-distance tail class rather than the field class.
/area/outdoors/exposed/town
	acoustic_room_profile = /datum/acoustic_room_profile/urban_town


/// Indoor town spaces remain small-room by default; map-specific large halls
/// can explicitly select /datum/acoustic_room_profile/large.
/area/indoors/town
	acoustic_room_profile = /datum/acoustic_room_profile/indoor


/// Underground mapped areas are enclosed acoustic spaces unless overridden.
/area/under
	acoustic_room_profile = /datum/acoustic_room_profile/indoor
