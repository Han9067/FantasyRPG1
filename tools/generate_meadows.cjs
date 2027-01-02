// Run with node tools/generate_meadows.cjs to rebuild the fixed, editable layouts.
// All coordinates are in source pixels (2 world pixels). Each digit in a row
// selects one of the ten grass tiles. Patches and the trail use atlas cells 10–15.
const fs = require('node:fs')
const regions = require('../data/sylvaren.json').regions
// city: trail half-width, sun, shade, oat patches, flower patches, clusters, bushes, berries, mushrooms, favorite tile
const profiles = {
  1:  [14, 38, 32, 22, 25, 12, 18, 11, 11, 5], // 카엘그라드
  2:  [13, 60, 21, 43, 14,  9, 15,  9,  7, 6], // 아르벨
  3:  [12, 28, 43, 12, 24, 10, 24, 22, 10, 8], // 힐렌우드
  4:  [16, 42, 24, 24, 17, 15, 14,  8,  8, 9], // 티론
  5:  [11, 47, 36, 30, 39, 11, 18, 14, 11, 7], // 브리엔
  6:  [11, 17, 68,  9, 19, 10, 25,  9, 24, 3], // 리메른
  7:  [12, 38, 27, 15, 28, 20, 12,  8,  9, 4], // 세인버리
  9:  [12, 25, 41, 13, 30, 12, 15, 12, 12, 8], // 루데리아
  11: [15, 42, 27, 19, 17, 19, 13,  9,  7, 4], // 발렌슈타인
}

function makeFloor(floor, city, index) {
  const seed = 31277 + city * 127 + index
  let state = seed
  const rand = () => (state = (Math.imul(state, 1664525) + 1013904223) >>> 0) / 4294967296
  const pick = n => Math.floor(rand() * n)
  const [w, h] = [floor.width / 2, floor.height / 2]
  const [width, sun, shade, oats, flowers, clusters, bushes, berries, mushrooms, favorite] = profiles[city]
  const count = n => Math.round(n * (index ? 0.45 : 1))
  const weights = [42, 26, 10, 5, 4, 3, 3, 2, 2, 3]
  weights[favorite] += city === 1 ? 1 : 5
  const pool = weights.flatMap((n, i) => Array(n).fill(i))
  const rows = Array.from({ length: Math.ceil(h / 32) }, () =>
    Array.from({ length: Math.ceil(w / 32) }, () => pool[pick(pool.length)]).join(''))

  // The path joins the midpoints of the gates. Let it fade before the boss.
  const phase = rand() * Math.PI * 2
  const trail = Array.from({ length: Math.ceil(w / 32) + 1 }, (_, i) => {
    const t = Math.min(i * 32 / w, 1)
    return Math.round(h / 2 + Math.sin(t * Math.PI) *
      (Math.sin(t * Math.PI * 2 + phase) * 87 + Math.sin(t * Math.PI * 5 + city) * 33))
  })
  const trailAt = x => {
    const i = Math.floor(x / 32)
    return trail[i] + (trail[i + 1] - trail[i]) * (x % 32) / 32
  }
  const spots = floor.monsters.map(m => [m.x / 2, m.y / 2])
  const sites = []
  // Seed the same clusters before placing foliage. Their centres are empty
  // spacing guides, so removing a landmark does not reshuffle the existing map.
  for (const [kind, amount] of Object.entries({ Cluster: clusters, Bush: bushes, BerryBush: berries, Mushrooms: mushrooms })) {
    const center = kind === 'Cluster'
    for (let i = 0; i < count(amount); i++) {
      let placed = false
      for (let a = 0; a < 300; a++) {
        let x = 45 + pick(w - 90), y = 35 + pick(h - 70)
        if (!center && a < 4 && rand() < 0.60) {
          const [, px, py] = sites[pick(sites.length)]
          const angle = rand() * Math.PI * 2
          const distance = 34 + pick(11)
          x = px + Math.round(Math.cos(angle) * distance)
          y = py + Math.round(Math.sin(angle) * distance)
        }
        if (x < 42 || x > w - 42 || y < 34 || y > h - 34) continue
        if (Math.abs(y - trailAt(x)) < width + 39) continue
        if (Math.hypot(Math.min(x, w - x) - 72, y - h / 2) < 99) continue
        if (Math.hypot(x - w / 2, y - h / 2) < (index ? 244 : 103)) continue
        if (spots.some(([sx, sy]) => Math.hypot(sx - x, sy - y) < (center ? 65 : 38))) continue
        if (sites.some(([, px, py]) => Math.hypot(x - px, y - py) < (center ? 100 : 31))) continue
        // Limit a thicket to three neighbours, so it doesn't look like a hedge.
        if (sites.filter(([, px, py]) => Math.hypot(x - px, y - py) < 76).length >= 3) continue
        sites.push([kind, x, y, !!pick(2)])
        placed = true
        break
      }
      if (!placed) throw Error('No room for ' + kind + ' in ' + city)
    }
  }
  const patches = []
  for (const [tile, amount] of [[10, sun], [11, shade], [12, oats], [13, flowers]]) {
    for (let i = 0; i < count(amount); i++) {
      patches.push([tile, pick(w), pick(h), 1 + pick(3)])
    }
  }
  return { seed, rows, width, trail, patches, props: sites.filter(([kind]) => kind !== 'Cluster').sort((a, b) => a[2] - b[2]) }
}

const layouts = {}
for (const r of regions) {
  if (r.terrain !== 'grassland' || r.id === 'madris_grassland') continue
  layouts[r.id] = r.floors.map((floor, i) => makeFloor(floor, r.city, i))
}
fs.writeFileSync('data/meadows.json', JSON.stringify(layouts, null, 2)
  .replace(/\[\s+((?:"\w+",\s+)?\d+,\s+\d+,\s+(?:\d+,\s+\d+|true|false))\s+\]/g,
    (_, row) => '[' + row.replace(/\s+/g, ' ') + ']') + '\n')
