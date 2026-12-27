// Run against the extracted v318 archive. Requires Node.js and @napi-rs/canvas.
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const { createCanvas } = require("@napi-rs/canvas");

const root = path.resolve(__dirname, "..");
if (!process.argv[2]) throw new Error("Pass the extracted Fantasy_RPG_Project directory.");
const dist = path.resolve(process.argv[2], "dist");
const original = (file) => require(path.join(dist, file));
const text = (file) => fs.readFileSync(path.join(dist, file), "utf8");
const copy = (file) => {
  const target = path.join(root, file);
  fs.mkdirSync(path.dirname(target), { recursive: true });
  fs.copyFileSync(path.join(dist, file), target);
};
const core = original("core.js");
const field = original("field-core.js");
const dungeon = original("dungeon.js");
const map = original("world-map.json");
const roads = original("world-roads.js").network(map.terrain, map.cities, map.roads);
const fieldSource = text("field.js");
const regions = vm.runInNewContext(
  fieldSource.slice(fieldSource.indexOf(" const regions="), fieldSource.indexOf(" regions.push({id:'boss_test'")) + "\nregions",
);
const fieldBuilders = {
  gnoll_den: field.gnollDenMap, abandoned_mine: field.abandonedMineMap,
  goblin_den: (index, random) => field.specialMap(index, "dungeon", 2, random),
  crypt: field.cryptMap, spider_cave: field.spiderMap, ash_forest: field.ashForestMap,
  ash_forest_center: field.ashForestCenterMap, swamp_entrance: field.swampEntranceMap,
  grootslang_raid: field.grootslangRaidMap, brown_plains: field.brownPlainsMap,
  madris_grassland: field.madrisGrasslandMap, orc_forest: field.orcForestMap,
};

// Eight permanent slots per species and four more for the rolled boss's species.
// Keep each group in its own band even while patrolling up to 160px from home.
function configureGrassland(region) {
  if (!/^grassland(?:_\d+)?$/.test(region.id)) return;
  region.bossPool = ["slime_king", "hobgoblin"];
  region.monsters = ["슬라임", "고블린"];
  const [field, arena] = region.floors;
  const offsets = [[-150, 0], [140, -450], [150, 260], [-120, 545], [-140, -290], [110, 10],
                   [0, -610], [110, -235], [-170, 280], [120, 540]];
  let seed = region.city;
  const jitter = (amount) => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return Math.round((seed / 2**31 - 1) * amount);
  };
  field.monsters = ["slime", "goblin"].flatMap((kind, zone) =>
    offsets.map(([dx, dy], index) => ({
      kind, x: field.width * (zone + 1) / 3 + dx + jitter(30),
      y: field.height / 2 + dy + jitter(48),
      ...(index >= 6 && { dominantOnly: true }),
    })));
  // Append after the seeded layout so the original positions stay unchanged.
  for (const y of [225, field.height - 225]) {
    field.monsters.push(
      {kind: "slime", x: 420 + jitter(40), y: y + jitter(35)},
      {kind: "goblin", x: field.width - 420 + jitter(40), y: y + jitter(35)},
    );
  }
  arena.width = Math.round(field.width * 0.7);
  arena.height = Math.round(field.height * 0.7);
  arena.monsters = [{kind: "slime_king", x: arena.width / 2, y: arena.height / 2, boss: true}];
}

function configureWoodland(region) {
  if (!/^woodland(?:_\d+)?$/.test(region.id)) return;
  region.bossPool = ["gray_wolf", "redmane_boar"];
  region.monsters = ["늑대", "멧돼지"];
  const [field, arena] = region.floors;
  // Keep the existing clearings between trees.
  for (const spawn of field.monsters) {
    if (spawn.kind === "goblin") spawn.kind = "wolf";
  }
  // Two outer clearings shared by all six first-floor tree layouts.
  field.monsters.push(
    {kind: "wolf", x: 2100, y: 220, boss: false},
    {kind: "boar", x: 820, y: 1610, boss: false},
  );
  arena.monsters = [{kind: "gray_wolf", x: arena.width / 2, y: arena.height / 2, boss: true}];
}

