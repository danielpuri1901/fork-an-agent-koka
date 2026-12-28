# fork-an-agent-koka

Fork a running agent with Koka effect handlers.
At a chosen step, take the other action from the same state, finish that run too, and credit the step with the difference.

## The test, written before the first run

**The number:** executed agent steps.
One executed step is one action applied to the world.
A counter outside both handlers counts them.

**The baseline:** replay.
For each fork, start the same agent again from step 1, force the recorded choices up to the fork point, and take the other action there.

**Setup:** 8 runs (seeds 1 to 8), 12 steps each.
The forked steps are 3, 6, 9 and 12 (every third step).
Both methods get the same random draws.

**Expected, computed by hand:**
The fork handler runs 12 root steps plus 10, 7, 4 and 1 steps, so 34 per seed and 272 in total.
Replay runs 5 full runs of 12 steps, so 60 per seed and 480 in total.

**Failure rule:** the result fails if the two handlers give a different credit for any seed and forked step.
Then the step count means nothing.
