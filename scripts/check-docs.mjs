#!/usr/bin/env node
// Documentation health check for the superproject.
//  1. Every relative Markdown link in the root docs, docs/ and .claude/commands/ resolves to a file.
//  2. Feature IDs are consistent between the feature catalog, PROGRESS.md and the roadmap.
// Usage: node scripts/check-docs.mjs   (exit code 1 on problems)
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const problems = [];

function walk(dir, out = []) {
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry);
    if (statSync(full).isDirectory()) walk(full, out);
    else if (entry.endsWith(".md")) out.push(full);
  }
  return out;
}

function stripCode(text) {
  return text.replace(/```[\s\S]*?```/g, "").replace(/`[^`\n]*`/g, "");
}

// 1. Links
const files = [
  ...["README.md", "AGENTS.md", "CLAUDE.md"].map((f) => join(root, f)).filter(existsSync),
  ...walk(join(root, "docs")),
  ...(existsSync(join(root, ".claude/commands")) ? walk(join(root, ".claude/commands")) : []),
];
const linkPattern = /\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g;
for (const file of files) {
  const text = stripCode(readFileSync(file, "utf8"));
  for (const match of text.matchAll(linkPattern)) {
    const target = match[1];
    if (/^(https?:|mailto:|#)/.test(target)) continue;
    const path = decodeURIComponent(target.split("#")[0]);
    if (!existsSync(resolve(dirname(file), path))) {
      problems.push(`broken link in ${relative(root, file)}: ${target}`);
    }
  }
}

// 2. Feature IDs
const idPattern = /\b(?:FND|IAM|ORG|PPL|PLT|ATT|APR|LEV|OPS|BRD|HRX)-\d{2}\b/g;
const tableIds = (path) => {
  const ids = [];
  for (const line of readFileSync(join(root, path), "utf8").split("\n")) {
    const m = line.match(/^\|\s*([A-Z]{3}-\d{2})\s*\|/);
    if (m) ids.push(m[1]);
  }
  return ids;
};
const catalogPath = "docs/02-product/feature-catalog.md";
const progressPath = "docs/progress/PROGRESS.md";
const roadmapPath = "docs/roadmap/ROADMAP.md";
const catalog = tableIds(catalogPath);
const progress = tableIds(progressPath);
const roadmap = [...new Set(readFileSync(join(root, roadmapPath), "utf8").match(idPattern) ?? [])];

const dupes = (list) => list.filter((id, i) => list.indexOf(id) !== i);
for (const id of dupes(catalog)) problems.push(`duplicate ID in catalog: ${id}`);
for (const id of dupes(progress)) problems.push(`duplicate ID in PROGRESS: ${id}`);
const diff = (a, b) => a.filter((id) => !b.includes(id));
for (const id of diff(catalog, progress)) problems.push(`${id} is in the catalog but missing from PROGRESS.md`);
for (const id of diff(progress, catalog)) problems.push(`${id} is in PROGRESS.md but missing from the catalog`);
for (const id of diff(catalog, roadmap)) problems.push(`${id} is in the catalog but missing from the roadmap`);
for (const id of diff(roadmap, catalog)) problems.push(`${id} is in the roadmap but missing from the catalog`);

if (problems.length > 0) {
  console.error(`check-docs: ${problems.length} problem(s)`);
  for (const p of problems) console.error(`  - ${p}`);
  process.exit(1);
}
console.log(`check-docs: OK (${files.length} files, ${catalog.length} feature IDs)`);
