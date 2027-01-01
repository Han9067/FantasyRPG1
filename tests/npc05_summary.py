"""Summarise one version. Pass trace and perf logs separately.

python3 tests/npc05_summary.py party.log raid.log pressure.log > weapons.csv
python3 tests/npc05_summary.py perf*.log > timings.csv
"""
import csv
import json
import math
import statistics
import sys
from collections import defaultdict
from pathlib import Path


WEAPONS = {
    "sword_shield": "검/방패", "axe_shield": "도끼/방패", "mace_shield": "둔기/방패",
    "dual": "쌍수", "single": "한손검", "twohand": "양손검", "spear": "창",
    "polearm": "폴암", "bow": "활", "staff": "지팡이",
}
MAPS = {"woodland": "일반 숲", "orc_forest": "오크 숲", "gray_wolf": "붉은 늑대",
        "redmane_boar": "흰색 갈기", "queen_spider": "거대 여왕 거미",
        "raid": "죽음의 기사", "ambush": "거대 거미 4마리 모의전"}


def battles(paths):
    for path in paths:
        site = None
        for line in Path(path).read_text(encoding="utf-8").splitlines():
            if line.startswith(("SCRIPT ERROR", "ERROR:", "FAIL ", "Invalid setup")):
                raise ValueError(f"{path} {line}")
            if line.startswith("SITE "):
                site = line.split()[1]
            elif line.startswith(("PARTY04 ", "TRIAL ")):
                trial = json.loads(line.split(" ", 1)[1])
                key = trial.get("case", "raid")
                if key == "woodland":
                    key = site
                group = ("사냥" if key in ("woodland", "orc_forest") else
                         "레이드" if key == "raid" else "별도 시험" if key == "ambush" else "일반 보스")
                yield group, key, trial


def summary(rows):
    size = len(rows)
    live = sum(row["alive"] for row in rows)
    hp = sum(row["hp_used"] for row in rows)
    active = sum(row["active"] for row in rows)
    windows = sum(row["windows"] for row in rows)
    hits = sum(row.get("hits", 0) for row in rows)
    # The lethal tick still began with a living actor.
    ticks = sum(row.get("alive_ticks", 0) + (not row["alive"]) for row in rows)
    casts = [sum(row.get("shield", {}).get(skill, 0) for row in rows)
             for skill in ("shield_block", "defensive_stance", "shield_bash")]
    return [size, live, round(100*live/size, 2), hp, round(hp/size, 3),
            active, windows, round(100*active/windows, 2),
            sum(row.get("hits", 0) > 0 for row in rows), hits, round(hits*30/ticks, 3), *casts]


def main():
    actors = defaultdict(list)
    times = defaultdict(list)
    for group, key, trial in battles(sys.argv[1:]):
        maps = [MAPS[key]] if group == "별도 시험" else ["합계", MAPS[key]]
        if trial.get("us"):
            times[group].extend(trial["us"])
            continue
        rows = trial["actors"]
        if len(rows) != (11 if key == "raid" else 3):
            raise ValueError("Invalid roster")
        for row in rows:
            for label in maps:
                for role in ["전체", WEAPONS[row["role"]]]:
                    actors[group, label, role].append(row)
                if row["role"].endswith("_shield"):
                    actors[group, label, "방패 3종"].append(row)
    if bool(times) == bool(actors):
        raise ValueError("Supply either trace or timing logs")
    write = csv.writer(sys.stdout).writerow
    if times:
        write(["구분", "갱신 횟수", "평균 ms", "중앙값 ms", "P95 ms", "P99 ms"])
        for group, ticks in times.items():
            ticks.sort()
            write([group, len(ticks), round(statistics.mean(ticks)/1000, 3),
                   statistics.median(ticks)/1000,
                   *[ticks[math.ceil(x*len(ticks))-1]/1000 for x in (0.95, 0.99)]])
        return
    write(["구분", "장소", "무기", "출전", "생존", "생존율 %", "체력 물약 합계", "체력 물약/출전",
           "적중 구간", "생존 구간", "공격 참여율 %", "1회 이상 적중한 출전", "총 적중", "생존 초당 적중",
           "막기", "자세", "밀치기"])
    for descriptor, rows in actors.items():
        write([*descriptor, *summary(rows)])


if __name__ == "__main__":
    main()
