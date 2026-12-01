# EzWoW - Dungeon Route Guide (`EzWoW-DungeonRouteGuide`)

## CurseForge

- **Project ID / 프로젝트 ID:** `1728502`
- **Project page / 프로젝트 페이지:** [EzWoW-DungeonRouteGuide](https://www.curseforge.com/wow/addons/dungeonrouteguide)

**[한국어](#한국어) · [English](#english)**

WoW Forever (`Interface: 16001`) · `/ezdg`

---

## 한국어

### 개요

던전 공략 길잡이입니다. 지원하는 모든 던전에 게임 미니맵 타일로 만든 실제 지도를 넣고, 그 위에 **공략 순서 · 보스 · 희귀 몹 · 퀘스트 목표 위치**를 번호로 표시합니다. 던전에 들어가면 현재 던전과 층을 알아서 찾고, 보스를 잡으면 해당 단계를 자동으로 체크합니다. 던전 퀘스트 목록(최소 수락 레벨, 보상), 야외 입구 방향 화살표, 세계지도 던전 입구 표시도 함께 제공합니다.

| 지원 던전 (권장 레벨) | |
|---|---|
| 성난불길 협곡 (13-18) · 영주의 전당 (13-20) | 통곡의 동굴 (15-24) · 죽음의 폐광 (17-26) |
| 로데론의 폐허 (15-22) · 그림자송곳니 성채 (20-30) | 검은심연의 나락 (24-32) · 스톰윈드 지하감옥 (24-32) |
| 발굴 현장: 저습지 (26-33) · 달라란 (28-35) | 놈리건 (29-38) · 가시덩굴 우리 (29-38) |
| 붉은십자군 수도원 묘지 (30-38) · 도서관 (33-41) | 가라앉은 도시 (35-42) · 붉은십자군 수도원 무기고 (36-44) |
| 가시덩굴 구릉 (37-46) · 붉은십자군 수도원 대성당 (38-46) | 크롤도크 보루 (40-47) · 울다만 (41-51) |
| 줄파락 (44-54) · 마라우돈 (46-55) | 알카즈 감옥 (48-55) · 가라앉은 사원 (50-60) |
| 검은바위 나락 (52-60) · 검은아귀 요새 (55-60) | 스칼로맨스 (58-60) · 스트라솔름 정문 (58-60) |
| 스트라솔름 정비용 입구 (58-60) · 혈투의 전장 동쪽 (54-60) | 혈투의 전장 서쪽 (56-60) · 북쪽 (56-60) |
| 검은바위 첨탑 하층 (55-60) · 상층 (59-60) | 구체자의 정원 (58-60) |

- 새 던전 5곳(가라앉은 도시 · 크롤도크 보루 · 알카즈 감옥 · 검은아귀 요새 · 구체자의 정원)도 다른 던전처럼 지도 위 우두머리 위치, 목록(자동 체크, 전리품, 공략 메모), 일반 몹 전리품, 던전 퀘스트(보상 포함)가 있습니다. 검은아귀 요새의 희귀 몹 땅굴그물 어미만 대략적인 위치입니다.

### 화면 미리보기

![던전 지도 창](docs/images/ui_ko.png)

![설정창](docs/images/settings_ko.png)

> 실제 게임 화면입니다(WoW Forever, 한국어 클라이언트). 캐릭터 · 다른 플레이어 이름과 채팅 내용은 가렸습니다.

### 설치

1. `EzWoW-DungeonRouteGuide` 폴더를 `Interface/AddOns/` 폴더에 넣습니다.
2. 캐릭터 선택 화면의 **애드온** 목록에서 켭니다.
3. 던전에 들어가면 공략 창이 자동으로 열립니다. 밖에서는 `/ezdg` 또는 화면 런처 아이콘(좌클릭)으로 엽니다.

### 화면 사용법

| 번호 | 부분 | 설명 |
|---|---|---|
| ① | 다음 목표 바 (HUD) | 던전 안에서 **다음 목표와 진행도(처치한 우두머리/전체)**, 짧은 공략 메모를 보여 줍니다. **지도** 버튼은 공략 창을 열고, **파티 알림**은 현재 단계를 파티 채팅에 알립니다. |
| ② | 던전 선택 | 제목(던전 이름)을 누르면 던전 목록(권장 레벨, 지금 있는 던전 표시)이 열립니다. **현재 던전**은 지금 있는 던전 지도로 돌아오고, **목록**은 오른쪽 목록을 접고 펼치며, **설정**은 설정창을 엽니다. 지역(지도)이 여러 개인 던전은 지도 왼쪽 위에 **지역 선택** 버튼(남은 목표 수 표시)과 **다음 목표 → 지역** 바로가기가 나타납니다. |
| ③ | 지도 | 숫자 = 우두머리 순서, 모양·색 = 종류(금색 해골 우두머리 · 은색 해골 희귀 몹 · 파랑 NPC · 노랑 퀘스트 장소 · 초록 입구 · 다른 층으로 가는 통로). 희귀 몹·NPC·할 일은 번호 대신 아이콘, 노란 **!** = 퀘스트 대상, ✓ = 완료, 빛나는 표식 = 다음 목표. 무작위로 나오는 몹은 선택하면 다른 출현 후보 지점(작은 원)을 함께 보여 줍니다. **마우스 휠**로 확대, 확대 상태에서 **끌어서** 이동, **전체** 버튼으로 다시 맞춤. 표식을 누르면 상세 카드가 열리고, 파란 번호(지역 연결)를 누르면 연결된 지역 지도로 이동합니다. |
| ④ | 경로 / 퀘스트 / 준비 탭 | **경로**: 단계 목록(좌클릭 선택, 우클릭 완료 표시 전환), 맨 아래 **일반 몹** 줄을 누르면 일반 몹 드랍 목록. **퀘스트**: 이 던전 퀘스트의 시작·목표·보상, **최소 수락 레벨**(레벨이 부족하면 빨간색), 진행 상태. 좌클릭하면 던전 안 목표 위치, 우클릭하면 EzWoW-MapFinder로 세계지도 시작 위치를 찾습니다. **준비**: 입장 열쇠, 진영 주의사항(예: 달라란 호드 적대 경보), 추천 준비물. |
| ⑤ | 자동 체크 | 우두머리를 처치하면 그 단계가 ✓로 바뀌고 다음 목표가 **노란색**으로 강조됩니다. 목록 아래에 고른 단계의 공략 메모와 전리품 아이콘이 나옵니다. 새 인스턴스에 들어가면 진행이 자동으로 초기화됩니다. |
| ⑥ | 상세 카드 | 표식이나 단계를 누르면 공략 창 옆에 열립니다. 3D 모델(끌기: 회전 · 휠: 확대 · 우클릭: 처음 각도)과 전리품 목록. 일반 몹 드랍은 떨구는 몹과 드랍률도 보여 줍니다. 아이템을 **Shift+클릭**하면 채팅에 링크합니다. |
| ⑦ | 세계지도 던전 입구 | 입구 표식에 마우스를 올리면 던전 이름·권장 레벨·좌표가 나옵니다. **클릭**하면 그 던전의 공략 창이 열리고, **Shift+클릭**하면 입구 방향 화살표 안내를 시작하고 지도에 목적지 표시를 남깁니다(화살표 창에 던전 이름이 나옵니다). |

#### 그 밖의 기능

- **3D 지도**: 35개 던전 모두 지도 안 오른쪽 위 **2D · 3D**로 바꿔 볼 수 있습니다. 좌우로 끌면 돌고, 위아래로 끌면 기울어지고(0~90°, 15° 간격), 휠로 확대, 오른쪽 버튼으로 끌면 옮겨집니다. **기본 시점**은 처음 각도로 돌립니다.
- **전체 층 보기**: 층이 여러 개인 던전은 모든 층을 겹쳐 보거나 층 하나만 골라 봅니다. 목록의 단계를 누르면 그 층으로 바뀌고 표식이 강조됩니다.
- **퀘스트 위치와 선행 퀘스트**: 퀘스트 탭에서 퀘스트를 좌클릭하면 던전 안의 NPC·물체 위치가 2D·3D 지도에 강조됩니다(다시 누르면 꺼짐). 선행이 남은 퀘스트는 `선행 5/6`처럼 나오고, 툴팁에서 선행 퀘스트의 완료 여부를 보여 줍니다. 긴 목록은 **Shift**를 누르면 펼쳐집니다.
- **길 안내 선**: 길 자료가 있는 던전에서는 지도에 우두머리를 차례로 찾아가는 길을 선으로 그립니다. 다음 우두머리로 가는 길은 밝게 화살표로, 지난 길은 흐리게 보여 줍니다. 지도 위 **길** 버튼으로 켜고 끕니다. 지도에서 길을 누르면 그 길이 굵게 표시됩니다.
- **표시 켜고 끄기**: 지도 아래 범례의 체크 상자로 입구·우두머리·희귀·NPC·퀘스트·층 이동 표시를 종류별로 켜고 끕니다. 층(지역) 선택은 위쪽 던전 이름 옆에 있습니다.
- **창 크기**: 창 오른쪽 아래 모서리를 끌면 창이 커지거나 작아지고, 글자와 그림도 같은 비율로 바뀝니다(60~200%). 설정의 위치 초기화로 원래 크기로 돌아갑니다.
- **입구 방향 화살표**: 야외에서 선택한 던전 입구까지 방향과 남은 거리를 화살표로 안내합니다(`/ezdg go`, 끄기 `/ezdg go stop`, 런처 아이콘 우클릭).
- **추적 화살표 창**: 지도에 추적 핀이 있으면 핀 쪽을 가리키는 화살표 창이 뜹니다(X: 핀 지우기). 화살표 창은 게임 설정 > 애드온 > **EzWoW - Data Sharing**(`/ezshare`)에서 "화면의 추적 화살표 창"을 끄면 숨길 수 있습니다(지도의 핀은 그대로, 모든 EzWoW 애드온에 같이 적용).
- **세계지도 던전 입구**: 대륙·지역 지도에 던전 입구 표식을 표시하고(이름·권장 레벨 표시는 설정에서 선택), 가까이 붙은 입구(수도원 4구역 등)는 하나로 묶습니다. 묶인 표식을 누르면 던전을 고르는 메뉴가 나옵니다. 세계지도 왼쪽 아래 **3번째 도킹 버튼**을 누르면 던전 검색 막대가 펼쳐지고, 이름을 입력해 **Enter**를 누르면 입구가 있는 지역 지도로 이동합니다(전투 중에도 동작).
- **단축키** (게임 단축키 설정 → 애드온): 공략 창 열기/닫기, 다음 목표 완료, 현재 단계 파티 알림.
- **EzWoW - Data**가 설치돼 있으면 그 공용 자료를 함께 씁니다. 없어도 그대로 동작합니다.
- 보스·레어를 루팅한 층을 다른 EzWoW 사용자와 함께 모아 보스 층 정보와 목록을 더 정확하게 고칩니다(기록 공유). 여러 사용자가 확인한 곳은 단계 툴팁과 아래 설명에 “처치한 곳”으로 나오고, 그 지역에 들어가면 지도가 그 보스의 층으로 바뀝니다.
- **수도원 구역 판별**: 붉은십자군 수도원 4개 구역을 자동으로 구분하며, 판별이 늦으면 `/ezdg wing 도서관`처럼 직접 고를 수 있습니다.

### 설정창 (`/ezdg config`)

| 번호 | 항목 | 설명 | 기본값 |
|---|---|---|---|
| ① | 언어 | 상자를 누르고 목록(자동 · 한국어 · English · Deutsch · Français · Español · Русский · 简体中文 · 繁體中文)에서 고릅니다. | 자동 |
| ② | 던전 입장 시 공략 창 자동 열기 | 인스턴스에 들어가면 지도 창을 엽니다. | 켬 |
| ② | 화면 상단 다음 목표 바(HUD) 표시 | 미니 HUD | 켬 |
| ② | 던전 희귀 몹 발견 알림 | 희귀(은테) 몹을 대상/마우스오버로 발견하면 경보음과 알림 | 켬 |
| ② | 전투 중 공략 창 반투명화 | 전투가 시작되면 창을 흐리게 | 켬 |
| ② | 공략 창 위치 잠금 | 지도 창과 HUD를 끌어도 움직이지 않게 | 끔 |
| ② | 화면 바로가기 아이콘 표시 | 런처 아이콘 | 켬 |
| ③ | 세계지도에 던전 입구 / 이름 / 권장 레벨 표시 | 세계지도 표식 | 입구·권장 레벨 켬, 이름 끔 |
| ③ | 지도 버튼 좌하단 자동 정렬 | 세계지도 도킹 버튼 정렬 | 켬 |
| ③ | 지도 표식 위치 수동 편집 모드 | 단계를 고른 뒤 지도를 좌클릭해 표식을 옮기고, 우클릭으로 원래 자리로 되돌립니다. | 끔 |
| ③ | 던전에서 M 키로 이 지도 열기 | 던전 안에서 지도 키(기본 M)를 누르면 게임 지도 대신 던전 지도를 열고 닫습니다. 지도는 ESC로 닫히지 않습니다. | 켬 |
| ④ | 창 투명도 · 던전 지도 크기 | 배경 30~100%, 지도 260~620px | 90% · 380px |
| ⑤ | 도구 | 공략 창 열기, 입구 방향 화살표 안내 시작, 현재 던전 진행도 초기화, 편집한 표식 위치 내보내기 | - |
| ⑥ | 창·아이콘 위치 초기화 · 후원하기 | 공략 창, 화면 아이콘, 다음 목표 바, 입구 화살표, 세계지도 버튼을 처음 위치로 되돌리고 숨긴 화면 아이콘을 다시 표시 | - |

### 명령어 (`/ezdg`, `/drg`, `/dungeonroute`, `/던전길잡이`)

| 명령어 | 설명 |
|---|---|
| `/ezdg` | 공략 지도 창 열기/닫기 |
| `/ezdg config` (`설정`) | 설정창 |
| `/ezdg hud` | 미니 HUD 표시/숨기기 |
| `/ezdg next` (`skip`) · `/ezdg undo` · `/ezdg reset` | 다음 단계 완료 · 되돌리기 · 현재 던전 진행 초기화 |
| `/ezdg wing <구역\|auto>` | 수도원 구역 직접 지정 / 자동 판별로 복귀 |
| `/ezdg go [던전키]` · `/ezdg go stop` | 입구 방향 화살표 시작 · 끄기 |
| `/ezdg entrance set` | 지금 위치를 그 던전 입구로 저장 |
| `/ezdg auto` · `/ezdg rare` · `/ezdg icon` | 자동 열기 · 희귀 몹 알림 · 런처 아이콘 켜기/끄기 |
| `/ezdg lock` · `/ezdg alpha 30~100` · `/ezdg size 260~620` | 창 잠금 · 투명도 · 지도 크기 |
| `/ezdg edit` · `/ezdg export` | 표식 편집 모드 · 편집 내보내기 |
| `/ezdg map` · `/ezdg debug` | 미니맵 다시 불러오기 · 던전 정보 확인 |
| `/ezdg lang <auto\|ko\|en\|de\|fr\|es\|ru\|zhCN\|zhTW>` | 표시 언어 변경 |
| `/ezdg donate` (`후원`) | 후원 안내 |

### 저장 데이터

- `EzWoW_DungeonRouteGuideDB` (계정 공통): 설정, 창 위치, 표식 편집, 입구 위치.
- `EzWoW_DungeonRouteGuideCharDB` (캐릭터별): 던전 진행 상황.

### 알아두면 좋은 점

- 지도는 위가 북쪽인 고정 지도입니다. 미니맵 회전 옵션을 켜 두면 미니맵과 방향이 다를 수 있습니다.
- “위치 미확인”으로 표시된 단계는 지도 표식 없이 목록에만 나옵니다.
- 퀘스트 우클릭 위치 검색은 `EzWoW-MapFinder`가 있어야 동작합니다.

<!-- ezwow-pad-share -->
### 게임패드
- 게임패드 UI를 켜면 EzWoW 창을 패드로 다룰 수 있습니다. 방향키로 이동, A(✕)로 누르기, X(□)로 오른쪽 클릭, LB/RB로 스크롤, B(○)로 닫기입니다. 창 아래에 연결된 패드 모양으로 키 안내가 나옵니다.
- 블리자드 창이 열려 있지 않을 때 **보기(Back) / Create 버튼**을 누르면 화면의 EzWoW 프레임(유틸리티 바, 퀘스트 목록 등)으로 이동합니다. 다시 누르거나 B를 누르면 돌아갑니다.
- 세계지도에서는 보기 / Create 버튼으로 왼쪽 아래 EzWoW 아이콘에 갑니다.
- 다른 버튼을 쓰려면 설정 > 단축키 > 애드온 > EzWoW > "게임패드: EzWoW 창으로 이동/돌아가기"에 지정합니다(EzWoW-MapFinder가 설치돼 있을 때).

### 기록 공유
- 모든 EzWoW 애드온이 함께 쓰는 기록 공유가 **기본으로 켜져 있습니다**. 직접 확인한 퀘스트 NPC, 희귀 몬스터 목격, 아이템 드롭, 채집 위치를 다른 EzWoW 사용자와 나눕니다.
- `/ezshare` 또는 `/공유`: `on` / `off` 켜기·끄기, `channel on` / `channel off` 서버 채널 사용, `status` 현재 상태와 기록 수.
- 같은 기록을 되풀이해 보내지 않고, 상대에게 없는 기록만 주고받습니다. `/ezshare` 창의 사람 탭에서 상대가 쓰는 공유 버전과 EzWoW 애드온 버전을 볼 수 있습니다.

---

## English

### Overview

A dungeon route guide. Every supported dungeon has a real minimap-tile map, with the **route order, bosses, rares and quest spots** numbered on top. Inside a dungeon it detects the dungeon and floor, and ticks steps off automatically as bosses die. It also lists dungeon quests (minimum level, rewards), shows an outdoor arrow to the entrance and marks entrances on the World Map.

| Dungeons (levels) | |
|---|---|
| Ragefire Chasm (13-18) · The Hall of Thanes (13-20) | Wailing Caverns (15-24) · The Deadmines (17-26) |
| Ruins of Lordaeron (15-22) · Shadowfang Keep (20-30) | Blackfathom Deeps (24-32) · The Stockade (24-32) |
| Excavation Site: Wetlands (26-33) · City of Dalaran (28-35) | Gnomeregan (29-38) · Razorfen Kraul (29-38) |
| Scarlet Monastery Graveyard (30-38) · Library (33-41) | The Drowned City (35-42) · Scarlet Monastery Armory (36-44) |
| Razorfen Downs (37-46) · Scarlet Monastery Cathedral (38-46) | Krol'dok Stronghold (40-47) · Uldaman (41-51) |
| Zul'Farrak (44-54) · Maraudon (46-55) | Alcaz Prison (48-55) · Sunken Temple (50-60) |
| Blackrock Depths (52-60) · Blackmaw Hold (55-60) | Scholomance (58-60) · Stratholme - Main Gate (58-60) |
| Stratholme - Service Entrance (58-60) · Dire Maul - East (54-60) | Dire Maul - West (56-60) · North (56-60) |
| Lower Blackrock Spire (55-60) · Upper (59-60) | The Shaper's Terrace (58-60) |

- The five new dungeons (The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, The Shaper's Terrace) have boss spots on the map like the others, plus the boss and rare list (auto check, loot, tips), trash loot and dungeon quests (with rewards). Only the Blackmaw Hold rare Tunnelweb Matriarch has an approximate spot.

### Screenshots

![Dungeon map window](docs/images/ui_en.png)

![Settings window](docs/images/settings_en.png)

> In-game screenshots with the addon set to English. The game client is Korean, so game text such as zone, item and spell names stays Korean. Character and player names and chat text are blurred.

### Installation

1. Copy the `EzWoW-DungeonRouteGuide` folder into `Interface/AddOns/`.
2. Enable it in the **AddOns** list on the character select screen.
3. The guide opens automatically when you enter a dungeon. Elsewhere, use `/ezdg` or left-click the launcher icon.

### Using the window

| No. | Part | Description |
|---|---|---|
| ① | Next-objective bar (HUD) | Inside a dungeon: **next objective and progress (bosses killed / total)** with a short tip. **Map** opens the guide, **Tell party** posts the current step to party chat. |
| ② | Pick a dungeon | Click the title for the dungeon list (with levels; the one you are in is marked). **Current** returns to the dungeon you are in, **List** toggles the side list, **Options** opens settings. Dungeons with several areas (maps) get an **area** button at the top-left of the map (with objectives left) and a **Next objective → area** shortcut. |
| ③ | Map | Number = boss order, shape and colour = type (gold skull boss · silver skull rare · blue NPC · yellow quest spot · green entrance · passage to another floor). Rares, NPCs and tasks show an icon instead of a number, yellow **!** = quest target, ✓ = done, glowing marker = next objective. Selecting a random spawn also shows its other possible spots (small rings). **Mouse wheel** zooms, **drag** to pan when zoomed, **Fit** resets. Click a marker for its detail card; click a blue link number to jump to the connected area. |
| ④ | Route / Quests / Prep tabs | **Route**: step list (left-click select, right-click toggle done); the **Trash mobs** row at the bottom opens the trash-drop list. **Quests**: start, objective and rewards for each dungeon quest, **minimum level** (red when too low) and status. Left-click shows the in-dungeon objective, right-click finds the quest start on the World Map with EzWoW-MapFinder. **Prep**: keys, faction warnings (e.g. Horde hostility in Dalaran), suggested supplies. |
| ⑤ | Auto check | Killing a boss ticks its step and highlights the next one in **yellow**. The selected step's tip and loot icons appear below the list. Progress resets automatically on a new instance. |
| ⑥ | Detail card | Opens next to the guide when you click a marker or step: 3D model (drag: rotate · wheel: zoom · right-click: reset) and the loot list. Trash drops also show which mobs drop them and how often. **Shift+click** an item to link it. |
| ⑦ | World Map entrances | Hover an entrance pin for the dungeon name, levels and coordinates. **Click** opens that dungeon's guide window; **Shift+click** starts the entrance arrow and sets a map waypoint (the arrow window shows the dungeon name). |

#### More features

- **3D map**: all 35 dungeons can be switched between **2D and 3D** at the top right of the map. Drag sideways to turn, up or down to tilt (0–90° in 15° steps), wheel to zoom, drag with the right button to move. **Reset view** returns to the first angle.
- **All floors**: dungeons with several floors can show all of them at once or one at a time. Clicking a step in the list switches to its floor and highlights its mark.
- **Quest spots and prerequisites**: left-click a quest in the Quests tab to highlight its NPCs and objects inside the dungeon on the 2D and 3D maps (click again to clear). Quests with prerequisites left show `Pre 5/6`, and the tooltip shows which are done. Hold **Shift** to expand long lists.
- **Path lines**: in dungeons with path data the map draws the way from boss to boss; the way to the next boss is bright with arrows, finished parts are faint. The **Path** button on the map turns it on or off. Click a way on the map to make it thick.
- **Mark switches**: the check boxes in the legend under the map show or hide each kind of mark (entrance, boss, rare, NPC, quest, floor change). The area picker sits next to the dungeon name at the top.
- **Window size**: drag the window's bottom-right corner to make it bigger or smaller; text and pictures scale with it (60-200%). Reset positions in the settings brings back the normal size.
- With **EzWoW - Data** installed its shared data is used too; without it everything still works.
- The floors where bosses and rares were looted are gathered with other EzWoW users (record sharing) to make boss floors and lists more accurate. The sub-zone several users saw shows as “Killed in” in the step tooltip and the tip below the list, and entering it switches the map to that boss's floor.
- **Entrance arrow**: outdoors, an arrow shows the direction and distance to the chosen dungeon entrance (`/ezdg go`, stop with `/ezdg go stop`, or right-click the launcher icon).
- **Tracking arrow window**: while a pin is set on the map, an arrow window points to it (X clears the pin). To hide the arrow window, uncheck "Arrow window on screen" in Options > AddOns > **EzWoW - Data Sharing** (`/ezshare`); the pin on the map stays, for all EzWoW addons.
- **World Map entrances**: entrance pins on continent and zone maps (names and recommended levels are optional in the settings); entrances close together (the four Monastery wings) are grouped, and clicking a group lets you pick the dungeon from a menu. The **3rd dock button** at the bottom-left of the World Map opens a dungeon search bar; type a name and press **Enter** to jump to the zone of its entrance (works in combat too).
- **Key bindings** (Key Bindings → AddOns): toggle the guide, mark next done, announce the current step.
- **Monastery wings**: the four Scarlet Monastery wings are detected automatically; if detection is slow, choose one with `/ezdg wing library` etc.

### Settings window (`/ezdg config`)

| No. | Option | Description | Default |
|---|---|---|---|
| ① | Language | Click the box and pick from the list (Auto · 한국어 · English · Deutsch · Français · Español · Русский · 简体中文 · 繁體中文). | Auto |
| ② | Auto-open guide on dungeon entry | Opens the map window on entering an instance | On |
| ② | Show next-objective HUD bar | Mini HUD | On |
| ② | Rare mob spotted alert | Sound and alert when a rare (silver) mob is targeted or moused over | On |
| ② | Fade guide window in combat | Dims the window when combat starts | On |
| ② | Lock guide window | Map window and HUD cannot be dragged | Off |
| ② | Show floating launcher icon | Launcher icon | On |
| ③ | Show dungeon entrances / names / recommended levels on World Map | World Map pins | Entrances and levels on, names off |
| ③ | Auto-align map button (bottom-left) | World Map dock alignment | On |
| ③ | Marker position edit mode | Pick a step, left-click the map to move its marker, right-click to restore it | Off |
| ③ | M key opens this map in dungeons | Inside a dungeon the map key (M by default) opens and closes the route map instead of the game map. ESC does not close the map. | On |
| ④ | Window opacity · Dungeon map size | Background 30–100%, map 260–620 px | 90% · 380 px |
| ⑤ | Tools | Open the guide, start the entrance arrow, reset current dungeon progress, export marker edits | - |
| ⑥ | Reset window & icon positions · Support | Moves the guide, launcher icon, objective bar, entrance arrow and World Map button back to their defaults and shows a hidden launcher icon again | - |

### Slash commands (`/ezdg`, `/drg`, `/dungeonroute`, `/던전길잡이`)

| Command | Description |
|---|---|
| `/ezdg` | Open/close the map window |
| `/ezdg config` | Settings |
| `/ezdg hud` | Show/hide the mini HUD |
| `/ezdg next` (`skip`) · `/ezdg undo` · `/ezdg reset` | Mark next step done · undo · reset current dungeon progress |
| `/ezdg wing <wing\|auto>` | Choose the Monastery wing / return to auto detection |
| `/ezdg go [key]` · `/ezdg go stop` | Start · stop the entrance arrow |
| `/ezdg entrance set` | Save your current spot as the entrance |
| `/ezdg auto` · `/ezdg rare` · `/ezdg icon` | Toggle auto-open · rare alert · launcher icon |
| `/ezdg lock` · `/ezdg alpha 30-100` · `/ezdg size 260-620` | Lock window · opacity · map size |
| `/ezdg edit` · `/ezdg export` | Marker edit mode · export edits |
| `/ezdg map` · `/ezdg debug` | Reload minimap tiles · dungeon info |
| `/ezdg lang <auto\|ko\|en\|de\|fr\|es\|ru\|zhCN\|zhTW>` | Change display language |
| `/ezdg donate` | Support info |

### Saved data

- `EzWoW_DungeonRouteGuideDB` (account-wide): settings, window positions, marker edits, entrance spots.
- `EzWoW_DungeonRouteGuideCharDB` (per character): dungeon progress.

### Tips

- Maps are fixed north-up. With minimap rotation enabled, your minimap may face a different way.
- Steps marked “Spot unconfirmed” appear in the list but not on the map.
- Right-click quest location search requires `EzWoW-MapFinder`.

### Gamepad
- With the gamepad UI on, EzWoW windows work with a gamepad: D-pad to move, A (✕) to press, X (□) for right-click, LB/RB to scroll, B (○) to close. A key guide in your pad's button style shows under the window.
- With no game window open, press **View (Back) / Create** to move to the EzWoW frames on screen (Utility Bar, quest list and more). Press it again or B to go back.
- On the World Map, View / Create moves to the EzWoW icons at the bottom left.
- To use another button, set Key Bindings > AddOns > EzWoW > "Gamepad: move to / leave the EzWoW frames" (with EzWoW-MapFinder installed).

### Record sharing
- Record sharing, used by all EzWoW addons, is **on by default**. Quest NPCs, rare monster sightings, item drops and gathering spots you have seen yourself are shared with other EzWoW users.
- `/ezshare`: `on` / `off` to turn it on or off, `channel on` / `channel off` for the server channel, `status` for the current state and record counts.
- Records are not sent again and again: players exchange only what the other side does not have yet. The Players tab of the `/ezshare` window shows each player's sharing version and EzWoW addon versions.

---

## Data credits / 데이터 출처

- Many boss and rare spots on the dungeon maps were worked out from monster spawn positions in **Classic-DB** of the CMaNGOS project ([cmangos/classic-db](https://github.com/cmangos/classic-db), GNU GPL v3). See `LICENSE-DATA.md` and `LICENSE-DATA-NOTICE.md`.
- 던전 지도의 보스·레어 위치 상당수는 CMaNGOS 프로젝트의 **Classic-DB**([cmangos/classic-db](https://github.com/cmangos/classic-db), GNU GPL v3)의 몬스터 출현 위치로 계산했습니다. `LICENSE-DATA.md`, `LICENSE-DATA-NOTICE.md`를 참고하세요.

---

## Support / 후원

If you find this addon useful, you can support its development.

애드온이 도움이 되셨다면 개발 후원으로 응원해 주세요.

[Buy Me a Coffee ☕](https://buymeacoffee.com/qqhrqqhr2)

<a href="https://buymeacoffee.com/qqhrqqhr2"><img src="docs/images/bmc_qr.png" alt="Buy Me a Coffee 후원 QR 코드" width="220" /></a>
