# Running the 5W / scene1 task on a single GPU-less desktop — what we changed and what we think could be fixed upstream

We ran the OpenLET winter-challenge simulation (5W robot, `scene1`, task 1: three-cylinder sorting) on **one ordinary desktop** — 8 cores / 16 threads, no GPU, WSL2 + one Docker container. It runs a full ~200 s episode end to end. We scored 10.0 on two independent runs (`grasp:10`; placing and lever still 0), and we are far from stable; but the failures turned out not to be where we first looked, and several of them look upstream-fixable.

This is a factual note: phenomena, measurements, and how anyone can re-check them. If we misunderstood a design decision, please say so and we will change it — including the case where a bottleneck exists on purpose for safety.

**One thing stated up front:** we do not run your default path. We run our own path, and the scores were obtained on that path, not on the stock configuration. Our path is fully reproducible and rollback-able; run the stock configuration and you get the stock result.

The machine is an ordinary desktop with no discrete GPU, roughly three thousand yuan as a whole box. The same episode runs to completion, scores, and still tells you where a few interfaces are lying. An expensive machine buys speed; it does not buy judgement.

## 1. Where their defaults and our setup diverge

| # | Upstream default | What we do | Measured evidence |
|---|---|---|---|
| 1 | `examples/task1.py` never switches to external arm control; the SDK's own `ctrl_arm_example.py` calls `set_external_control_arm_mode()` **before every** arm command | Switch first, then **read the mode back** | Without it: planned end-effector `z=0.897`, actual `z=0.534`. With it, readback is `ExternalControl` |
| 2 | Arm targets are fed as **point steps**: `TrajectoryController` re-publishes one point at 100 Hz, so the whole-body controller re-interpolates every frame | Feed **one time-stamped trajectory**: `control_arm_joint_trajectory(times, …)` (the API already exists) | Holding one constant target in place for 10 s, the end effector swings between `0.5 m` and `2.0 m`; gaps 0.36→1.08, never converging in 8 samples |
| 3 | Four publishers share `/kuavo_arm_traj` (plan_arm_trajectory, arms_ik, a bezier demo, the SDK). The bezier demo **auto-plays a "raise and restore" motion at startup** (`arm_restore_flag=True`) | Drop the demo and the plan include; set `with_ik` default false, leaving only the SDK | Approach error **0.52 m → 0.09 m** (`0.6445,-0.2529,0.8337` measured vs `0.5626,-0.316,0.8971` planned) |
| 4 | IK seeds from the **measured** joints; a lagging measurement makes the first knot change branch, then `raise` kills the episode | Seed from the **commanded target / previous feasible solution** | Original: `IK path changes joint branch at 1`; for the same target the elbow solution jumps by ~0.9 rad, far past its internal branch-change threshold |
| 5 | Grasp correction is `target + (object − measured)` with **no cap** | Cap the correction physically | Uncapped, the align target was pushed to `z=0.009` (floor level) |
| 6 | One sub-item failure fails the whole episode: gripper has 6 s to establish two-finger contact, else `raise` | Surface the failure and fix it; do not loosen the criterion to farm score | Measured `mask=0, closure=1.0` (closing on air); forcing continuation drove the arm to joint limits and crashed the controller (`born=8 died=4`) |
| 7 | Startup plumbing hides errors: `start_node.sh` ends with `| tee`, rewriting the exit code to 0; a nodelet bond break takes down `nodelet_manager` | Direct redirect instead of the pipe; disable the rosbag include; load with `--no-bond` | Before: only `process has finished cleanly`. After: exit code 1 and `could not initialize GLFW` |
| 8 | Container ships `/dev/shm` = 64 MB | Recreate with `--ipc host` | With 64 MB: `boost: mutex lock failed` |
| 9 | Drake libs live in `/opt/drake/lib` but are not in the ld cache | `/etc/ld.so.conf.d/drake.conf` + `ldconfig` | Otherwise `mobile_manipulator_sqp_mpc_node` exits 127 and nothing publishes `/joint_cmd`; after: `ldconfig -p | grep -c drake` = 351 |
| 10 | MuJoCo runs with `MUJOCO_GL=glfw`, no Xvfb / DISPLAY in the container | Install xvfb, run `Xvfb :99` | Otherwise `ERROR: could not initialize GLFW` |
| 11 | Joint limits exist in **three inconsistent copies**: mujoco XML `zarm_r2 range=-3.49066..0.349066`; model-derived lower/upper; `KuavoRobot` physical limits `J2 ±1.484`, `J6 ±0.698`. SDK clips **silently** with warnings | Offline feasibility check (`probe_ik.py`) before each episode | One run printed 1852–2026 `joint limit clip` warnings and stalled the task; trial-and-error via full episodes is luck |
| 12 | Time budget unoptimised: **64.7 s of a 215 s episode** is spent waiting for topics | Subtract that fixed cost before planning motion | Under 100 s of the episode is actually usable |
| 13 | No runtime self-check; container state degrades across runs | Restart the container and restart Xvfb before each run | After 3–4 consecutive runs we consistently get `born=4 died=4` / "topics not ready within 180 s"; a restart fixes it, independent of code |

## 2. Tools we built for this (all reproducible scripts, not opinions)

