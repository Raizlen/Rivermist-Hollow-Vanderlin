/*
 * Rivermist Hollow acoustic system definitions.
 *
 * These definitions intentionally do not replace Vanderlin's legacy sound
 * constants. They provide the shared vocabulary used by the acoustic model.
 */

// Event routing pipelines.
#define ACOUSTIC_PIPELINE_DIRECT "direct"
#define ACOUSTIC_PIPELINE_FULL "full"

// Room profile selection modes.
#define ACOUSTIC_MODE_AUTO "AUTO"
#define ACOUSTIC_MODE_OVERRIDE "OVERRIDE"
#define ACOUSTIC_MODE_HINT "HINT"

// Frequency bands. Values are indexes into low/mid/high transmission lists.
#define ACOUSTIC_BAND_LOW 1
#define ACOUSTIC_BAND_MID 2
#define ACOUSTIC_BAND_HIGH 3
#define ACOUSTIC_BAND_COUNT 3

// Shared size classes for event tails.
#define ACOUSTIC_EVENT_SIZE_SMALL 1
#define ACOUSTIC_EVENT_SIZE_MEDIUM 2
#define ACOUSTIC_EVENT_SIZE_LARGE 3

// BYOND sound environment presets used by sound.environment.
// Keep these values aligned with the source engine's environment table.
#define SOUND_ENVIRONMENT_NONE -1
#define SOUND_ENVIRONMENT_GENERIC 0
#define SOUND_ENVIRONMENT_PADDED_CELL 1
#define SOUND_ENVIRONMENT_ROOM 2
#define SOUND_ENVIRONMENT_BATHROOM 3
#define SOUND_ENVIRONMENT_LIVINGROOM 4
#define SOUND_ENVIRONMENT_STONEROOM 5
#define SOUND_ENVIRONMENT_AUDITORIUM 6
#define SOUND_ENVIRONMENT_CONCERT_HALL 7
#define SOUND_ENVIRONMENT_CAVE 8
#define SOUND_ENVIRONMENT_ARENA 9
#define SOUND_ENVIRONMENT_HANGAR 10
#define SOUND_ENVIRONMENT_CARPETED_HALLWAY 11
#define SOUND_ENVIRONMENT_HALLWAY 12
#define SOUND_ENVIRONMENT_STONE_CORRIDOR 13
#define SOUND_ENVIRONMENT_ALLEY 14
#define SOUND_ENVIRONMENT_FOREST 15
#define SOUND_ENVIRONMENT_CITY 16
#define SOUND_ENVIRONMENT_MOUNTAINS 17
#define SOUND_ENVIRONMENT_QUARRY 18
#define SOUND_ENVIRONMENT_PLAIN 19
#define SOUND_ENVIRONMENT_PARKING_LOT 20
#define SOUND_ENVIRONMENT_SEWER_PIPE 21
#define SOUND_ENVIRONMENT_UNDERWATER 22
#define SOUND_ENVIRONMENT_DRUGGED 23
#define SOUND_ENVIRONMENT_DIZZY 24
#define SOUND_ENVIRONMENT_PSYCHOTIC 25
