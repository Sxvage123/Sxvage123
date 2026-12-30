# 00: Rules for every prompt

Read this and `docs/DESIGN.md` before each prompt. Do **one prompt at a time**.

**Never break**
- Player avatars stay exactly as they joined. No scaling, recoloring, clothing, ragdoll, animation changes, welds, attachments or anything parented to a character. Only `Humanoid.WalkSpeed` and `Character:PivotTo()`. R6 and R15 both work.
- Every visible 3D object is made in Blender by a script in `art/`. No Toolbox models.
- The server decides everything. Clients only ask.
- Every tunable number lives in `src/shared/Config`.

**How to finish a prompt**
1. Build only what this prompt asks for.
2. Write tests that would fail if it were broken. Run all tests, not just the new ones.
3. For anything visual, render it and *look at the picture*. Fix what looks wrong and render again.
4. Re-read the work as a harsh reviewer. List the three weakest things and fix them.
5. Update `PROGRESS.md` honestly: done, tested how, not tested, known problems.
6. Commit and push.
7. Queue the next prompt.

**Honesty:** Roblox Studio is not available on this machine. Passing tests here is not the same as playing it. Say so wherever it matters.
