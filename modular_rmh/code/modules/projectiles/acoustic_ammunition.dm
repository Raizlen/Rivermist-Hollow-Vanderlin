/*
 * Ammunition-owned acoustic soundbanks.
 *
 * The puffer uses a dedicated casing subtype so its blackpowder report can
 * own a reflection bank without assigning that bank to the airgun. Both
 * weapons previously shared /obj/item/ammo_casing/caseless/bullet.
 * Projectile type and projectile behavior remain unchanged.
 */

/datum/acoustic_soundbank/musket_ball
	room_tails = list(
		"indoors_small_close" = 'modular_rmh/sound/soundtails/tail_indoors_small_close_06.ogg',
		"indoors_large_close" = 'modular_rmh/sound/soundtails/tail_indoors_large_close_01.ogg',
		"urban_city_close" = 'modular_rmh/sound/soundtails/tail_urban_city_close_01.ogg',
		"urban_town_mid" = 'modular_rmh/sound/soundtails/tail_urban_town_mid_04.ogg',
		"noise_field_mid_end" = 'modular_rmh/sound/soundtails/noise_field_mid_end_02.ogg',
	)
	tail_volume = 40
	tail_range = 0
	tail_acoustic_profile = /datum/acoustic_event_profile/weapon_tail


/// Blackpowder lead ball used by the puffer. Owns the puffer's acoustic tail bank.
/obj/item/ammo_casing/caseless/bullet/musket
	projectile_type = /obj/projectile/bullet/reusable/bullet
	acoustic_soundbank = /datum/acoustic_soundbank/musket_ball
	acoustic_soundbank_suppressed = null


// The puffer uses a dedicated casing subtype. The airgun retains the base
// casing with null soundbanks, despite sharing the same projectile type.
/obj/item/ammo_box/magazine/internal/shot/musk
	ammo_type = /obj/item/ammo_casing/caseless/bullet/musket

/obj/item/ammo_box/magazine/internal/shot/musk/loaded
	ammo_type = /obj/item/ammo_casing/caseless/bullet/musket


// These ammunition families are not blackpowder firearm ammunition and
// intentionally do not inherit a soundbank from another ammunition family.
/obj/item/ammo_casing/caseless/bolt
	acoustic_soundbank = null
	acoustic_soundbank_suppressed = null

/obj/item/ammo_casing/caseless/arrow
	acoustic_soundbank = null
	acoustic_soundbank_suppressed = null

/obj/item/ammo_casing/caseless/cball
	acoustic_soundbank = null
	acoustic_soundbank_suppressed = null

/obj/item/ammo_casing/caseless/dart
	acoustic_soundbank = null
	acoustic_soundbank_suppressed = null

/obj/item/ammo_casing/xenospit
	acoustic_soundbank = null
	acoustic_soundbank_suppressed = null

/obj/item/ammo_casing/caseless/grenadeshell
	acoustic_soundbank = null
	acoustic_soundbank_suppressed = null

/*
 * The live Vanderlin powder-weapon path uses the generic caseless bullet
 * casing (including the puffer's /shot/musk magazine). The earlier dedicated
 * /bullet/musket subtype was not the casing actually chambered by that path.
 * Put the powder report's bank on the real shared round, and give the airgun
 * its own explicitly bankless subtype so pneumatic shots never inherit it.
 * No projectile is replaced, moved, cloned, or otherwise modified.
 */
/obj/item/ammo_casing/caseless/bullet
	acoustic_soundbank = /datum/acoustic_soundbank/musket_ball
	acoustic_soundbank_suppressed = null

/obj/item/ammo_casing/caseless/bullet/airgun
	acoustic_soundbank = null
	acoustic_soundbank_suppressed = null

/obj/item/ammo_box/magazine/internal/shot/airgun
	ammo_type = /obj/item/ammo_casing/caseless/bullet/airgun