for (const region of regions) {
  let seed = [...region.id].reduce((value, letter) => (31 * value + letter.charCodeAt(0)) >>> 0, 17);
  const random = () => ((seed = (Math.imul(1664525, seed) + 1013904223) >>> 0) / 2**32);
  const build = fieldBuilders[region.id] || ((index, rng) => field.makeMap(index, rng, region.id));
  if (region.id === "orc_forest") region.maps = 1;
  region.floors = Array.from({ length: region.maps }, (_, index) => {
    const area = build(index, random);
    if (region.type === "던전") {
      area.region = region.id;
      dungeon.populate(area);
    }
    const grove = /^woodland(?:_\d+)?$/.test(region.id) || region.id === "orc_forest";
    let trees = [];
    if (["swamp_entrance", "grootslang_raid"].includes(region.id)) {
      trees = field.woodlandTrees(index, area.monsters).filter((tree) => tree.variant > 0.55)
        .map((tree) => ({ ...tree, style: 2 }));
    } else if (!grove && field.isWoodland(region.id)) {
      const style = region.id.startsWith("ash_forest") ? 1 : 0;
      trees = field.woodlandTrees(index, area.monsters).map((tree) => ({ ...tree, style }));
    }
    return {
      width: area.width || field.WIDTH, height: area.height || field.HEIGHT,
      monsters: area.monsters.map(({kind, x, y, boss}) => ({kind, x, y, boss})),
      ...(grove && {grove: index === 0 ? region.id : "glade"}),
      trees: trees.map(({x, y, style, variant}) => ({x, y, style, variant})),
      walls: area.dungeon?.cells || [],
      no_respawn: Boolean(area.noRespawn || area.dungeon),
    };
  });
  configureGrassland(region);
  configureWoodland(region);
  if (region.id === "orc_forest") {
    // Populate the eastern edge.
    for (const y of [880, 1640]) region.floors[0].monsters.push({kind: "orc", x: 2250, y, boss: false});
  }
  if (region.id.split("_").includes("grassland")) region.terrain = "grassland";
}
const templates = Object.fromEntries(core.WEAPONS.starters.map((id) => [
  id, core.create("이름 없는 모험가", 20, 0, id, core.defaultAttributes()),
]));

for (const template of Object.values(templates)) {
  const staff = template.startingWeapon === "staff";
  template.activeSkills = staff ? ["magic_arrow"] : [];
  template.activeProgress = staff ? { magic_arrow: { level: 0, xp: 0 } } : {};
  template.skillCooldowns = {};
  template.quickSlots = Array(10).fill(null);
  if (staff) {
    template.quickSlots[0] = "skill:magic_arrow";
    template.items = template.items.filter(item => item.type !== "magic");
    for (let i = 0; i < 5; i++) {
      const x = i + 2; // The two starting health potions occupy the first entries.
      template.items.push({ id: `start-potion-${x}`, type: "magic", x, y: 0 });
    }
  }
}

const terrainFiles = [
  "rotk-grass.png", "rotk-forest.png", "terrain-rotk-style.png",
  "volcanic-ground-bridge.png", "mountain-triples.png",
];
const monsters = {
  wolf: ["wolf-meadow.png"], warg: ["warg-218.png"],
  corrupted_golem: ["corrupted_golem-218.png"], wasteland_troll: ["wasteland_troll-288.png"],
  chimera: ["chimera-288.png"], manticore: ["manticore-288.png"],
  bear: ["bear-306.png"], dire_wolf: ["dire_wolf-306.png"], red_bear: ["red_bear-306.png"],
  lizardman: ["lizardman-309.png"], giant_crocodile: ["giant_crocodile-309.png"],
  basilisk: ["basilisk-310.png"], ogre: ["ogre-312.png"], grootslang: ["grootslang-316.png"],
};
for (const [id, [file]] of Object.entries(monsters)) {
  monsters[id] = "assets/monsters/" + file;
}
const files = [
  ...terrainFiles.map((file) => "assets/" + file),
  "assets/home-main.png",
  "assets/terrain/meadow-variants64.png", "assets/terrain/cave.png",
  "assets/npcs/guild-receptionist.png",
  ...Object.values(monsters),
  ...Object.values(core.ACTIVE_SKILLS).flatMap((skill) => [skill.icon, skill.sheet, skill.flightSheet]).filter((file) => file?.startsWith("assets/skills/")),
  "assets/skills/wide-slash-uploaded.png",
].filter((file) => file && fs.existsSync(path.join(dist, file)));
new Set(files).forEach(copy);

