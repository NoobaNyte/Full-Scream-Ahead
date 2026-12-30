class_name EventConfig
extends Resource

enum EventType {
	WINDY,
	FALLEN_TREE,
	BROKEN_TRACKS,
	BRIDGE,
	HILL,
	CUSTOM,
}

@export var event_id: StringName = &"event"
@export var display_name: String = "Unnamed Event"
@export var event_type: EventType = EventType.CUSTOM
@export var icon: Texture2D
@export var map_color: Color = Color(1.0, 0.85, 0.25)
@export_range(0.0, 1.0, 0.05) var weight: float = 1.0
@export var allowed_biomes: Array[StopGenerator.Biome] = [
	StopGenerator.Biome.DESERT,
	StopGenerator.Biome.PLAINS,
	StopGenerator.Biome.SNOW,
]
@export var can_spawn_pre_fork: bool = true
@export var can_spawn_on_branch: bool = true