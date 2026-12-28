// Fork a running agent: at a step, take the other action from the same state,
// finish that run too, and credit the step with the difference.

effect agent
  ctl choose( step : int, seen : int ) : bool   // the model decides: True = risky edit

effect world                                    // the sandbox that the agent changes
  fun look() : int                              // the score so far
  fun writes() : int                            // how many actions reached this world
  fun act( step : int, a : bool ) : ()

effect fun tick() : ()                          // counts executed agent steps

val last-step = 12
fun forked( step : int ) : bool                 // the fixed rule: every third step
  step % 3 == 0

// Seeded generator, keyed by (seed, step, stream). It has no hidden state,
// so every run of the same seed gets the same draw at the same step.
fun draw( seed : int, step : int, stream : int ) : int
  val m = 2147483647
  var x := (seed * 1000003 + step * 8191 + stream * 127) % m
  list(1,3).foreach fn(_)
    x := (x * x * x * x * x + 1013) % m
  x

fun policy( seed : int, step : int, seen : int ) : bool
  draw(seed, step, 0) % 100 < (if seen < 3 * step then 70 else 35)

// The agent is a plain loop. It does not know that it can be forked or replayed.
fun run-agent() : <agent,world,tick> int
  for(1, last-step) fn(step)
    val a = choose(step, look())
    tick()
    act(step, a)
  look()

fun sandbox( seed : int, action : () -> <world|e> a ) : e a
  var score := 0
  var count := 0
  with handler
    fun look() score
    fun writes() count
    fun act(step, a)
      score := score + (if a then draw(seed, step, 1) % 11 - 2 else 3)
      count := count + 1
  action()

struct credit
  step  : int
  value : int     // reward with the action taken, minus reward with the other one

// Fork handler: run once, and at each forked step resume the same continuation twice.
fun fork-credit( seed : int, action : () -> <agent|e> int ) : e (int, list<credit>)
  var in-fork := False
  with handler
    return(reward) (reward, [])
    ctl choose(step, seen)
      val a = policy(seed, step, seen)
      if in-fork || !forked(step) then resume(a) else
        val (reward, later) = resume(a)
        in-fork := True
        val (other, _) = resume(!a)
        in-fork := False
        (reward, Cons(Credit(step, reward - other), later))
  action()

// Run once, with the first choices forced. Return the reward and all choices.
fun play( seed : int, forced : list<bool>, action : () -> <agent|e> int ) : e (int, list<bool>)
  var plan := forced
  var taken := []
  with handler
    return(reward) (reward, taken.reverse)
    fun choose(step, seen)
      val a = match plan
        Cons(x, rest) ->
          plan := rest
          x
        Nil -> policy(seed, step, seen)
      taken := Cons(a, taken)
      a
  action()

// Replay handler (baseline): for each fork, start the agent again from step 1.
fun replay-credit( seed : int, action : () -> <agent|e> int ) : e (int, list<credit>)
  val (reward, taken) = play(seed, [], action)
  val credits = list(1, last-step).filter(forked).map fn(k)
    val flipped = match taken.drop(k - 1)
      Cons(a, _) -> [!a]
      Nil -> []
    val (other, _) = play(seed, taken.take(k - 1) ++ flipped, action)
    Credit(k, reward - other)
  (reward, credits)

// The order of these two lines is the isolation. The sandbox is inside the fork handler,
// so each resumption gets its own copy of the sandbox state.
fun forking( seed : int, agent : () -> <agent,world,tick> int ) : <tick,div> (int, list<credit>)
  with fork-credit(seed)
  with sandbox(seed)
  agent()

fun replaying( seed : int, agent : () -> <agent,world,tick> int ) : <tick,div> (int, list<credit>)
  with replay-credit(seed)
  with sandbox(seed)
  agent()

fun count-ticks( action : () -> <tick|e> a ) : e (a, int)
  var n := 0
  with handler
    return(x) (x, n)
    fun tick() n := n + 1
  action()

fun text( credits : list<credit> ) : string
  credits.map(fn(c) c.step.show ++ ":" ++ c.value.show).join(" ")

fun verdict( good : int, all : int ) : string
  (if good == all then "PASS" else "FAIL") ++ " " ++ good.show ++ " of " ++ all.show

fun main()
  var forks := 0
  var same := 0
  var alone := 0
  var fork-steps := 0
  var replay-steps := 0
  list(1, 8).foreach fn(seed)
    val ((reward, credits), f) = count-ticks{ forking(seed, run-agent) }
    val ((reward2, credits2), r) = count-ticks{ replaying(seed, run-agent) }
    println("seed " ++ seed.show ++ ": reward " ++ reward.show ++ ", credits " ++ credits.text)
    println("  steps: fork " ++ f.show ++ ", replay " ++ r.show)
    if reward != reward2 then println("FAIL root reward differs for seed " ++ seed.show)
    forks := forks + credits2.length
    same := same + zip(credits, credits2).filter(fn(p) p.fst.value == p.snd.value).length
    fork-steps := fork-steps + f
    replay-steps := replay-steps + r
    // Isolation test: the same agent, but the reward is the number of writes its world got.
    // A branch that sees only its own writes ends with exactly 12, so every credit is 0.
    val ((root, seen), _) = count-ticks{ forking(seed, fn() { run-agent().ignore; writes() }) }
    alone := alone + seen.filter(fn(c) root == last-step && c.value == 0).length
  println("executed steps: fork " ++ fork-steps.show ++ ", replay " ++ replay-steps.show)
  println("credits identical to replay: " ++ verdict(same, forks))
  println("forks that saw only their own writes: " ++ verdict(alone, forks))