// Rasterize the archived procedural art. The shipped game uses only PNGs
// and JSON from this conversion and needs neither Chromium nor the old JS.
const slimeSource = text("game.js").split("\n").find((line) => line.startsWith("function slime("));
const artworkSources = [text("sprites.js"), text("map.js"), text("raid.js"), slimeSource];
const art = vm.runInNewContext(artworkSources.join("\n") + `
const result = {};
const bake = (name,w,h,draw) => {
  const canvas = createCanvas(w,h);
  draw(canvas.getContext("2d"));
  result[name] = canvas.toDataURL().split(",")[1];
};
bake("adventurers", 384, 36*looks.length, ctx => {
  for(let id=0;id<looks.length;id++) for(let frame=0;frame<12;frame++) {
    const walk=frame>=4;
    ctx.drawImage(characterFrame(id,walk ? (frame-4)*105+153 : frame*330+180,walk),frame*32,id*36);
  }
});
bake("orc",40,45,ctx=>ctx.drawImage(orcFrame(200),0,0));
for(const [id,palette] of [["slime","sky"],["mine_slime","mine"],["swamp_slime","swamp"],["slime_king","sky"]]) {
  bake(id,48,48,ctx=>slime({x:24,y:29,hp:1,hitTime:-200,portrait:true},200,palette,ctx));
}
for(const id of ["goblin","hobgoblin","skeleton","skeleton_elite","skeleton_knight","gnoll"]) {
  const skeleton = id.startsWith("skeleton");
  bake(id,72,66,ctx=>RaidMap.monster(ctx,{
    x:36,y:58,hp:1,portrait:true,kind:skeleton ? "skeleton" : id,
    plateArmor:skeleton && id!=="skeleton",hitTime:-200,
  },200));
}
bake("field-trees", 288, 120, ctx => {
  for (let id=0; id<3; id++) {
    CampMap.tree(ctx,{x:48+id*96,y:103,variant:0.35,ash:id===1,swamp:id===2});
  }
});
for(const id of ["red_hood_bandit","red_hood_bandit_leader"]) {
  bake(id,32,36,ctx=>ctx.drawImage(humanMonsterFrame(id,200),0,0));
}
({result,looks:looks.map(({name,desc})=>({name,desc}))});
`, {
  createCanvas,
  Image: class { set src(_value) {} },
  WeaponData: core.WEAPONS,
  GameCore: core,
  rect(ctx,x,y,w,h,color) { ctx.fillStyle=color; ctx.fillRect(x,y,w,h); },
  document: { createElement: () => createCanvas(32,36) },
});
for (const [name, png] of Object.entries(art.result)) {
  const isMonster = Object.hasOwn(field.definitions, name);
  const file = (isMonster ? "assets/monsters/" : "assets/") + name + ".png";
  fs.writeFileSync(path.join(root, file), Buffer.from(png, "base64"));
  if (isMonster) monsters[name] = file;
}
const items = Object.fromEntries(Object.entries(core.TYPES).map(([id, item]) => {
  const { w, h, image, equippedImage, ...definition } = item;
  return [id, definition];
}));
// The equipment sheet assigns both D-grade heavy armors the same stats and sale cities.
items.plate_armor = { ...items.brigandine, name: "판금갑옷", englishName: "Plate Armor" };
if (items.nasal_helmet) {
  items.bandit_leader_spangenhelm = {
    ...items.nasal_helmet, name: "도적 두목의 스팡켄헬름", englishName: "Bandit Leader Spangenhelm", description: "도적 두목의 스팡켄헬름",
  };
  delete items.nasal_helmet;
}
const slots = [["left", "무기1"], ["head", "투구"], ["right", "무기2"], ["hands", "장갑"],
  ["body", "갑옷"], ["feet", "신발"], ["neck", "목걸이"], ["ring1", "반지1"], ["ring2", "반지2"]];
