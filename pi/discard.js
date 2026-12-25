// discard — whether a shell command would throw away work that is in no commit.
//
// In a bench run (20261225-181840) the model ran `git checkout HEAD -- <files>` over the
// step it had just written, to see how the old code behaved, and wrote it all again,
// five times over. In a real project the lost work could be the developer's own.
//
// The tree is asked, not only the command: `git checkout -- <file>` on a file with
// nothing to lose is an ordinary command. Refused whatever the tree holds: git clean -x,
// which takes the ignored .tasks/ and .devskills/ too, and dropping a stash.
//
// Not seen: git run inside `sh -c '…'` or a container, and a plain `>` over a file.
// Used by pi/guard.js.

import { execFileSync } from "node:child_process"
import { existsSync } from "node:fs"
import { resolve } from "node:path"

const NAMES = 5 // files the reason lists

// A command line as its simple commands, each a list of words with the quotes off.
// Redirections are dropped: `2>&1` is not a word of the command.
function commands(line) {
  const out = [[]]
  const token = /\s*(?:(\|\||&&|[;|\n]|(?<![>&\d])&(?!>))|(\d*[<>]+&?\s*[^\s;|&]*|&>\s*\S+)|((?:'[^']*'|"(?:\\.|[^"\\])*"|\\.|[^\s;|&<>'"\\])+)|(.))/gsy
  for (const m of line.replace(/[ \t]+/g, " ").matchAll(token)) {
    if (m[1]) out.push([])
    else if (m[3]) out.at(-1).push(m[3].replace(/'([^']*)'|"((?:\\.|[^"\\])*)"|\\(.)/gs, (_, a, b, c) => a ?? b ?? c))
  }
  return out.filter((words) => words.length)
}

// What git status says of these paths, as [XY, path] rows; [] when it can't say.
function status(dir, untracked, paths) {
  try {
    const out = execFileSync("git", ["-C", dir, "status", "--porcelain", "-z", "--no-renames", `--untracked-files=${untracked ? "all" : "no"}`, "--", ...paths],
      { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] })
    return out.split("\0").filter(Boolean).map((row) => [row.slice(0, 2), row.slice(3)])
  } catch {
    return []
  }
}

const flag = (args, short, ...long) =>
  args.some((a) => long.includes(a) || (short && new RegExp(`^-[a-zA-Z]*[${short}]`).test(a)))

// The files one git command would lose work in. `words` starts after "git".
function lost(words, dir) {
  const args = words.slice(1)
  const split = args.indexOf("--")
  const opts = split < 0 ? args : args.slice(0, split)
  const after = split < 0 ? [] : args.slice(split + 1)
  const plain = opts.filter((a) => !a.startsWith("-"))
  // Edits in the index and in the working tree. A deleted file has nothing left to lose.
  const edited = (paths) => status(dir, false, paths).filter(([xy]) => !/^( D|D )$/.test(xy)).map(([, p]) => p)
  // Edits in the working tree only: what is staged is where the file is restored from.
  const unstaged = (paths) => status(dir, false, paths).filter(([xy]) => !" D".includes(xy[1])).map(([, p]) => p)

  switch (words[0]) {
    case "checkout": {
      if (flag(opts, "f", "--force")) return edited([])
      if (flag(opts, "bB", "--orphan", "--detach")) return []
      if (split >= 0) return after.length ? (plain.length ? edited : unstaged)(after) : []
      // Without "--" a word may be a branch or a file. The first is a branch or a commit
      // unless a file has that name; git lets a branch win, and refuses to lose work then.
      const paths = plain.filter((a) => existsSync(resolve(dir, a)))
      return paths.length ? (paths.length < plain.length ? edited : unstaged)(paths) : []
    }
    case "restore": {
      const staged = flag(opts, "S", "--staged"), tree = flag(opts, "W", "--worktree")
      const paths = [...plain, ...after]
      if ((staged && !tree) || !paths.length) return []
      return (staged || flag(opts, "s", "--source") || opts.some((a) => a.startsWith("--source=")) ? edited : unstaged)(paths)
    }
    case "reset":
      return flag(opts, "", "--hard") ? edited([]) : []
    case "switch":
      return flag(opts, "f", "--force", "--discard-changes") ? edited([]) : []
    case "clean": {
      if (!flag(opts, "f", "--force") || flag(opts, "n", "--dry-run")) return []
      return status(dir, true, [...plain, ...after]).filter(([xy]) => xy === "??").map(([, p]) => p)
    }
  }
  return []
}

// The reason to refuse a shell command that throws uncommitted work away, or null.
export function discardReason(command, cwd) {
  if (typeof command !== "string" || !/\bgit\b/.test(command)) return null
  let dir = cwd
  for (let words of commands(command)) {
    while (/^(sudo|env|time|nohup|command|exec|\w+=.*)$/s.test(words[0] ?? "")) words = words.slice(1)
    if (words[0] === "cd" && words[1] && !/[$~`]/.test(words[1])) dir = resolve(dir, words[1])
    if (words[0] !== "git") continue
    words = words.slice(1)
    let at = dir
    while (words[0]?.startsWith("-")) {
      if (words[0] === "-C" && words[1] && !/[$~`]/.test(words[1])) at = resolve(at, words[1])
      words = words.slice(/^-[cC]$/.test(words[0]) ? 2 : 1)
    }
    if (words[0] === "stash" && /^(drop|clear)$/.test(words[1] ?? "")) {
      return `git stash ${words[1]} deletes work that is in no commit. Leave the stash, and say in the report that it is there.`
    }
    if (words[0] === "clean" && flag(words, "xX") && flag(words, "f", "--force") && !flag(words, "n", "--dry-run")) {
      return "git clean -x deletes ignored files, the plan in .tasks/ and .devskills/ with them. Remove the one file you mean by name."
    }
    const files = lost(words, at)
    if (!files.length) continue
    const names = files.slice(0, NAMES).join(", ") + (files.length > NAMES ? ` and ${files.length - NAMES} more` : "")
    if (words[0] === "clean") return `this deletes files that are in no commit: ${names}. Remove one you made by its name, and leave the rest.`
    return `this throws away uncommitted work in ${names}. ` +
      "To see the committed version, git show HEAD:<file>; to undo a change, use edit. " +
      "If all of it has to go, git stash push -- <file> puts the file back and keeps the work."
  }
  return null
}
