#!/usr/bin/env node
// The Pi config folder one bench variant runs with. Used by run.sh.
//
//   node variant.mjs <current|sampling|stock> <model-id> <checkout> <dest>
//
//   current    these skills, temperature 0
//   sampling   these skills, the publisher's sampling
//   stock      plain Pi with stock-agents.md as its instructions, temperature 0
//
// Writes models.json, settings.json and, for stock, AGENTS.md into <dest>, which
// run.sh passes to Pi as PI_CODING_AGENT_DIR, so ~/.pi/agent is only read. The
// model's window and maxTokens come from there; its sampling comes from here, so
// a row doesn't depend on what that file says. Prints the variant's lines for
// meta.env. Exits 1 when the model isn't configured, 2 on a wrong call.

import { copyFileSync, existsSync, mkdirSync, readFileSync, symlinkSync, writeFileSync } from "node:fs"
import { homedir } from "node:os"
import { dirname, join, resolve } from "node:path"
import { fileURLToPath } from "node:url"

// Reasoning is off in all three, so the variants differ in one thing at a time.
const GREEDY = { temperature: 0, reasoning_effort: "none" }
// The model card's suggestion for Ternary-Bonsai-27B. It was measured with
// thinking on; the bench keeps it off.
const SUGGESTED = { temperature: 0.7, top_p: 0.95, top_k: 20, reasoning_effort: "none" }
const VARIANTS = {
  current: { sampling: GREEDY, skills: true },
  sampling: { sampling: SUGGESTED, skills: true },
  stock: { sampling: GREEDY, skills: false },
}

const [name, modelId, checkout, dest] = process.argv.slice(2)
const variant = Object.hasOwn(VARIANTS, name ?? "") ? VARIANTS[name] : null
if (!variant || !modelId || !checkout || !dest) {
  console.error("usage: variant.mjs <current|sampling|stock> <model-id> <checkout> <dest>")
  process.exit(2)
}

const from = process.env.PI_CODING_AGENT_DIR || join(homedir(), ".pi", "agent")
const read = (file) => {
  try { return JSON.parse(readFileSync(join(from, file), "utf8")) } catch (e) {
    console.error(`can't read ${join(from, file)}: ${e.message}`)
    process.exit(1)
  }
}
const provider = read("models.json").providers?.lmstudio
const model = provider?.models?.find((m) => m.id === modelId)
if (!model) {
  console.error(`${modelId} is not under providers.lmstudio in ${join(from, "models.json")}`)
  process.exit(1)
}
const { httpIdleTimeoutMs } = read("settings.json")

mkdirSync(dest, { recursive: true })
const write = (file, data) => writeFileSync(join(dest, file), `${JSON.stringify(data, null, 2)}\n`)
const { samplingParamsByThinkingLevel: _, ...plain } = model
write("models.json", { providers: { lmstudio: { ...provider, models: [{ ...plain, samplingParams: variant.sampling }] } } })
write("settings.json", {
  packages: variant.skills ? [resolve(checkout)] : [],
  httpIdleTimeoutMs,
  defaultProvider: "lmstudio",
  defaultModel: modelId,
})
if (!variant.skills) copyFileSync(join(dirname(fileURLToPath(import.meta.url)), "stock-agents.md"), join(dest, "AGENTS.md"))
// The search tools Pi downloads on first use: the same copies for every variant.
if (existsSync(join(from, "bin")) && !existsSync(join(dest, "bin"))) symlinkSync(join(from, "bin"), join(dest, "bin"))

console.log(`variant=${name}`)
console.log(`sampling='${JSON.stringify(variant.sampling)}'`)