// The five utility skills generate their hotbar icons on a canvas in v318.
const utilityContext = {
  GameCore: core,
  document: { createElement: () => createCanvas(32, 32) },
};
vm.runInNewContext(text("utility-skills.js"), utilityContext);
for (const [id, skill] of Object.entries(core.ACTIVE_SKILLS)) {
  if (!skill.icon?.startsWith("data:image/png;base64,")) continue;
  const file = "assets/skills/" + id + ".png";
  fs.writeFileSync(path.join(root, file), Buffer.from(skill.icon.split(",")[1], "base64"));
  skill.icon = file;
  skill.frames = 8;
  skill.sheet = id === "wide_slash" ? "assets/skills/wide-slash-uploaded.png" : "assets/skills/" + id + "-sheet.png";
  if (id !== "wide_slash") {
    const capture = { save() {}, restore() {}, translate() {}, rotate() {},
      drawImage(sheet) { fs.writeFileSync(path.join(root, skill.sheet), sheet.toBuffer("image/png")); } };
    utilityContext.UtilitySkills.draw(capture, { id, x: 0, y: 0, duration: 1 }, 0);
  }
}
const active = Object.fromEntries(Object.entries(core.ACTIVE_SKILLS).map(([id, skill]) =>
  [id, skill.icon === "assets/items/return_scroll_v85.png" ? { ...skill, icon: "assets/skills/return_scroll.png" } : skill]));
active.dash.description = "방향키 또는 WASD를 누른 방향으로 192px 질주합니다. 처음 0.12초 동안 공격을 회피하며 장애물에 닿으면 멈춥니다.";
const monsterDefinitions = { ...field.definitions,
  gray_wolf: { ...field.definitions.gray_wolf, name: "붉은 늑대", englishName: "Red Wolf", monsterCode: "RedWolf",
    trait: field.definitions.gray_wolf.trait.replace("회색 늑대", "붉은 늑대") },
  slime_king: { ...field.definitions.slime_king, skills: ["도약 공격", "점액 발사"] },
  redmane_boar: { ...field.definitions.redmane_boar, skills: ["돌진", "올려치기", "짓밟기"], name: "흰색 갈기", englishName: "White Mane", monsterCode: "WhiteMane",
    attributes: { vit:72, end:40, str:28, agi:22, for:8, int:8, cha:8, luk:8 }, level:145, grade:"D", attackInterval:0.8,
    max:388, damage:41, defense:18, magicDefense:11, traitBonus:{hp:100, attack:34, defense:18, magicDefense:11},
    trait:"흰색 갈기 : HP +100, 공격력 +34, 방어력 +18, 마법 방어력 +11" },
  bandit_leader: { ...field.definitions.bandit_leader, skills: ["질주", "회전베기", "삼중참격"] },
  skeleton: { ...field.definitions.skeleton, defaultWeapon: "footman_sword", offhand: "kite_shield", features: "무기1 : 보병의 한손검, 무기2: 카이트 실드" },
  skeleton_elite: { ...field.definitions.skeleton_elite, helmet: "KettleHat", defaultWeapon: "footman_longsword_new", features: "무기1 : 보병 장검, 갑옷: 사슬 갑옷 착용, 투구: 케틀햇 착용" },
  hobgoblin: { ...field.definitions.hobgoblin, skills: ["질주", "반월참", "질풍난무"], defaultWeapon: "footman_longsword_new", features: "보병 장검 착용" },
};
// The NPC sheet supersedes the seven fixed v318 entries. Keep the current roster on reimport.
const dataPath = path.join(root, "data", "sylvaren.json");
const npcs = fs.existsSync(dataPath) ? JSON.parse(fs.readFileSync(dataPath, "utf8")).npcs ?? [] : [];
const dataset = {
  map, roads: roads.segments, routes: roads.paths,
  regions, looks: art.looks, items, starters: core.WEAPONS.starters,
  attributes: core.ATTRIBUTES, slots, reputation: core.REPUTATION,
  merchants: core.SHOP_LOCATIONS, monsters: monsterDefinitions, monster_art: { ...monsters,
    slime_king: "resource/Sprites/Monster/SlimeKing/1.png", hobgoblin: "resource/Sprites/Monster/Hobgoblin/1.png",
    gray_wolf: "resource/Sprites/Monster/RedWolf/1.png",
    boar: "resource/Sprites/Monster/Boar/1.png",
    redmane_boar: "resource/Sprites/Monster/WhiteMane/1.png",
    wolf: "resource/Sprites/Monster/Wolf/1.png", goblin: "resource/Sprites/Monster/Goblin/1.png", slime: "resource/Sprites/Monster/Slime/1.png" },
  drops: {}, recipes: original("craft-data.js"), npcs,
  skills: core.SKILL_DATA, active, templates,
};
fs.writeFileSync(dataPath, JSON.stringify(dataset, null, 2).replace(/ *\u00b7 */gi, ", ") + "\n");
