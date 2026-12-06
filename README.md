# 중세 판타지에서 살아가기

v318 백업을 바탕으로 만든 Godot 4.7.2 프로젝트입니다. 원본 브라우저 게임의 픽셀 아트, 한국어 텍스트, 시트에서 반영된 데이터로 실바렌 왕국을 플레이할 수 있습니다. Web 빌드도 같은 GDScript와 Godot 씬으로 실행됩니다.

## 실행

Godot 4.7.2에서 [project.godot](project.godot)을 불러오고 **F6 대신 F5**로 프로젝트를 실행합니다. Godot의 내보내기 템플릿을 설치하면 **프로젝트 → 내보내기 → Web**에서 브라우저용 빌드를 만들 수 있습니다.

```sh
mkdir -p build/web
godot --headless --editor --import
godot --headless --export-release Web build/web/index.html
python3 -m http.server 3000 --directory build/web
```

브라우저에서 로컬 서버의 3000번 포트를 엽니다. Web 내보내기는 단일 스레드 모드이며 WebGL 2가 필요합니다. 저장 슬롯은 같은 브라우저와 사이트 주소에서 다시 불러올 수 있습니다.

## 플레이

- 모험가 이름, 나이, 성별, 외형과 시작 무기를 정하고 능력치 점수 10점을 배분합니다. 지도에서 시작 도시를 고릅니다.
- 도시에서는 인벤토리를 관리하고 거래, 제작, 휴식, 길드 의뢰를 진행합니다. 도로로 연결된 도시를 선택하면 이동할 수 있습니다.
- 탐험에서는 **WASD / 방향키**나 우클릭으로 이동하고, **좌클릭 / Space**로 공격합니다. **Q**는 체력 물약, **E**는 가까운 전리품, **숫자키**는 캐릭터 화면에 등록한 기술입니다. 서쪽 출구에서는 귀환할 수 있습니다.
- 도시 화면에서 **저장**을 눌러 세 슬롯 중 하나에 직접 기록합니다.

## 데이터와 포팅 범위

ZIP의 v318 런타임 데이터에서 도시와 도로, 64개 외형, 27개 탐험 지역, 몬스터 배치와 던전 통로, 아이템·기술·제작법을 가져왔습니다. 배치 생성에 시드를 적용해 같은 파일을 다시 만들 수 있습니다. 연동 스프레드시트는 ZIP의 스냅샷을 통해 반영되어 있으며, 현재 포트에는 실시간 동기화나 시트 쓰기가 없습니다. 가져오기에 사용할 원본은 사용자가 제공한 ZIP의 `dist`입니다.

전투 동작, 기술 판정, 의뢰와 NPC 화면은 이 포트용으로 구현했습니다. v318의 동료/파티, 길들이기, 특수 의뢰, 도적 습격, 지도 편집과 기존 브라우저 저장 데이터 이전은 이 버전의 범위 밖입니다. 몬스터의 고유 행동과 스킬 효과도 일부 단순화했습니다.

수정된 v318 계열 백업으로 데이터와 스프라이트를 갱신하려면, 임시 디렉터리에 Node 의존성을 설치해 변환기를 실행합니다.

```sh
npm install --prefix /tmp/sylvaren-tools --no-audit --no-fund @napi-rs/canvas@0.1.80
NODE_PATH=/tmp/sylvaren-tools/node_modules node tools/import_v318.cjs /path/to/Fantasy_RPG_Project
```

## 검증

새 사용자 데이터 경로에서 테스트를 실행하면 실제 앱 씬으로 캐릭터 생성, 도시 이동, 거래, 전투와 던전, 저장 후 불러오기를 확인합니다.

```sh
godot --headless --editor --import
XDG_DATA_HOME="$(mktemp -d)" godot --headless --script res://tests/smoke.gd
```
