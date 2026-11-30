# Changelog - EzWoW - Dungeon Route Guide

## v2.0.39

### 한국어
- 35개 던전의 원본 모델·텍스처와 물·용암을 3D 지도에 반영했습니다. 회전과 기울기는 15° 간격입니다.
- 지하 지형과 층별 경로를 보정하고, 겹치거나 짧게 왕복하는 경로가 잘 보이도록 다듬었습니다.
- 지도에서 2D·3D를 전환하고 목록에서 선택한 항목의 층과 표식으로 이동할 수 있습니다. 던전 선택 목록을 스크롤할 수 있습니다.
- 던전 입구 위치, 전리품, 퀘스트와 지도 표시 이름을 갱신했습니다.

### English
- Updated all 35 3D maps with original game models, textures, water, and lava. Rotation and tilt use 15° steps.
- Corrected underground terrain and floor-specific routes, separated overlapping paths, and smoothed short backtracking.
- Switch between 2D and 3D inside the map, jump to a marker's floor from the list, and scroll the dungeon picker.
- Updated dungeon entrances, loot, quests, and map labels.

## v2.0.0

### English

- Fixed icon and window dragging offsets and sudden jumps at different UI scales.
- Added minimum acceptance levels for 99 dungeon quests and Map Finder lookup for quest locations.
- Improved dungeon entrance search and World Map button alignment.
- Updated Ruins of Lordaeron routes, Dalaran faction warnings and quest rewards.
- Improved map rendering responsiveness and language switching.

### 한국어

- UI 배율에 따라 아이콘·창을 끌 때 위치가 어긋나거나 튀는 문제를 수정했습니다.
- 던전 퀘스트 99개의 최소 수락 레벨 표시와 Map Finder 위치 검색 연동을 추가했습니다.
- 던전 입구 검색과 세계지도 버튼 정렬을 개선했습니다.
- 로데론의 폐허 진행 순서, 달라란 진영 주의사항과 퀘스트 보상을 보강했습니다.
- 지도 표시 성능과 언어 전환을 개선했습니다.

## v1.0.16
- 드래그 시 마우스 포인터와 아이콘/프레임 좌표가 어긋나거나 벌어지는 스케일 오차(`EffectiveScale`) 및 초기 점프 현상 수정
- **모듈 계층 재구성 (`Core/`, `Data/`, `Modules/`, `UI/`) 및 성능 개선**:
  - `Core/Init.lua`, `Core/Locales.lua`, `Core/UIKit.lua`, `Core/WorldMapDock.lua`
  - `Data/DungeonData.lua`(18개 던전·125개 목표·99개 퀘스트), `Data/FloorAreas.lua`, `Data/MinimapData.lua`
  - `Modules/ProgressTracker.lua`, `Modules/EntranceArrow.lua`
  - `UI/DungeonMapWindow.lua`, `UI/HUD.lua`, `UI/OptionsWindow.lua`, `UI/WorldMapPins.lua`, `UI/WorldMapDockSearch.lua`, `UI/LauncherIcon.lua`
  - 문자열 정규화 캐시 및 월드맵/던전맵 렌더링 스로틀링 최적화 적용
- **기능 및 데이터 보강**:
  - 월드맵 좌하단 자동 정렬(`EzWoWWorldMapDock`, 순번 3) 및 한·영 던전 입구 즉시 이동 검색창 통합
  - 로데론의 폐허 진행 순서(남작 → 비열한 빅토르 → 버려진 자 → 비요크 → 라스마엘) 및 야외 달라란 호드 주의사항, 군주 아쿠아니스 퀘스트 보상 3종 툴팁 반영
  - 99개 던전 퀘스트 최소 수락 레벨 표시 및 `EzWoW-MapFinder` 퀘스트 위치 검색 연동
  - 8개 언어(`Auto` 포함) 실시간 전환 및 슬래시 명령어(`/ezdg`, `/dungeonroute`, `/던전길잡이`) 정비
