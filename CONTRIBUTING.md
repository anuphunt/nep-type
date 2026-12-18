# Contributing to NepType

NepType is an open-source Nepali typing project. Bug reports, spelling
corrections, documentation, and code contributions are welcome through
[GitHub issues and pull requests](https://github.com/anuphunt/nep-type).

For a typing issue, include the platform, Roman input, actual Nepali output,
expected output, and output mode. Use an invented example if the original text
contains private information.

Before changing behavior, read the [README](README.md) and the relevant
platform instructions under `platforms/`. Keep changes focused and describe
how you checked them. For changes to the Swift core, run `swift test`; for
platform-specific changes, run the checks documented for that platform.
Preserve original text, cursor behavior, undo/redo, and literal handling.

## Larger changes start with a spec

A spec is a short written plan that we agree on before the code. It saves you
from building something that then has to be redone. We use
[OpenSpec](https://github.com/Fission-AI/OpenSpec), which keeps specs in
`openspec/`.

| Change | Spec? |
| --- | --- |
| New feature, changed typing behavior, new data format, or work across several platforms | Yes |
| Bug fix, spelling or word correction, docs, translation, dependency update | No |

Not sure? Open an issue and ask. For a change that needs a spec:

1. **Write the spec.** Describe the problem, the behavior you want, the design
   and the tasks.
2. **Review it.** Check it against the code and fix what you find. Then open a
   pull request with only the spec, and wait for the maintainer to approve it.
3. **Write the code** and its tests, following the spec. If the plan turns out
   to be wrong, update the spec too.
4. **Review the code** against the spec until nothing is left to fix.
5. **Sync and archive** the spec in the same pull request as the code.

You can use any editor or coding agent, or none. Install the command with
`npm install -g @fission-ai/openspec@1.15.0` (Node 20 or newer) and check your
work with `openspec validate <change> --strict`. In Claude Code,
`/dev-pipeline <what you want to build>` runs all five steps; ask it to stop
after the spec review so you can open the spec pull request first.

A check on each pull request looks for a spec when more than 200 lines of app
code are added. It is on trial and only warns for now. The maintainer can add
the `no-spec-needed` label when a spec would not help.

## Third-party material and license

New dictionaries, training pairs, icons, or other third-party material must
have a documented source and explicit reuse terms. Keep their attribution
with the files and update [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
Do not assume a source repository's code license also covers its datasets.

By submitting your original contributions, you agree to make them available
under the project's [MIT license](LICENSE). Identify any third-party material
and its separate terms in the pull request.
