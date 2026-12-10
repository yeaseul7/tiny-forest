extends Resource

@export var id: String
@export var title: String
@export var icon: Texture2D
@export_range(1, 10) var level_cap := 2
# 키는 도달할 레벨이며 목표는 그 직전 레벨에 주어진다. on_request는 수락 시 공개하며, preview가 있으면 수락 전에도 그 문구로 다음 행동을 안내한다.
# preview가 없는 받기 전 의뢰는 같은 giver(의뢰인)의 바로 앞 의뢰를 이행했을 때만 "의뢰 받기" 목표 한 줄로 안내한다.
# 의뢰 순서는 레벨 순, 같은 레벨 안에서는 목록 순서다.
# 해당 단계의 모든 목표를 완료해야 승급한다. 행동 조건이 없는 의뢰는 의뢰 완료 시 기록한다.
@export var missions: Dictionary[int, Array]

func mission_goal(mission_id: String) -> int:
	for group: Array in missions.values():
		for mission: Dictionary in group:
			if mission.id == mission_id:
				return mission.get("goal", 1)
	assert(false, mission_id)
	return 0
