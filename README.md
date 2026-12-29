# fork-an-agent-koka

**Finds out which steps of an AI agent's run mattered, without starting over each time.**

To see if a step was good, you can go back to it, make the other choice, and compare how both runs end.
The simple way starts the agent again from step 1 every time.
This project goes on from the middle, so it repeats nothing.

**Result:** 272 steps instead of 480, with the same answer for all 32 steps that it checked.

**Why Koka:** Koka is a research language from Microsoft.
A Koka function can stop and ask a question.
The program can then go on twice, with two different answers.
That is what this project needs, and the code of the agent stays simple.

**Limit:** the agent is a simple rule, not a language model.

<details>
<summary>How to run it, all numbers, and how it was tested</summary>

Fork a running agent with Koka effect handlers.
At a chosen step, take the other action from the same state, finish that run too, and credit the step with the difference.

## Result

**The fork handler ran 272 agent steps. Replay ran 480. All 32 step credits are identical.**
That is 43% fewer steps, and it matches the number computed by hand before the first run.

| | Fork handler | Replay (baseline) |
|---|---|---|
| Executed steps, 8 seeds | 272 | 480 |
| Credits equal to replay | 32 of 32 | |
| Forks that saw only their own writes | 32 of 32 | |

With the two handler lines swapped, both checks fail for 0 of 32.
The step count stays 272, so the count alone does not show this bug.

All numbers come from [`results.txt`](results.txt), which CI makes again on every push.

One seed, as a tree.
The root run takes 12 steps.
Each fork shares the steps before it and runs only the rest.

```
root   1 ── 2 ── 3 ── 4 ── 5 ── 6 ── 7 ── 8 ── 9 ── 10 ── 11 ── 12
                 │              │              │               │
forks            10 steps       7 steps        4 steps         1 step
```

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

## Why Koka

An effect handler gets the rest of the program as a function, `resume`.
Koka lets a handler call it twice.
So the agent stays a plain loop:

```koka
fun run-agent() : <agent,world,tick> int
  for(1, last-step) fn(step)
    val a = choose(step, look())
    tick()
    act(step, a)
  look()
```

The fork handler calls `resume(a)`, then `resume(!a)`.
Isolation comes from the order of two lines:

```koka
  with fork-credit(seed)
  with sandbox(seed)     // inside: each resumption gets its own sandbox state
  agent()
```

If you swap them, all forks share one world.

## Where Koka does not help

Python can save the same steps if you copy the state yourself.
[`replay.py`](replay.py) does that.
The price is that the loop must take its whole state as arguments, so that a fork can start in the middle.
`os.fork` on Unix copies the whole process and needs no rewrite either.
This repository does not test `os.fork`.

A handler can only copy state that lives inside the program.
It cannot undo a file write, a database change or an API call.
That is the hard part, and the paper solves it with a copy-on-write filesystem.

Memory and time costs of the fork handler: not measured.

## The paper and this repository

The paper is Shepherd, [arXiv 2605.10913](https://arxiv.org/abs/2605.10913) (version 4).
Table 17 reports 37.1% for Tree-GRPO without a guiding model and 34.2% for plain GRPO, on Qwen3.5-35B-A3B.
The difference is 2.9 points.
The table has no value for the second model, Nemotron-3.

| Item | Paper | Ours | Gap |
|---|---|---|---|
| Agent | Language model on terminal tasks | Seeded rule that picks one of two actions | No model |
| World | Sandbox with files and processes | Two integers in a handler | No real side effects |
| Fork point | One turn per run, 4 new branches from it | 4 fixed steps per run, 1 other action at each | We credit single actions, not a turn's siblings |
| Credit | Branch reward minus the group mean | Reward taken minus reward of the other action | Two branches only |
| Randomness | Fresh model samples | Same draw per seed and step in every branch | One sample per action |
| Cost measure | Fork and revert time, disk, cache hits | Executed agent steps | No time or memory |
| Training | GRPO, 200 training steps | None | We do not show that the credit helps learning |

## Run it

```sh
KOKA=/path/to/koka ./run.sh   # Koka 3.2.9, a C compiler, python3
```

The script writes `results.txt`.
It also swaps the two handler lines in a copy of the program and fails unless the checks catch that.
CI runs the script and fails if `results.txt` differs from the committed file.

## Limits

- The agent is a seeded rule, not a language model.
- The world is two integers. No file, process or network call is forked.
- Each credit compares one run with one other run, under the same random draws. It is one sample, not an expected value.
- We did not test how many forks a credit needs before its sign is reliable. [how-many-forks](https://github.com/danielpuri1901/how-many-forks) measures that on a small Snake game: with 4 forks per side the sign was right for 65% of the decisive moves, and with 64 for 86%.
- The saving depends on where the forks are. Later forks save more.

## Credits

- [Shepherd](https://arxiv.org/abs/2605.10913) forks a running agent together with its environment in Python. It covers real filesystems. We only cover program state.
- The [Koka book](https://koka-lang.github.io/koka/doc/book.html) shows that resuming twice restores `var` state, and that handler order decides if state is shared.
- Dal Lago, Gavazzo and Ghyselen write [reinforcement learning as effect handlers](https://arxiv.org/abs/2203.15426) in Eff. Their subject is the learning algorithm, not the cost of a fork.
- The [effectful beam search example](https://basisresearch.github.io/effectful/beam_search_example.html) searches over choices in Python by rerunning the program from the start. That is our baseline.
- [Pangolin](https://shangyit.me/_assets/files/lmpl2025-paper11.pdf) uses handlers and continuations to explore several language model outputs.
- [handl](https://github.com/ChrisJDiMarco/handl) runs Python generator agents under swappable handlers, with fork and replay.

</details>
