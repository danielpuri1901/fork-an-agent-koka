"""The same saving in Python with an explicit state copy (standard library only).

The cost: the agent loop is no longer a plain loop. It takes its whole state
(first step, score) as arguments, so that a fork can start in the middle.
"""


def draw(seed, step, stream):
    m = 2147483647
    x = (seed * 1000003 + step * 8191 + stream * 127) % m
    for _ in range(3):
        x = (x**5 + 1013) % m
    return x


def policy(seed, step, score):
    return draw(seed, step, 0) % 100 < (70 if score < 3 * step else 35)


def act(seed, step, score, a):
    return score + (draw(seed, step, 1) % 11 - 2 if a else 3)


def run_from(seed, first, score):
    steps, credits = 0, []
    for step in range(first, 13):
        a = policy(seed, step, score)
        other = None
        if first == 1 and step % 3 == 0:  # only the root run forks
            # The state is one int, so "copy" is free here. A real world needs a deep copy.
            reward2, _, n = run_from(seed, step + 1, act(seed, step, score, not a))
            other, steps = reward2, steps + n + 1
        score = act(seed, step, score, a)
        steps += 1
        if other is not None:
            credits.append((step, other))
    return score, [(k, score - r) for k, r in credits], steps


for seed in range(1, 9):
    reward, credits, steps = run_from(seed, 1, 0)
    text = " ".join(f"{k}:{v}" for k, v in credits)
    print(f"seed {seed}: reward {reward}, credits {text}")
    print(f"  steps: fork {steps}")
