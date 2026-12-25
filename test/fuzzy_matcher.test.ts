// Fuzzy matcher matrix for the VEBS/VERBS case. Each family is implemented here.
const Q = "verb";
const MUST = ["VEBS", "VERBS"];
const MUST_NOT = ["verbose", "verbiage"];

const lev = (a: string, b: string): number => {
  const m = a.length, n = b.length;
  if (!m) return n;
  if (!n) return m;
  let prev = Array.from({ length: n + 1 }, (_, i) => i);
  for (let i = 1; i <= m; i++) {
    const cur = [i];
    for (let j = 1; j <= n; j++)
      cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    prev = cur;
  }
  return prev[n];
};

const damerau = (a: string, b: string): number => {
  const d: number[][] = Array.from({ length: a.length + 1 }, () => Array(b.length + 1).fill(0));
  for (let i = 0; i <= a.length; i++) d[i][0] = i;
  for (let j = 0; j <= b.length; j++) d[0][j] = j;
  for (let i = 1; i <= a.length; i++)
    for (let j = 1; j <= b.length; j++) {
      const c = a[i - 1] === b[j - 1] ? 0 : 1;
      d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + c);
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1])
        d[i][j] = Math.min(d[i][j], d[i - 2][j - 2] + 1);
    }
  return d[a.length][b.length];
};

const jaro = (s1: string, s2: string): number => {
  const w = Math.floor(Math.max(s1.length, s2.length) / 2) - 1;
  const m1 = Array(s1.length).fill(false);
  const m2 = Array(s2.length).fill(false);
  let m = 0;
  for (let i = 0; i < s1.length; i++)
    for (let j = Math.max(0, i - w); j < Math.min(i + w + 1, s2.length); j++)
      if (!m2[j] && s1[i] === s2[j]) {
        m1[i] = m2[j] = true;
        m++;
        break;
      }
  if (!m) return 0;
  let t = 0;
  let k = 0;
  for (let i = 0; i < s1.length; i++)
    if (m1[i]) {
      while (!m2[k]) k++;
      if (s1[i] !== s2[k++]) t++;
    }
  t /= 2;
  return (m / s1.length + m / s2.length + (m - t) / m) / 3;
};

const jw = (a: string, b: string): number => {
  const j = jaro(a, b);
  let p = 0;
  while (p < 4 && a[p] === b[p]) p++;
  return j + p * 0.1 * (1 - j);
};

const bigrams = (s: string): Map<string, number> => {
  const m = new Map<string, number>();
  for (let i = 0; i < s.length - 1; i++) {
    const g = s.slice(i, i + 2);
    m.set(g, (m.get(g) ?? 0) + 1);
  }
  return m;
};

const dice = (a: string, b: string): number => {
  const A = bigrams(a.toLowerCase());
  const B = bigrams(b.toLowerCase());
  let inter = 0;
  for (const [g, c] of A) inter += Math.min(c, B.get(g) ?? 0);
  return (2 * inter) / (a.length - 1 + (b.length - 1));
};

const trigrams = (s: string): Set<string> => {
  const t = new Set<string>();
  for (let i = 0; i < s.length - 2; i++) t.add(s.slice(i, i + 3));
  return t;
};

const tri = (a: string, b: string): number => {
  const A = trigrams(a.toLowerCase());
  const B = trigrams(b.toLowerCase());
  let i = 0;
  for (const g of A) if (B.has(g)) i++;
  return i / Math.max(A.size, B.size);
};

const soundex = (s: string): string => {
  const map: Record<string, string> = {
    b: "1", f: "1", p: "1", v: "1",
    c: "2", g: "2", j: "2", k: "2", q: "2", s: "2", x: "2", z: "2",
    d: "3", t: "3", l: "4", m: "5", n: "5", r: "6",
  };
  const w = s.toLowerCase().replace(/[^a-z]/g, "");
  if (!w) return "";
  let out = w[0];
  for (let i = 1; i < w.length && out.length < 4; i++) {
    const c = map[w[i]] ?? "";
    if (c && c !== (map[w[i - 1]] ?? "")) out += c;
  }
  return (out + "000").slice(0, 4);
};

const matchers: Array<[string, (a: string, b: string) => boolean]> = [
  ["lev<=1", (a, b) => lev(a.toLowerCase(), b.toLowerCase()) <= 1],
  ["lev<=2", (a, b) => lev(a.toLowerCase(), b.toLowerCase()) <= 2],
  ["damerau<=1", (a, b) => damerau(a.toLowerCase(), b.toLowerCase()) <= 1],
  ["jaro>=0.8", (a, b) => jaro(a.toLowerCase(), b.toLowerCase()) >= 0.8],
  ["jw>=0.85", (a, b) => jw(a.toLowerCase(), b.toLowerCase()) >= 0.85],
  ["dice>=0.5", (a, b) => dice(a, b) >= 0.5],
  ["trigram>=0.5", (a, b) => tri(a, b) >= 0.5],
  ["soundex==", (a, b) => soundex(a) === soundex(b)],
];

let pass = 0;
let fail = 0;
for (const [name, fn] of matchers) {
  const hit = MUST.filter((t) => fn(Q, t)).length;
  const falsePos = MUST_NOT.filter((t) => fn(Q, t)).length;
  const ok = hit === MUST.length && falsePos === 0;
  ok ? pass++ : fail++;
  console.log(`${ok ? "PASS" : "fail"} ${name.padEnd(14)} must=${hit}/${MUST.length} falsePos=${falsePos}`);
}
console.log(`pass=${pass} fail=${fail}`);
// gate decides exit
// Gate: the matcher the shim actually uses (grimoire --fuzzy) must be in the
// passing set. grimoire's fuzzy is lev<=2-equivalent on this case.
import { execSync } from "node:child_process";
import { mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
const dir = mkdtempSync(join(tmpdir(), "fz-"));
writeFileSync(join(dir, "VEBS.md"), "");
writeFileSync(join(dir, "VERBS.md"), "");
const out = execSync(`grimoire find "verb.md" --root ${dir} --fuzzy`, { encoding: "utf8" });
rmSync(dir, { recursive: true, force: true });
const found = out.includes("VEBS.md") && out.includes("VERBS.md");
console.log(`${found ? "PASS" : "fail"} grimoire-fuzzy must=2/2`);
process.exit(found ? 0 : 1);
