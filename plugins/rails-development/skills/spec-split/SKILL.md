---
name: spec-split
description: Splits an oversized RSpec file into smaller files as a pure move (no example changes), and proves it with a line comparison and a before/after comparison of every example's full name. It picks the cut lines (endpoint or public method first, then large describe/context groups whose helpers stay inside them), moves the groups by script, keeps names unchanged, and reports anything outside the move to its caller. Use it when a spec file passes about 500 lines and a group would bring it back toward that, when a project rule flags a spec file's size, or when asked to split, break up or reorganize a spec file.
---

# Spec split

Past about 500 lines, a spec file gets read in slices and grepped rather than read whole. That's where misses come from: a helper defined far from its use, an example that already covers what's being added. Audits then become the safety net. Splitting fixes that, but only if the split is trustworthy. A reviewer can't read a thousand moved lines, so the split has to be a pure move, proven mechanically, with anything else kept out of it or named.

## When to split

1. One subject per file: an endpoint for a request spec, a public method or closely related set for a model spec.
2. Past about 500 lines, look for a sizable group (`describe`, `context` and the rest; see "Choosing the cuts") to break out, aiming the file toward 500. If the file has no such group, its loose examples and small groups probably need organizing. That's a regrouping, not a move (see "Report back").
3. Past about 1,000 lines, split unless the file is one cohesive group.
4. Don't split a file under about 300 lines just for size. Each file is one more place to look.

Check the project's rules first: a PR-size cap, how a cap is waived, and whether breaks or other verification steps can be replaced by this skill's checks are the project owner's calls.

## Choosing the cuts

"Group" here means any example group: `describe`, `context`, `feature`, `example_group` (including the `f`/`x` focused and skipped forms), and shared groups (`shared_examples`, `shared_examples_for`, `shared_context`). "Example" means `it`, `specify`, `example`, `scenario` or `its`, in any of those forms. Older specs use all of them.

Run `ruby <skill-dir>/scripts/outline.rb <file> [depth]`. It lists each group with its line range and size, how many examples sit directly in it, and the setup it declares (`let`, `subject`, `given`, hooks such as `before`, `around` and `background`). It also maps every helper (`def`, `let`, `subject`, `given`, shared groups) to the groups that use it.

