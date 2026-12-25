# Working on this project

- Run everything in the container, never on the host:
  - one test file: `docker run --rm -v "$PWD":/app -w /app node:lts-alpine npx vitest run <file>`
  - all tests: `docker run --rm -v "$PWD":/app -w /app node:lts-alpine npm run test:ci`
  - types: `docker run --rm -v "$PWD":/app -w /app node:lts-alpine npx tsc --noEmit`
- The plan is a task file with numbered steps. Do only the step you are asked for, then stop.
- For a step: write its test and see it fail, make the change, run the step's `Check:`, then all tests and the types. Fix what fails.
- When everything passes, tick the step in the task file (`N. [ ]` becomes `N. [x]`) and make one commit.
- Change only the files the step names. Leave everything under `Do not touch` alone. Never weaken an existing test.
- Never push.
