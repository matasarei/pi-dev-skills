#!/usr/bin/env bash
# pi/expand.js's run() against an injection that outlives its timeout — run it
# from anywhere:
#
#   bash evals/pi/expand.sh
#
# A timed-out injection is killed, and run() must return then, with the
# timeout noted, even when the command left a process in the background
# holding its output open. Otherwise the command hangs Pi until that process
# exits.
#
# The text the model reads names this checkout's lib/ as an absolute path:
# shown $DEV_SKILLS_LIB, the model sometimes filled in a home of its own and
# ran whatever copy find turned up. withLibPath() is checked on each form, and
# a skill expanded with the variable unset still runs its injections here.
#
# What was typed after the command is data. It used to be pasted into the bash
# line, so "don't" broke it and $(...) ran. "$ARGUMENTS" is the text whole, as
# one word; $ARGUMENTS is its words, a quoted path being one. The /dev-plan and
# /dev-fix blocks are expanded too, so a skill that asks for the wrong form fails.
# Needs node.
#
# Exits 0 when all of that holds, 1 otherwise.

set -u

root="$(cd "$(dirname "$0")/../.." && pwd)"
command -v node >/dev/null 2>&1 || { printf 'expand: node is required to load the expander — not installed\n' >&2; exit 1; }

fails=0
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT INT TERM

cat > "$work/run.mjs" <<'JS'
const { run } = await import(process.argv[2])
const started = Date.now()
const out = await Promise.race([
  run("echo before; sleep 20 & sleep 20", { cwd: process.cwd(), env: {}, timeoutMs: 300 }),
  new Promise((done) => setTimeout(() => done(null), 5000)),
])
const fails = []
if (out === null) fails.push("run() was still waiting 5 s after a 0.3 s timeout")
else {
  if (!out.includes("before")) fails.push(`the output before the timeout was lost: ${JSON.stringify(out)}`)
  if (!out.includes("(timed out after")) fails.push(`the timeout is not noted: ${JSON.stringify(out)}`)
}
for (const f of fails) console.log(`FAIL  ${f}`)
console.log(fails.length ? "" : `expand: a timed-out injection returns (${Date.now() - started} ms)`)
process.exit(fails.length ? 1 : 0)
JS

node "$work/run.mjs" "$root/pi/expand.js" || fails=1

cat > "$work/lib.mjs" <<'JS'
const [libPath, expandPath, lib] = process.argv.slice(2)
const fails = []
let mod = {}
try { mod = await import(libPath) } catch (e) { fails.push(`pi/lib-path.js does not load: ${e.message}`) }
const { LIB, withLibPath } = mod
if (LIB !== lib) fails.push(`LIB is ${LIB}, want ${lib}`)
if (typeof withLibPath === "function") {
  for (const [text, want] of [
    ["bash $DEV_SKILLS_LIB/tick.sh x", "bash /a/lib/tick.sh x"],
    ["bash ${DEV_SKILLS_LIB}/test.sh", "bash /a/lib/test.sh"],
    ["bash ${DEV_SKILLS_LIB:-$HOME/old/dev-lib}/lint.sh", "bash /a/lib/lint.sh"],
    ["`$DEV_SKILLS_LIB/a.sh` and `$DEV_SKILLS_LIB/b.sh`", "`/a/lib/a.sh` and `/a/lib/b.sh`"],
    ["$DEV_SKILLS_LIBRARY stays", "$DEV_SKILLS_LIBRARY stays"],
    ["no variable here", "no variable here"],
  ]) {
    const got = withLibPath(text, "/a/lib")
    if (got !== want) fails.push(`withLibPath(${JSON.stringify(text)}) is ${JSON.stringify(got)}, want ${JSON.stringify(want)}`)
  }
  const spaced = withLibPath("bash $DEV_SKILLS_LIB/tick.sh", "/my dir/lib")
  if (spaced !== "bash '/my dir/lib'/tick.sh") fails.push(`a path with a space is not quoted: ${spaced}`)
  if (withLibPath("bash $DEV_SKILLS_LIB/x.sh") !== `bash ${lib}/x.sh`) fails.push("withLibPath() without a lib does not use LIB")
} else fails.push("pi/lib-path.js exports no withLibPath")

// A skill expanded with DEV_SKILLS_LIB unset: the prose names LIB, and the
// injection still runs a script from it.
delete process.env.DEV_SKILLS_LIB
const { expandSkill } = await import(expandPath)
const skill = "---\ndescription: x\n---\nTick: `bash $DEV_SKILLS_LIB/tick.sh <file> <n>`\n!`test -f $DEV_SKILLS_LIB/tick.sh && echo LIB-FOUND || echo LIB-MISSING`\n"
const block = await expandSkill(skill, { cwd: process.cwd() })
if (!block.includes(`bash ${lib}/tick.sh <file> <n>`)) fails.push(`the prose does not name ${lib}: ${block}`)
if (!block.includes("LIB-FOUND")) fails.push(`with the variable unset, the injection found no lib: ${block}`)
if (block.includes("DEV_SKILLS_LIB")) fails.push(`the variable reached the block: ${block}`)
for (const f of fails) console.log(`FAIL  ${f}`)
if (!fails.length) console.log("expand: the block names this checkout's lib/, with the variable set or not")
process.exit(fails.length ? 1 : 0)
JS