- **Move whole groups, never single examples.** A whole group brings its own setup and teardown with it. Prefer the outermost groups that fit (the children of the file's top-level group), so the only setup left outside is the file's own.
- **Setup in an enclosing group applies to the moved group.** A `let`, `subject` or hook declared in any group around the one being moved (up to the file's top-level group) is part of what the moved examples run with. Check every enclosing group's setup in the outline before cutting. A cut with no enclosing setup is a clean move. Otherwise see "Moving the lines", step 3.
- **A shared group** (`shared_examples`, `shared_context`) used by groups headed for different files moves to the project's shared-examples location (often `spec/support/shared_examples/`) in its own commit, like a shared helper. Its users are `it_behaves_like`, `it_should_behave_like`, `include_examples` and `include_context`.
- A group's size runs from its line to its own `end`. Loose examples that follow a group aren't part of it, so don't measure from one group to the next.
- **A group whose helpers are all its own moves cleanly.** Its helpers go with it.
- **A helper used by groups headed for different files** needs a choice: inline it (one use), copy it, or share it (a support module, or a factory trait for record setup). Count its uses in each destination, and check whether any example that calls it makes only negative or absence checks (`be_empty`, `not_to include`, `have_no_css`). For a setup helper, that means the example's assertions, not the line that calls it. If you haven't checked one, break the copy and run the destination's examples before calling it safe. A copy or inlined literal that feeds such a check can go stale and still pass, so recommend sharing there. A copy whose drift would raise is cheap. Put the choice and that reasoning to the project owner before building it, even when a plan already has a blanket rule. A shared helper goes in its own commit before the move, named in the PR body. If it duplicates helpers elsewhere in the suite, follow the project's rule for repeated code.
- A use inside another helper's body counts where that helper sits, so check the outline's file-level uses by hand.
- Group small siblings into one file when each is too small to stand alone and they share a subject (two param groups → `params_spec.rb`).
- Name new files for the group (`filters_spec.rb`), in a directory named for the original file's subject (`orders/index/`), beside the original file, which keeps whatever isn't moved.

## Moving the lines

1. **Snapshot first**, on a clean tree: copy each file that will change (`git show HEAD:<path> > <scratchpad copy>`), and record the example names with `ruby <skill-dir>/scripts/example_names.rb <paths> > before.txt`.
2. **Move by script**, from the saved copy, by line range. Check each boundary in the script before writing (the range starts with the expected group line and ends with its `end`), so a shifted line number fails loudly instead of cutting mid-group. Drop each moved group together with the blank line before it.
3. **Keep every group enclosing the moved one as a wrapper in each new file**, with its own keyword (`RSpec.describe`, `RSpec.feature`, `context`…), its arguments (a described class, a string) and its metadata (e.g. `:aggregate_failures`, `type:`). Then every full name stays the same, and the moved lines stay byte-identical. Dropping a wrapper changes names and indentation. Do that later, as a regrouping.
   - **Carry the enclosing setup.** Copy every `let`, `subject`, `given` and hook the moved group inherits into its wrapper, at the same level. A copied line shows in the line comparison as a `+`, so list each one in the PR body. Copy only setup the moved group actually inherits. If several new files would need the same setup, propose a `shared_context` in its own commit instead of copying it into each.
4. **Includes only where used.** Give a new file `include ActionView::RecordIdentifier` (or similar) only if it calls the module's methods, and take it out of the original file if nothing left there uses it.
5. **Appending to an existing file:** put the moved groups after its last group and before its helper `def`s. If the existing file's top-level group already names the moved group's subject, drop the redundant wrapper and dedent. That changes names, so list it.
6. **Renames:** if one piece keeps most of the original (git pairs a rename at 50% similarity or more), `git mv` the original to that piece's path, so the diff shows a rename with deletions. If the original keeps its own path, no rename is needed.
7. **Search for the old path** in comments and docs (`grep -rn '<old file name>'`), and update each one.

## Proving it's a pure move

1. `ruby <skill-dir>/scripts/check_moves.rb <saved copies> -- <every file after>`. It prints each line whose count changed, ignoring leading whitespace. A pure move shows only wrapper lines (`require`, the top-level group, the enclosing group lines, `end`), includes, setup copied into wrappers, and blank lines. Anything else is a change to explain or undo.
2. `ruby <skill-dir>/scripts/example_names.rb <paths> > after.txt` and `diff before.txt after.txt`. A pure move has the same count and identical names. Every expected difference (a dropped wrapper) is listed in the PR body.
3. Run the changed spec files, then the linter, then the full suite twice on different seeds, keeping each run's seed.

## Regrouping loose examples

Wrapping loose examples in a new `describe`/`context` re-indents them, and `git diff --shortstat` counts every re-indented line as added, so a regroup costs about the lines it wraps; check the project's cap. Group by subject even when that reorders examples. The proof is then `check_moves.rb` (indifferent to order) plus the name comparison with each group's name removed, not `git diff -w`. Drop any wording from an example's description that its new group now says ("… for a frame request" inside `context "for a frame request"`). Where a file is still over ~500 lines after grouping, move the new groups to their own files in the same PR: it costs the same lines.

## The PR

- Usually one PR per original file; combine small splits when the owner agrees. Measure with `git diff --shortstat <base>`, and get the size waiver if the project needs one.
- The body has three sections:
  - **Where each section went:** each group and its new file, with line counts.
  - **Changes beyond moving lines:** boilerplate (wrappers, includes, a dedent, a comment's path), then anything substantive, each named so a reviewer can find it. Say "Nothing else changed" only when the two checks show it.
  - **How it's checked:** the two comparisons and the suite runs.
- If a review flags moved code, decline it in the PR's review notes, with the reason. Fix only what the split itself caused (a stale include, a misplaced group).

## Report back

The skill ends at the pure-move PR. Finish with a list for whoever invoked it, so they can decide where each item goes: a follow-up already planned, the next PR that touches that code, a tidy PR, or nowhere.

```
Split: <original> (<lines>) → <file> (<lines>), ... ; PR <link or branch>
Checks: lines <only boilerplate | list>; names <identical | N expected differences>; suites <seeds>
Beyond the move: <each non-boilerplate change, or "none">
Left for the caller:
1. <file:line> — <declined review finding or regrouping candidate> — <one-line reason>
```

Regrouping candidates include loose examples that need a group (`describe` for a subject they share, `context` for a condition), a new file still over about 500 lines with no clean group to split, and helpers duplicated across the new files.

## Pitfalls

- **Lost metadata.** A wrapper without the original group's metadata (`:aggregate_failures`, `type:`, tags) silently changes how the moved examples run.
- **Lost setup.** A moved group that inherited a `let`, `subject` or hook from an enclosing group fails without it. Worse, it can pass by accident: a `before` that signed a user in, dropped, can leave examples checking a redirect page that happens to match. The name comparison can't catch this, because names don't change. Read every enclosing group's setup in the outline. When a split copies setup, it isn't a pure move. Break each new file's copied setup once (remove a copied line), confirm its examples fail, and restore it.
- **Focused or skipped groups.** An `fdescribe` or `xcontext` moved into a new file still focuses or skips its examples. Keep it as written, and mention it in the PR body if it's surprising.
- **Rename not detected.** Below 50% similarity git shows a delete and an add, so the whole file counts as added.
- **Hidden failures.** Don't silence a command's errors with `2>/dev/null` while checking state. A refused operation then looks like a success.
