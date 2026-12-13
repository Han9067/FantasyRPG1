# 실바렌 모험기

v318 백업을 바탕으로 만든 Godot 4.7.2 프로젝트입니다. 현재 공개 빌드에서는 실바렌 왕국의 도시를 여행하며 거래, 길드 의뢰, 휴식과 탐험을 이용할 수 있습니다. Web 빌드도 같은 GDScript와 Godot 씬으로 실행됩니다.

게임 문구에서 항목을 나열할 때는 쉼표 뒤에 한 칸을 띄웁니다.

## 실행

Godot 4.7.2에서 [project.godot](project.godot)을 불러오고 **F6 대신 F5**로 프로젝트를 실행합니다. Godot의 내보내기 템플릿을 설치하면 **프로젝트 → 내보내기 → Web**에서 브라우저용 빌드를 만들 수 있습니다.

```sh
mkdir -p build/web
godot --headless --editor --import
godot --headless --export-release Web build/web/index.html
python3 -m http.server 3000 --directory build/web
```

브라우저에서 로컬 서버의 3000번 포트를 엽니다. Web 내보내기는 단일 스레드 모드이며 WebGL 2가 필요합니다.

GitHub Pages 배포 시 최신 `gh-pages` 체크아웃을 준비한 뒤 소스 저장소에서 `tools/prepare_web_release.sh /path/to/gh-pages`를 실행합니다. 스크립트는 현재 커밋으로 웹 빌드를 만들고, 첫 배포는 `0.0.0`, 이후 새 커밋을 배포할 때마다 패치 번호를 1씩 올립니다. 새 빌드가 성공하면 이전 버전 폴더를 삭제하고 최신 버전 한 개와 시작 페이지를 함께 스테이징합니다. 같은 커밋을 다시 실행하면 버전 번호를 유지합니다. 결과를 `gh-pages`에 커밋하고 푸시합니다. 기본 주소는 최신 게임으로 연결되며, 스크립트가 출력하는 버전별 테스트 주소는 해당 버전이 게시된 동안 사용할 수 있습니다.

## 모험가 생성

- `resource/Sprites/Characters`의 얼굴, 눈, 머리에 `Armor`의 의상을 겹쳐 표시합니다. 대기는 의상 1~4번 프레임, 걷기는 5~8번 프레임을 사용합니다.
- 의상은 장비 탭의 ID와 Armor 폴더를 대조해 한글 이름으로 표시합니다. 무기 선택기는 [연동 시트의 무기 탭](https://docs.google.com/spreadsheets/d/1K_iLuOamkI7cO8f8AjR0Is02aYl6BEZCQu0vZB1whSE/edit?gid=1405360998#gid=1405360998)을 읽습니다. ID와 `resource/Sprites/Weapons`의 무기 종류별 하위 폴더에 있는 PNG 파일명이 대소문자까지 일치하는 장비를 표시합니다. ID 열은 필수이며 이름과 Y축 보정 열은 선택 사항입니다. 시트 연결이 지연되면 빌드에 포함된 목록을 사용합니다.
- 새게임의 모험가 만들기 화면에서 저장된 여정을 불러올 수 있습니다. NPC 데이터는 비활성화했습니다. 몬스터 처치 보상은 경험치만 지급합니다.

## 탐험 전투 테스트

- 테스트 기간에는 `scripts/game_state.gd`의 `TEST_DASH`가 모든 시작 무기에 질주를 지급합니다. 새로 시작하면 2번 키로 사용합니다. 기존 슬롯에 다른 기술이 있으면 빈 칸에 배정하며, 임시 지급분은 저장 파일에 기록하지 않습니다.
- 질주는 방향키나 WASD를 누른 방향으로 0.2초간 최대 192px 이동합니다. 이동키를 누르지 않으면 발동하지 않으며 SP와 쿨타임을 소모하지 않습니다. 처음 0.12초 동안 몬스터의 공격을 피합니다. 장애물에 부딪히면 이동과 회피가 함께 끝납니다.
- 도끼로 시작하면 내려찍기, 둔기로 시작하면 강타를 1번 키에 배정합니다. 각각 2타일 안의 지름 2타일 원을 클릭해 사용합니다.
- 플레이어의 한손 베기는 50ms, 양손 베기는 75ms입니다. 각각 120ms, 160ms 동안 남는 궤적은 추가 피해를 주지 않습니다. 연속 공격 간격은 무기 시트를 따릅니다.
- 창은 105ms 동안 당기고 55ms에 찌른 뒤 95ms 동안 끝 자세를 유지하고 205ms에 복귀합니다. 직선 잔상은 창끝을 따르며 적중한 위치에서만 빛이 번집니다. 사거리와 재공격 간격은 기존 무기 데이터를 따릅니다.
- 활은 발사할 때 손과 함께 반동이 생깁니다. 화살 깃 뒤에 남는 궤적과 명중 파편은 피해 판정에 영향을 주지 않습니다.

## 원본 데이터 가져오기

수정된 v318 계열 백업으로 데이터와 스프라이트를 갱신하려면, 임시 디렉터리에 Node 의존성을 설치해 변환기를 실행합니다.

```sh
npm install --prefix /tmp/sylvaren-tools --no-audit --no-fund @napi-rs/canvas@0.1.80
NODE_PATH=/tmp/sylvaren-tools/node_modules node tools/import_v318.cjs /path/to/Fantasy_RPG_Project
```

## 검증

테스트는 모험가 생성 화면, 스프라이트 프레임, 무기 ID 필터, 저장된 여정 복원과 몬스터 경험치 보상을 검사합니다.

```sh
godot --headless --editor --import
XDG_DATA_HOME="$(mktemp -d)" godot --headless --script res://tests/smoke.gd
```
