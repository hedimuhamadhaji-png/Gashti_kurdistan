// Import real content from the web game into Flutter JSON assets.
// Run: bun tools/import_web_data.ts
import { QUIZ } from "../../ts-spaces/kurdish-puzzle-1000/client/src/quiz.ts";
import { HISTORY } from "../../ts-spaces/kurdish-puzzle-1000/client/src/history.ts";
import {
  ALL_PICTURES,
  CHAPTERS,
  levelDef,
} from "../../ts-spaces/kurdish-puzzle-1000/client/src/data.ts";
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename } from "node:path";

const out = new URL("../assets/data/", import.meta.url).pathname;
const picOut = new URL("../assets/pictures/", import.meta.url).pathname;
mkdirSync(out, { recursive: true });
mkdirSync(picOut, { recursive: true });

const pictures = ALL_PICTURES.map((p, i) => {
  const file = basename(p.src as unknown as string);
  copyFileSync(p.src as unknown as string, picOut + file);
  return { index: i, file, name: p.name, info: p.info, premium: i >= 20 };
});
// Extra history images
for (const extra of ["games-traditional.webp", "kurdistan-map-clean.webp"]) {
  try {
    copyFileSync(
      new URL(
        `../../ts-spaces/kurdish-puzzle-1000/client/src/assets/${extra}`,
        import.meta.url,
      ).pathname,
      picOut + extra,
    );
  } catch {}
}

const levels = [];
for (let level = 1; level <= 1040; level++) {
  const grids: Record<string, number> = {};
  for (const diff of ["easy", "medium", "hard"] as const) {
    grids[diff] = levelDef(level, diff).grid;
  }
  const def = levelDef(level);
  levels.push({
    level,
    chapter: level <= 1000 ? Math.floor((level - 1) / 100) : 10,
    picture: ALL_PICTURES.indexOf(def.picture),
    grids,
    premium: def.premium,
  });
}

const history = HISTORY.map((h) => ({
  ...h,
  img: h.img ? basename(h.img as unknown as string) : undefined,
}));

// Album cards (266) from the recorded-voice scripts file.
const cardText = readFileSync(
  new URL(
    "../../your_files/geshti-kurdistan-card-scripts.txt",
    import.meta.url,
  ).pathname,
  "utf8",
);
const album: unknown[] = [];
const re = /\[(PIC|PLACE)-(\d+) ([^\]]+)\]\n([^\n]+)/g;
let m: RegExpExecArray | null;
while ((m = re.exec(cardText))) {
  album.push({
    id: `${m[1].toLowerCase()}${m[2]}`,
    kind: m[1] === "PIC" ? "picture" : "place",
    name: m[3],
    text: m[4],
    order: album.length + 1,
  });
}

writeFileSync(out + "pictures.json", JSON.stringify(pictures));
writeFileSync(
  out + "levels.json",
  JSON.stringify({ chapters: CHAPTERS, levels }),
);
writeFileSync(out + "quiz.json", JSON.stringify(QUIZ));
writeFileSync(out + "history.json", JSON.stringify(history));
writeFileSync(out + "album.json", JSON.stringify(album));
console.log(
  `pictures=${pictures.length} levels=${levels.length} quiz=${QUIZ.length} history=${history.length} album=${album.length}`,
);
