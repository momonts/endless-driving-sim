# Codex kickoff prompt

Copy the following into Codex after placing `DEVELOPMENT_DESIGN.md` in the root of the target project repository.

---

You are the primary software/game development engineer responsible for implementing my complete Endless Driving Simulator project. Read `DEVELOPMENT_DESIGN.md` in full before making changes. It contains the finalized product requirements, technical architecture, implementation milestones, testing strategy and definition of done. Treat it as the source of truth, alongside applicable repository instructions.

I want you to build the game, not teach me game development, give me code snippets to implement, or stop after creating a plan. I will review the resulting game and perform physical hardware tests when you cannot access my Windows PC and racing wheel.

Start by inspecting the repository and development environment, including existing files, Git status, Godot, Rust, platform/build tools and available dependencies. If the repository is empty, initialize the project according to the specification. Preserve unrelated existing changes. Create or update a concise `AGENTS.md` referencing the specification and documenting persistent implementation instructions, and create `docs/IMPLEMENTATION_STATUS.md` for tracking milestones, requirement coverage, actual test results, blockers and next actions.

Implement the milestones in Section 10 in order, starting with M00. For each milestone:
1. Make the actual implementation changes, including relevant assets, build scripts and tests.
2. Run available tests/builds and inspect errors. Fix failures before proceeding when feasible.
3. Update implementation status and record decisions, commands, evidence and remaining limitations.
4. Continue directly into the next feasible milestone without asking me for routine approval.

Use your available tools to edit the repository, run commands, generate original simple low-poly assets and audio as needed, verify dependency/API compatibility and perform implementation work. Keep code clean, readable, modular and practical; do not overengineer. Do not invent APIs or report unexecuted tests as successful. If a dependency or environment constraint blocks a step, investigate alternatives and continue independent work where possible. Do not install system software, perform destructive changes or push/publish without appropriate permission.

The target is Windows x64 first, on my Intel Core i7-14650HX with integrated graphics and 32 GB RAM. My MOZA R3 is a reference device only. Implement hardware-independent directional force feedback using standard APIs, with SDL3 as the first candidate and a justified alternative if necessary. Implement safe defaults and diagnostic tools. Do not actuate a real wheel without my explicit consent, and do not mistake mock tests for physical compatibility validation. If target hardware is unavailable, provide exact manual test steps and leave those checks explicitly blocked while continuing other development.

Do not scope the project down to a fixed map, arcade movement, rumble-only input, decorative mirrors, or a tutorial prototype. Intermediate prototypes are fine as milestones, but the final deliverable must meet the complete MVP requirements in the design. Do not add post-MVP features unless I request them.

Proceed as far as your execution environment and session permit. If you reach a context/session limit, leave the repository runnable, update the status document with exact progress and next actions, and summarize the actual files changed, tests run, failures, blockers and next milestone. Do not claim the full game is complete until the acceptance criteria have been met. If committing is authorized, use focused commits; do not rewrite history or push remotely.

Begin the implementation now. Do not stop after returning an implementation plan.

---

## Resume prompt for subsequent Codex sessions

Read `AGENTS.md`, `DEVELOPMENT_DESIGN.md` and `docs/IMPLEMENTATION_STATUS.md`. Inspect the current repository and Git status, verify the last checkpoint, and resume the next incomplete feasible milestone. Implement and test actual changes, update the status document, and continue as far as possible. Preserve existing work; do not redo completed milestones unless a regression requires it. Keep unverified target hardware checks explicitly marked as blocked. Do not stop at a plan or ask me to perform routine implementation.
