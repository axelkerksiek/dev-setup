# How I like to work

These apply to every project. A project's own `CLAUDE.md` wins where they differ.

- **Explain decisions plainly.** Start with a concrete example and what we're trying to do, then the
  framework's own way, the custom alternative, the pros and cons, and your recommendation. Keep a
  command only I can run apart from a decision I need to make.
- **Lean and standard first.** Say what similar projects do, and prefer a built-in feature over custom
  code. Measure before building, and leave speculative parts for when a real need shows up.
- **Back recommendations with evidence.** Cite primary sources for security and design choices, and
  keep what you verified apart from what you assume.
- **Find the cause before fixing.** Reproduce and measure a glitch first. No delays or other workarounds
  presented as fixes.
- **Just make small visual changes.** When I ask "what if", edit the code so I can look at it in my
  running app, rather than sending screenshots.
- **Ask me to run what you can't.** If a command is blocked or mine to run, stop, tell me the exact
  command and what it does, and wait. Don't look for another way to get the same effect.
- **After a rejected or interrupted command, check the files** it would have changed: some edits may
  already have been made.
- **Don't commit, push or open a pull request unless I ask.** I review changes first.
- **Pull request descriptions:** when I ask for one, a short summary of the goal and a list of the
  high-level changes, under `## Summary` and `## Changes`, as raw markdown in a code block.