node "$work/lib.mjs" "$root/pi/lib-path.js" "$root/pi/expand.js" "$root/lib" || fails=1

cat > "$work/args.mjs" <<'JS'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs"
import { join } from "node:path"
const [expandPath, root, work] = process.argv.slice(2)
const { expandSkill } = await import(expandPath)
const fails = []
const cwd = join(work, "project")
mkdirSync(join(cwd, "my plans"), { recursive: true })
const ran = join(cwd, "RAN")

// Each argument the injection's command received, one JSON string a line.
const show = join(work, "show.mjs")
writeFileSync(show, "for (const a of process.argv.slice(2)) console.log(JSON.stringify(a))\n")
const received = async (form, args) => {
  const out = await expandSkill(`!\`node "$SHOW" ${form} 2>&1\``, { args, cwd, env: { SHOW: show, HOME: "/home/me" } })
  try { return out.split("\n").filter(Boolean).map((l) => JSON.parse(l)) } catch { return `not run: ${out}` }
}
const check = async (form, args, want) => {
  const got = await received(form, args)
  if (JSON.stringify(got) !== JSON.stringify(want)) fails.push(`${form} given ${JSON.stringify(args)}: got ${JSON.stringify(got)}, want ${JSON.stringify(want)}`)
}

const prose = [
  "don't drop the header",
  "rename `touch RAN` in the docs",
  "print $(touch RAN) as typed",
  "one; touch RAN",
  "one\ntouch RAN\n  - indented",
  "a & b | c > RAN",
  "keep $HOME and * and $& and \\ as typed",
  'say "hi" twice',
]
for (const text of prose) await check('"$ARGUMENTS"', text, [text])
await check('"$ARGUMENTS"', "", [""])

await check("$ARGUMENTS", "", [])
await check("$ARGUMENTS", ".tasks/plan.md --step 2", [".tasks/plan.md", "--step", "2"])
await check("$ARGUMENTS", '"my plans/plan.md" --step 2', ["my plans/plan.md", "--step", "2"])
await check("$ARGUMENTS", "'my plans/plan.md' 2", ["my plans/plan.md", "2"])
await check("$ARGUMENTS", "my\\ plans/plan.md 2", ["my plans/plan.md", "2"])
await check("$ARGUMENTS", "~/plan.md 2", ["/home/me/plan.md", "2"])
await check("$ARGUMENTS", "don't stop", ["don't", "stop"])
await check("$ARGUMENTS", "a\n$(touch RAN);b `touch RAN`", ["a", "$(touch", "RAN);b", "`touch", "RAN`"])
if (existsSync(ran)) fails.push("typed text was executed: RAN exists")

// The skills themselves: a brief reaches the block as typed.
writeFileSync(join(cwd, "my plans", "brief.md"), "# A brief\n\nBuild the thing.\n")
for (const name of ["dev-plan", "dev-plan-manual", "dev-fix"]) {
  const skill = readFileSync(join(root, "skills", name, "SKILL.md"), "utf8")
  const text = "don't lose `code`, $(touch RAN); or this:\n\n    indented line\nlast"
  const block = await expandSkill(skill, { args: text, cwd, env: { DEV_SKILLS_LIB: join(root, "lib") }, offline: true })
  if (!block.includes(`TEXT\n${text}`)) fails.push(`${name}: the brief did not arrive as typed`)
  if (/syntax error|unexpected EOF|command not found/.test(block)) fails.push(`${name}: bash read the brief as code`)
  for (const typed of ['"my plans/brief.md"', "my\\ plans/brief.md"]) {
    const filed = await expandSkill(skill, { args: typed, cwd, env: { DEV_SKILLS_LIB: join(root, "lib") }, offline: true })
    if (!filed.includes("FILE my plans/brief.md\n# A brief")) fails.push(`${name}: ${typed} was not read as a file`)
  }
}
if (existsSync(ran)) fails.push("a skill executed typed text: RAN exists")

for (const f of fails) console.log(`FAIL  ${f}`)
if (!fails.length) console.log("expand: typed arguments reach the scripts as data, whole or as words")
process.exit(fails.length ? 1 : 0)
JS

node "$work/args.mjs" "$root/pi/expand.js" "$root" "$work" || fails=1
exit "$fails"