| Tool | What it does | Why it matters |
|---|---|---|
| `probe_ik.py` | Loads `task1.xml` only (no ROS) and replays `move_right_tcp`'s knot logic offline | Cuts a 3.5 min episode to seconds. Sweeping the elbow lower bound from loosest to tightest gives the same first jump every time → the branch jump is **not** a limit issue |
| `rec.py` | Logs `/kuavo_arm_traj` and `/joint_cmd` to jsonl at 2 Hz | Shows what the controller actually receives: `joint_q` all zeros, `arm_traj` frozen at `[0.005,-0.0,-0.002,-0.031,…]` |
| `brain.py case` | One-command episode wrapper: starts Xvfb, writes an event stream (`events.jsonl`), reports `physical_ok / born / died / starved` | Makes runs comparable; separates "node died" from "task failed" |
| `patch*.py` (11) | One rollback-able patch per change, each with a `.bak-*` copy | Every change can be A/B tested or reverted individually |
| Closed-loop settle | Uses the authoritative end-effector truth `/sensors_data_raw/ee_fk/zarm_r7_end_effector` to check "did it actually arrive" | The SDK joint readback is unreliable (we saw `5.538 rad` and `2.427 rad`, beyond the model's own limits) |
| Notes (3 files) | Startup failures / why the score was 0 / how arm targets are fed | Each has the causal chain, backup names, and next experiments |

## 3. What we would change upstream, and why

1. **Make the example consistent with the SDK.** Switch to external arm control before the first arm command (or do it inside the SDK and read it back). As shipped, following the example means the arm holds the command but moves around zero.
2. **Stop feeding point steps.** Use the time-stamped trajectory API that already exists; a step per frame makes the WBC re-plan continuously and the arm overshoots.
3. **One publisher per command topic.** Auto-playing demo motions should be opt-in, never default.
4. **Give IK a fallback instead of `raise`.** Keep the last pose, re-solve, or step back one feasible knot, and log why — a single knot should not zero the episode.
5. **Cap the grasp correction.** An uncapped correction on a bad measurement throws the hand at the floor.
6. **Unify joint limits and aggregate clipping warnings.** Three copies of limits plus per-frame warnings makes the logs unusable and tuning a lottery.
7. **Do not rewrite exit codes in launch plumbing**, and use `--no-bond` for nodelets, so real failures surface.
8. **Self-check the container at startup**: `/dev/shm ≥ 1 GB`, GL/EGL available, `ldconfig -p | grep drake` non-empty.
9. **Publish one authoritative end-effector topic** (`ee_fk`) and document joint readback order/units.

## 3b. Two tiers of fixes — if you have a real machine, ignore half of ours

Our patches come in two kinds. Mixing them would be a mistake, so here is the split: **half of what we did is us being poor, the other half is your design.**

**Tier A — only because we have no GPU (delete all of these on a real box)**

| Patch | Why we needed it | On a GPU box |
|---|---|---|
| Virtual display (Xvfb) | no GPU, no DISPLAY, MuJoCo runs on glfw | use egl, Xvfb not needed |
| `--ipc host` container rebuild | default `/dev/shm` is 64 MB | fine with enough memory and correct run flags |
| Slower, lower-rate, segmented feeding | 8 cores starved the whole-body controller | not needed with headroom |
| Restarting the container every run | state degrades after 3–4 consecutive runs | large-memory hosts can keep running |

**Tier B — nothing to do with our budget; everyone has to fix these**

| Issue | Consequence |
|---|---|
| Switch to external arm control before commanding (the task example never does) | commands go out, the arm moves around zero, looks like "the algorithm is bad" |
| Do not feed a trajectory as point steps | re-interpolation every frame → overshoot → shaking |
| Disable the demo that auto-plays a motion at startup | it grabs the command topic on boot |
| One publisher per command topic | otherwise the last writer wins unpredictably |
| Unify the three joint-limit sources | solutions get clipped away after being computed |
| Cap the grasp correction | a bad measurement throws the hand at the floor |
| Never rewrite the exit code in startup plumbing | real errors stay hidden |

**One line for anyone with a real machine:** delete all of Tier A, fix all of Tier B. What remains — those seven — is the current real ceiling of this simulation.

## 4. How to check any of this yourself

1. `rostopic info /kuavo_arm_traj` — count publishers during a run; read `arm_control_mode()` from inside the task.
2. Compare `ee_fk` truth with the planned end-effector; log the gap in metres.
3. Hold one constant target for 10 s and sample `ee_fk` every 0.5 s: does it converge? Ours swings between 0.5 and 2.0 m.
4. Run the same segment once with point-by-point publishing and once with a time-stamped trajectory; compare smoothness.
5. List the three joint-limit sources side by side.

## 5. Boundaries

- Everything above holds at **8 cores / 16 threads, no GPU, one container**. A bigger machine may mask the symptoms; the mechanism will not change.
- We only touched simulation/startup layers (launch files, example script, container flags). We did not touch scoring, and we did not loosen any criterion to gain score.
- If a bottleneck we call a bug is actually a deliberate safety measure, tell us the reason and we will adapt to it rather than around it.

— Han Tan Yin Yue (寒潭印月)

---

Local self-test figures only; official evaluation was not checked from our side. All files: `score_task1.json`, `reproduce.md`, `README.md` (Chinese).

— Linghe
