"""tools/test.sh's simulator logic against a stub xcrun and xcodebuild: no simulator, a few seconds a scenario.

The script runs from a copy in a temp directory, with its lease, state and cache directories moved there
(SIM_LOCKS, SIM_STATE, TEST_CACHE), so nothing here touches a real simulator or another run's leases.
"""
import os
import shutil
import subprocess
import tempfile
import concurrent.futures
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

FAKE_XCRUN = r'''#!/bin/sh
# stub: simulators are directories $FAKE/sims/ID holding "name" and "state"
echo "xcrun $*" >> "$FAKE/calls.log"
[ "$1" = simctl ] || exit 0
shift; cmd=$1; shift
case "$cmd" in
  list)
    if [ "$1" = runtimes ]; then echo "iOS 27.0 (27.0 - 27A1) - com.apple.CoreSimulator.SimRuntime.iOS-27-0"; exit 0; fi
    echo "== Devices =="; echo "-- iOS 27.0 --"
    for d in "$FAKE"/sims/*; do [ -d "$d" ] && echo "    $(cat "$d/name") ($(basename "$d")) ($(cat "$d/state"))"; done; exit 0 ;;
  create) id=$(uuidgen); mkdir -p "$FAKE/sims/$id"; echo "$1" > "$FAKE/sims/$id/name"; echo Shutdown > "$FAKE/sims/$id/state"; echo "$id"; exit 0 ;;
  clone) id=$(uuidgen); mkdir -p "$FAKE/sims/$id"; echo "$2" > "$FAKE/sims/$id/name"; echo Shutdown > "$FAKE/sims/$id/state"; echo "$id"; exit 0 ;;
  delete) rm -rf "$FAKE/sims/$1"; exit 0 ;;
  boot) echo Booted > "$FAKE/sims/$1/state"; exit 0 ;;
  shutdown) [ -d "$FAKE/sims/$1" ] && echo Shutdown > "$FAKE/sims/$1/state"; exit 0 ;;
  get_app_container) exit 1 ;;
  launch) ls "$LOCKS" | tr '\n' ' ' >> "$FAKE/launch-locks.log"; echo >> "$FAKE/launch-locks.log"; exit 0 ;;
  spawn)
    # the app's stall meter log: the capture's restart, a stall of $FAKE_STALL ms (default 60) and the finished
    # capture. FAKE_NO_CAPTURE leaves the capture's figures out.
    if [ "$2" = log ] && [ "$3" = stream ]; then
      l="2026-11-08 09:00:00.000 Df Literacy[1:1] [com.davidshi.literacy:stall]"
      echo "$l stall meter reset, was 90 ms"
      echo "$l stall ${FAKE_STALL:-60} ms"
      [ -n "$FAKE_NO_CAPTURE" ] || echo "$l figures firstShown=800 collect=900"
    fi
    exit 0 ;;
esac
exit 0
'''

FAKE_XCODEBUILD = r'''#!/bin/sh
echo "xcodebuild $*" >> "$FAKE/calls.log"
[ "$1" = test-without-building ] || exit 0
id=""; classes=""
for a in "$@"; do
  case "$a" in
    platform=*) id=${a##*id=} ;;
    -only-testing:LiteracyUITests/*) c=${a#-only-testing:LiteracyUITests/}; classes="$classes ${c%%/*}" ;;
  esac
done
name=$(cat "$FAKE/sims/$id/name")
case "$classes" in *StallFixtureUITests*) echo "start StallFixtureUITests $name" >> "$FAKE/runs.log"; echo png > "$TEST_RUNNER_STALL_FIXTURE_PATH"; classes="" ;; esac
lease=ok; case "$name" in *base) ;; *) [ -d "$LOCKS/lease-$(echo "$name" | tr ' ' '_')" ] || lease=MISSING ;; esac
[ "$(cat "$FAKE/sims/$id/state")" = Booted ] || echo Booted > "$FAKE/sims/$id/state"
# memory pressure: when FAKE_WARN_AT simulators have started a test, the kernel's level (stub of sysctl) becomes warn
case "$name" in *base) ;; *) if [ -n "$classes" ] && [ ! -e "$FAKE/sims/$id/counted" ]; then
  : > "$FAKE/sims/$id/counted"
  [ "$(ls "$FAKE"/sims/*/counted | wc -l)" -ge "${FAKE_WARN_AT:-99}" ] && echo 2 > "$FAKE/level"
fi ;; esac
for c in $classes; do echo "Test Case '-[LiteracyUITests.$c testOne]' started."; break; done
bundle=""; prev=""
for a in "$@"; do [ "$prev" = -resultBundlePath ] && bundle=$a; prev=$a; done
mode=pass; [ -n "$FAKE_FAIL" ] && echo "$classes" | grep -q "$FAKE_FAIL" && mode=${FAKE_MODE:-fail}
for c in $classes; do
  echo "start $c $name lease=$lease" >> "$FAKE/runs.log"
  sleep 1
  if [ "$mode" != pass ] && [ "$mode" != relaunch ] && [ "$FAKE_FAIL" = "$c" ]; then echo "Test Case '-[LiteracyUITests.$c testOne]' failed (2.0 seconds)."; echo "Test Suite '$c' failed at now."
  else echo "Test Case '-[LiteracyUITests.$c testOne]' passed (2.0 seconds)."; fi
  echo "end $c" >> "$FAKE/runs.log"
done
# Real xcodebuild prints the suite line, then 10 to 16 s later (here 1) writes the result bundle and prints its summary.
if [ "$mode" = fail ]; then echo "Test Suite 'Selected tests' failed at now."
else echo "Test Suite 'Selected tests' passed at now."; fi   # relaunch: only the relaunch's totals, and it says passed
# Real xcodebuild on a failure collects diagnostics unless told not to: it stages them, then is silent for longer than the wait.
diag=never; case " $* " in *" -collect-test-diagnostics never "*) ;; *) diag=collect ;; esac
if [ "$mode" = fail ] && [ "$diag" = collect ]; then mkdir -p "$bundle/Staging"; echo x > "$bundle/Staging/simctl_diagnostics"; sleep "${FAKE_SILENT:-8}"; fi
case "$mode" in
  stuck) sleep 600 ;;   # nothing more is ever printed
  pass) sleep 1; [ -z "$bundle" ] || mkdir -p "$bundle"; printf 'Test session results:\n\t%s\n\n** TEST EXECUTE SUCCEEDED **\n' "$bundle" ;;
  *) sleep 1; [ -z "$bundle" ] || { mkdir -p "$bundle"; touch "$bundle/complete"; }; printf 'Test session results:\n\t%s\n\nFailing tests:\n\tX.testOne()\n\n** TEST EXECUTE FAILED **\n' "$bundle" ;;
esac
sleep 60   # xcodebuild stays up after the summary; the script must stop it
'''

FAKE_SYSCTL = """#!/bin/sh
if [ "$2" = kern.memorystatus_vm_pressure_level ]; then
  # FAKE_WARN_READS: warn is read this many times, then pressure is normal again
  if [ -n "$FAKE_WARN_READS" ] && [ "$(cat "$FAKE/level")" = 2 ]; then
    echo x >> "$FAKE/warn-reads"
    [ "$(wc -l < "$FAKE/warn-reads")" -le "$FAKE_WARN_READS" ] || { echo 1; exit 0; }
  fi
  cat "$FAKE/level"
fi
"""

CLASSES = ["LanguagesUITests", "CaptureBehaviourFlowsUITests", "CaptureCardFlowsUITests", "DeliveryFlowsUITests",
           "CaptureScaleFlowsUITests"]


class ParallelSuite(unittest.TestSuite):
    """Runs its tests at once. Each scenario waits on stub sleeps and the script's one-second polls, owns its temp directory,
    leases and state (SIM_LOCKS, SIM_STATE, TEST_CACHE) and shares nothing, so the longest one, not their sum, is the time."""

    def run(self, result, debug=False):
        with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
            for f in [pool.submit(t, result) for t in self]:
                f.result()
        return result


def load_tests(loader, tests, pattern):
    """The simulator scenarios run together (above); the other classes in this file run as usual."""
    out = unittest.TestSuite()
    for suite in tests:
        cases = list(suite)
        out.addTest(ParallelSuite(cases) if cases and isinstance(cases[0], SimTooling) else suite)
    return out


class SimTooling(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="simtool-"))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.repo = self.tmp / "repo"
        self.fake = self.tmp / "fake"
        (self.fake / "sims").mkdir(parents=True)
        (self.fake / "bin").mkdir()
        for d in ("tools", "UITests", "App", "Keyboard", "Share", "AlarmWidget", "GateShield", "GateAction", "GateMonitor", "Packages", "Config"):
            (self.repo / d).mkdir(parents=True)
        for f in ("test.sh", "bounded.sh"):
            shutil.copy(ROOT / "tools" / f, self.repo / "tools" / f)
        (self.repo / "project.yml").write_text("name: x\n")
        (self.repo / "App" / "Info.plist").write_text("one\n")
        (self.repo / "UITests" / "SimSetupUITests.swift").write_text(
            "final class SimSetupUITests: XCTestCase {\n func testAddKeyboardWithFullAccess() {}\n}\n")
        for c in CLASSES:
            (self.repo / "UITests" / f"{c}.swift").write_text(f"final class {c}: XCTestCase {{\n func testOne() {{}}\n}}\n")
        for name, body in (("xcrun", FAKE_XCRUN), ("xcodebuild", FAKE_XCODEBUILD), ("xcodegen", "#!/bin/sh\nexit 0\n"),
                           ("sysctl", FAKE_SYSCTL)):
            p = self.fake / "bin" / name
            p.write_text(body)
            p.chmod(0o755)
        (self.fake / "level").write_text("1\n")
        self.locks = self.tmp / "locks"
        self.state = self.tmp / "state"
        self.state.mkdir()
        # last full run's seconds order the queue, longest first
        for c, s in zip(CLASSES, (10, 400, 300, 200, 900)):
            (self.state / f"seconds-{c}").write_text(f"{s}\n")

    def add_sim(self, name, state="Shutdown"):
        d = self.fake / "sims" / subprocess.run(["uuidgen"], capture_output=True, text=True).stdout.strip()
        d.mkdir()
        (d / "name").write_text(name)
        (d / "state").write_text(state)

    def sims(self):
        return sorted((d / "name").read_text().strip() for d in (self.fake / "sims").iterdir())

    def run_script(self, *args, extra_env=None):
        env = dict(os.environ, PATH=f"{self.fake}/bin:{os.environ['PATH']}", FAKE=str(self.fake), LOCKS=str(self.locks),
                   SIM_LOCKS=str(self.locks), SIM_STATE=str(self.state), TEST_CACHE=str(self.tmp / "cache"))
        env.setdefault("STALL_WAIT", "2")
        env.setdefault("STALL_PAUSE", "0")
        env.pop("TEST_FORCE", None)  # the weekly full run sets it; these tests count what runs, so they own it
        env.update(extra_env or {})
        r = subprocess.run(["sh", "tools/test.sh", *args], cwd=self.repo, env=env, capture_output=True, text=True, timeout=240)
        return r

    def runs(self):
        p = self.fake / "runs.log"
        return p.read_text().splitlines() if p.exists() else []

    def calls(self, word):
        p = self.fake / "calls.log"
        return [l for l in p.read_text().splitlines() if word in l] if p.exists() else []

    def test_fresh_run_queue_clone_prune_shutdown(self):
        self.add_sim("literacy sim")        # the old plain-named keyboard simulator
        self.add_sim("literacy sim 5")
        self.add_sim("literacy sim 6")      # held by a live run: kept
        self.add_sim("iPhone 17 other")     # not ours: kept
        held = subprocess.Popen(["sleep", "120"])
        self.addCleanup(lambda: (held.kill(), held.wait()))
        (self.locks / "lease-literacy_sim_6").mkdir(parents=True)
        (self.locks / "lease-literacy_sim_6" / "pid").write_text(str(held.pid))
        r = self.run_script("sim")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.sims(), sorted(["iPhone 17 other", "literacy sim 1", "literacy sim 2", "literacy sim 3",
                                              "literacy sim 6", "literacy sim base"]))
        self.assertEqual(len(self.calls("simctl create")), 1, "one base, made once")
        self.assertEqual(len(self.calls("simctl clone")), 3, "three pool simulators cloned from it")
        order = [l.split()[1] for l in self.runs() if l.startswith("start") and "SimSetup" not in l and "StallFixture" not in l]
        self.assertEqual(order[:3], ["CaptureBehaviourFlowsUITests", "CaptureCardFlowsUITests", "DeliveryFlowsUITests"])
        self.assertEqual(order[-1], "CaptureScaleFlowsUITests")
        runs = self.runs()
        scale = runs.index(next(l for l in runs if l.startswith("start CaptureScale")))
        self.assertEqual(sum(1 for l in runs[:scale] if l.startswith("end")), 1 + 4, "the scale group starts after every other run ended (setup + 4)")
        self.assertFalse([l for l in runs if "lease=MISSING" in l], "every run was on a leased simulator")
        for d in (self.fake / "sims").iterdir():
            n = (d / "name").read_text().strip()
            if n.startswith("literacy sim") and n != "literacy sim 6":
                self.assertEqual((d / "state").read_text().strip(), "Shutdown", f"{n} is shut down")
        self.assertEqual(sorted(p.name for p in self.locks.iterdir()), ["lease-literacy_sim_6"], "our leases are released")
        self.assertLess(float(r.stdout.rsplit(" in ", 1)[1].split()[0]), 55, "xcodebuild was stopped after TEST EXECUTE, not waited for")

    def test_the_stall_check_runs_after_the_scale_group_and_passes_on_a_short_stall(self):
        r = self.run_script("sim")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("stall check: capture 60 ms (limit 100)", r.stdout)
        self.assertIn("stall check PASSED", r.stdout)
        runs = self.runs()
        scale_end = runs.index("end CaptureScaleFlowsUITests")
        self.assertIn("start StallFixtureUITests", " ".join(runs[scale_end:]), "the fixture is drawn after the scale group ended")
        launch = self.calls("simctl launch")
        self.assertEqual(len(launch), 1, "the app is launched once, by simctl")
        for word in ("-uitest-probes", "-debugMode YES"):
            self.assertIn(word, launch[0])
        allcalls = (self.fake / "calls.log").read_text().splitlines()
        self.assertEqual(len(self.calls("simctl install")), 2, "the base simulator's, and the stall check's: the fixture run installs no app")
        self.assertLess(max(i for i, l in enumerate(allcalls) if "simctl install" in l), next(i for i, l in enumerate(allcalls) if "simctl launch" in l))
        self.assertEqual(sorted(p.name for p in self.locks.iterdir()), [], "its lease is released")

    def test_the_stall_check_holds_every_lease_and_waits_for_a_simulator_another_run_uses(self):
        holder = subprocess.Popen(["sleep", "120"])
        self.addCleanup(lambda: (holder.kill(), holder.wait()))
        (self.locks / "lease-literacy_sim_3").mkdir(parents=True)
        (self.locks / "lease-literacy_sim_3" / "pid").write_text(str(holder.pid))
        env = dict(os.environ, PATH=f"{self.fake}/bin:{os.environ['PATH']}", FAKE=str(self.fake), LOCKS=str(self.locks),
                   SIM_LOCKS=str(self.locks), SIM_STATE=str(self.state), TEST_CACHE=str(self.tmp / "cache"),
                   STALL_WAIT="2", STALL_PAUSE="0")
        env.pop("TEST_FORCE", None)
        run = subprocess.Popen(["sh", "tools/test.sh", "sim", "stall"], cwd=self.repo, env=env, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True)
        self.addCleanup(lambda: (run.kill(), run.wait()))
        time.sleep(8)
        self.assertIsNone(run.poll(), "the stall check waits while another run holds a simulator")
        self.assertEqual(self.calls("simctl launch"), [], "and measures nothing meanwhile")
        holder.kill()
        holder.wait()
        out, _ = run.communicate(timeout=120)
        self.assertEqual(run.returncode, 0, out)
        self.assertEqual((self.fake / "launch-locks.log").read_text().split(),
                         ["lease-literacy_sim_1", "lease-literacy_sim_2", "lease-literacy_sim_3"], "all three held at launch")
        self.assertEqual(sorted(p.name for p in self.locks.iterdir()), [], "all released after")

    def test_a_capture_stall_over_100_ms_fails_the_run(self):
        r = self.run_script("sim", "stall", extra_env={"FAKE_STALL": "250"})
        self.assertNotEqual(r.returncode, 0, r.stdout)
        self.assertIn("stall check: capture 250 ms (limit 100)", r.stdout)
        self.assertIn("stall check FAILED: over a limit above", r.stdout)

    def test_a_log_without_the_finished_capture_fails_the_stall_check(self):
        r = self.run_script("sim", "stall", extra_env={"FAKE_NO_CAPTURE": "1"})
        self.assertNotEqual(r.returncode, 0, r.stdout)
        self.assertIn("stall check FAILED: the log does not show a finished 70-passage capture", r.stdout)

    def test_sim_stall_runs_the_stall_check_alone_and_a_pass_is_not_repeated(self):
        r = self.run_script("sim", "stall")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual([l for l in self.runs() if l.startswith("start") and "SimSetup" not in l], ["start StallFixtureUITests literacy sim 1"],
                         "no flow class ran")
        before = len(self.calls("simctl launch"))
        r = self.run_script("sim", "stall")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(len(self.calls("simctl launch")), before, "passed on this code already: not launched again")

    def test_a_full_run_starts_the_stall_check_only_after_the_unit_tests_finished(self):
        (self.repo / "Packages" / "LiteracyKit").mkdir(parents=True)
        (self.repo / "build").mkdir(exist_ok=True)
        swift = self.fake / "bin" / "swift"
        swift.write_text('#!/bin/sh\ncase "$*" in *--skip*) sleep 25; echo unit-done >> "$FAKE/runs.log" ;; esac\n'
                         'echo "Test run with 1 tests passed"\n')
        swift.chmod(0o755)
        self.run_script("all")
        runs = self.runs()
        self.assertIn("unit-done", runs)
        self.assertIn("start StallFixtureUITests literacy sim 1", runs)
        self.assertLess(runs.index("unit-done"), runs.index("start StallFixtureUITests literacy sim 1"))

    def test_the_base_simulator_has_keyboard_clicks_off_before_it_is_cloned(self):
        self.assertEqual(self.run_script("sim", "LanguagesUITests").returncode, 0)
        calls = (self.fake / "calls.log").read_text().splitlines()
        off = [i for i, l in enumerate(calls) if " spawn " in l and l.endswith("defaults write com.apple.preferences.sounds keyboard-audio -bool false")]
        clone = next(i for i, l in enumerate(calls) if "simctl clone" in l)
        self.assertEqual(len(off), 1, "set once, on the base")
        self.assertLess(off[0], clone, "the clones inherit it")

    def test_cache_skips_and_drift_reclones(self):
        self.assertEqual(self.run_script("sim", "LanguagesUITests").returncode, 0)
        before = len(self.calls("test-without-building"))
        r = self.run_script("sim", "LanguagesUITests")
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertEqual(len(self.calls("test-without-building")), before, "everything passed already: nothing runs")
        self.assertEqual(len(self.calls("simctl clone")), 1, "and nothing is cloned again")
        # a plist changed: the base is made again and the pool simulator that is leased is deleted and cloned again
        (self.repo / "App" / "Info.plist").write_text("two\n")
        r = self.run_script("sim", "LanguagesUITests")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(len(self.calls("simctl create")), 2)
        self.assertEqual(len(self.calls("simctl clone")), 2)
        self.assertEqual(len(self.calls("simctl delete")), 2, "the stale base and the stale clone were deleted")
        self.assertEqual(len(self.sims()), 2, "the new base and its clone, nothing stale left")

    def test_several_classes_in_one_argument_each_get_their_own_group_on_their_own_simulator(self):
        r = self.run_script("sim", "CaptureBehaviourFlowsUITests CaptureCardFlowsUITests/testOne DeliveryFlowsUITests")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        runs = [l for l in self.runs() if "SimSetup" not in l]
        starts = {l.split()[1]: " ".join(l.split()[2:5]) for l in runs if l.startswith("start")}
        self.assertEqual(sorted(starts), ["CaptureBehaviourFlowsUITests", "CaptureCardFlowsUITests", "DeliveryFlowsUITests"])
        self.assertEqual(len(set(starts.values())), 3, "three free leases: one simulator each, not one after another")
        for c in starts:
            self.assertIn(f"[{c}] PASSED", r.stdout, "each class reports its own group")
        self.assertNotIn("[one]", r.stdout)

    def memory_run(self, level, warn_at=None, warn_reads=None):
        (self.fake / "level").write_text(f"{level}\n")
        r = self.run_script("sim", "CaptureBehaviourFlowsUITests CaptureCardFlowsUITests DeliveryFlowsUITests LanguagesUITests",
                            extra_env={"FAKE_WARN_AT": str(warn_at), **({"FAKE_WARN_READS": str(warn_reads)} if warn_reads else {})} if warn_at else None)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        starts = [l.split() for l in self.runs() if l.startswith("start") and "SimSetup" not in l]
        for c in CLASSES[:4]:
            self.assertIn(f"[{c}] PASSED", r.stdout, "every class still runs")
        return r, starts

    def test_all_simulators_start_while_memory_pressure_stays_normal(self):
        r, starts = self.memory_run(1)
        self.assertEqual(len({" ".join(l[2:5]) for l in starts}), 3, r.stdout)
        self.assertIn("simulators: 3 of 3: memory pressure stayed normal", r.stdout)

    def test_no_second_simulator_starts_when_pressure_is_already_warn(self):
        r, starts = self.memory_run(2)
        self.assertEqual({" ".join(l[2:5]) for l in starts}, {"literacy sim 1"}, r.stdout)
        self.assertRegex(r.stdout, r"simulators: 1 of 3: pressure reached warn at \d\d:\d\d:\d\d, simulator 2 not started")

    def test_warn_while_two_run_retires_the_newest_after_its_class(self):
        r, starts = self.memory_run(1, warn_at=2)
        by_sim = {}
        for l in starts:
            by_sim.setdefault(" ".join(l[2:5]), []).append(l[1])
        self.assertEqual(sorted(by_sim), ["literacy sim 1", "literacy sim 2"], r.stdout)
        self.assertEqual(len(by_sim["literacy sim 2"]), 1, "the newest took no class after its first")
        self.assertRegex(r.stdout, r"simulators: 2 of 3: pressure reached warn at \d\d:\d\d:\d\d, simulator 3 not started, simulator 2 retired")

    def test_the_count_is_simulators_that_ran_a_test_not_workers_spawned(self):
        r, starts = self.memory_run(1, warn_at=2, warn_reads=1)
        ran = {" ".join(l[2:5]) for l in starts}
        self.assertEqual(len(ran), 2, r.stdout)
        self.assertIn(f"simulators: {len(ran)} of 3:", r.stdout)

    def test_several_classes_with_one_simulator_free_run_one_after_another(self):
        for n in (2, 3):
            self.add_sim(f"literacy sim {n}")
            held = subprocess.Popen(["sleep", "120"])
            self.addCleanup(lambda h=held: (h.kill(), h.wait()))
            (self.locks / f"lease-literacy_sim_{n}").mkdir(parents=True)
            (self.locks / f"lease-literacy_sim_{n}" / "pid").write_text(str(held.pid))
        r = self.run_script("sim", "CaptureBehaviourFlowsUITests DeliveryFlowsUITests")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        runs = [l.split()[0] + " " + l.split()[1] for l in self.runs() if "SimSetup" not in l]
        self.assertEqual(runs, ["start CaptureBehaviourFlowsUITests", "end CaptureBehaviourFlowsUITests",
                                "start DeliveryFlowsUITests", "end DeliveryFlowsUITests"])
        for c in ("CaptureBehaviourFlowsUITests", "DeliveryFlowsUITests"):
            self.assertIn(f"[{c}] PASSED", r.stdout, "each class ran as its own group")

    def test_the_count_is_simulators_that_ran_a_test_not_workers_spawned(self):
        self.add_sim("literacy sim 3")
        held = subprocess.Popen(["sleep", "8"])      # simulator 3 is busy elsewhere while the three classes are claimed
        self.addCleanup(lambda: (held.kill(), held.wait()))
        (self.locks / "lease-literacy_sim_3").mkdir(parents=True)
        (self.locks / "lease-literacy_sim_3" / "pid").write_text(str(held.pid))
        r = self.run_script("sim", "CaptureBehaviourFlowsUITests CaptureCardFlowsUITests DeliveryFlowsUITests")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        ran = {" ".join(l.split()[2:5]) for l in self.runs() if l.startswith("start") and "SimSetup" not in l}
        self.assertNotIn("literacy sim 3", ran, r.stdout)
        self.assertIn(f"simulators: {len(ran)} of 3:", r.stdout)

    def test_names_that_match_nothing_fail_and_run_nothing(self):
        for item in ("LanguagesUITests/test01", "NoSuchUITests", "NoSuchUITests/testOne"):
            r = self.run_script("sim", item)
            self.assertNotEqual(r.returncode, 0, item + "\n" + r.stdout)
            self.assertIn("no such UI test or class", r.stderr)
            self.assertNotIn("PASSED", r.stdout.replace("FAILED", ""))
        self.assertEqual(self.calls("test-without-building"), [], "nothing was built or run")
        # a name that exists still runs, beside one that does not it fails
        self.assertEqual(self.run_script("sim", "LanguagesUITests/testOne").returncode, 0)
        self.assertNotEqual(self.run_script("sim", "LanguagesUITests/testOne LanguagesUITests/test01").returncode, 0)

    def test_a_pass_exits_0_and_prints_no_watchdog_noise(self):
        r = self.run_script("sim", "LanguagesUITests")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("ALL PASSED", r.stdout)
        self.assertNotIn("Terminated", r.stderr)
        self.assertNotIn("stopping", r.stderr)

    def failing_run(self, mode, **env):
        return self.run_script("sim", "LanguagesUITests", extra_env={"FAKE_FAIL": "LanguagesUITests", "FAKE_MODE": mode, **env})

    def assert_failed_promptly(self, r, limit):
        self.assertNotEqual(r.returncode, 0, r.stdout)
        self.assertIn("FAILED", r.stdout)
        self.assertNotIn("PASSED", r.stdout.replace("FAILED", ""))
        self.assertNotIn("TIMED OUT", r.stderr)
        self.assertLess(float(r.stdout.rsplit(" in ", 1)[1].split()[0]), limit)

    def test_a_failure_waits_for_the_summary_and_keeps_the_result_bundle(self):
        r = self.failing_run("fail")
        self.assert_failed_promptly(r, 30)
        self.assertTrue((self.repo / "build" / "ui-one.xcresult").is_dir(), "stopped before the bundle was written")
        self.assertIn("** TEST EXECUTE FAILED **", (self.repo / "build" / "ui-one.log").read_text())

    def test_failure_diagnostics_are_not_collected_so_no_silent_step_cuts_the_bundle(self):
        r = self.failing_run("fail", SUMMARY_WAIT="4")   # the stub is silent for 8 s after staging if diagnostics are collected
        self.assert_failed_promptly(r, 40)
        self.assertTrue((self.repo / "build" / "ui-one.xcresult" / "complete").exists(), "stopped while the bundle was written")
        self.assertNotIn("printed no summary", (self.repo / "build" / "ui-one.log").read_text())

    def test_a_stuck_xcodebuild_is_stopped_after_the_wait_for_a_summary_and_fails(self):
        r = self.failing_run("stuck", SUMMARY_WAIT="4")   # 30 in real runs; the wait is the same code
        self.assert_failed_promptly(r, 40)
        self.assertIn("printed no summary 4 s", (self.repo / "build" / "ui-one.log").read_text())

    def test_a_relaunch_that_says_passed_still_fails_from_the_summary(self):
        r = self.failing_run("relaunch")
        self.assert_failed_promptly(r, 30)
        log = (self.repo / "build" / "ui-one.log").read_text()
        self.assertIn("Test Suite 'Selected tests' passed", log)
        self.assertNotIn("Test Case '-[LiteracyUITests.LanguagesUITests testOne]' failed", log)

    def test_held_leases_are_not_taken(self):
        for n in (1, 2):
            h = subprocess.Popen(["sleep", "120"])
            self.addCleanup(lambda h=h: (h.kill(), h.wait()))
            (self.locks / f"lease-literacy_sim_{n}").mkdir(parents=True)
            (self.locks / f"lease-literacy_sim_{n}" / "pid").write_text(str(h.pid))
        r = self.run_script("sim", "LanguagesUITests")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        used = {l.split(" ", 2)[2].rsplit(" lease=", 1)[0] for l in self.runs() if l.startswith("start Languages")}
        self.assertEqual(used, {"literacy sim 3"})
        self.assertEqual(sorted(p.name for p in self.locks.iterdir()), ["lease-literacy_sim_1", "lease-literacy_sim_2"])


    def test_sim_refuses_to_start_beside_another_run_unless_shared(self):
        holder_sh = self.tmp / "other" / "tools" / "test.sh"
        holder_sh.parent.mkdir(parents=True)
        holder_sh.write_text("sleep 120\n")
        h = subprocess.Popen(["sh", str(holder_sh)])
        self.addCleanup(lambda: (h.kill(), h.wait()))
        (self.locks / "lease-literacy_sim_1").mkdir(parents=True)
        (self.locks / "lease-literacy_sim_1" / "pid").write_text(str(h.pid))
        r = self.run_script("sim", "LanguagesUITests")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn(f"pid {h.pid}", r.stderr)
        self.assertIn("test.sh", r.stderr)
        self.assertEqual(self.runs(), [], "nothing ran")
        r = self.run_script("sim", "LanguagesUITests", extra_env={"SIM_SHARE": "1"})
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertTrue(self.runs())

    def test_extra_arguments_after_the_mode_exit_2_and_run_nothing(self):
        r = self.run_script("sim", "CaptureFlowsUITests", "LanguagesUITests")
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("one quoted argument", r.stderr)
        self.assertEqual(self.runs(), [])
        self.assertEqual(self.calls("xcodebuild"), [])

    def test_unit_ends_with_failing_tests_marked_known_or_new(self):
        # Marker lines are copied from a real swift test log and a real unittest -v log.
        swift = ("#!/bin/sh\n"
                 "case \"$*\" in *--filter*) echo 'Test run with 1 test in 1 suite passed after 0.1 seconds.'; exit 0;; esac\n"
                 "echo '✘ Test runsEveryPulledReport() recorded an issue at BacktestTests.swift:52:9: x'\n"
                 "echo '✘ Test runsEveryPulledReport() failed after 0.303 seconds with 1 issue.'\n"
                 "echo '✘ Test secondOnBullet() failed after 0.1 seconds with 1 issue.'\n"
                 "echo '✘ Test brandNewBreakage() failed after 0.1 seconds with 1 issue.'\n"
                 "echo '✘ Test param(x:) recorded an issue with 1 argument x → 2 at T.swift:2:46: x'\n"
                 "echo '✘ Test paramBreakage(x:) with 3 test cases failed after 0.001 seconds with 1 issue.'\n"
                 "echo '✘ Suite Quality failed after 0.595 seconds with 1 issue.'\n"
                 "echo '✘ Test run with 30 tests in 4 suites failed after 2.444 seconds with 1 issue.'\n"
                 "exit 1\n")
        p = self.fake / "bin" / "swift"
        p.write_text(swift)
        p.chmod(0o755)
        (self.repo / "Packages" / "LiteracyKit").mkdir()
        (self.repo / "docs").mkdir()
        (self.repo / "docs" / "testing.md").write_text(
            "## Known failures on main\n\n- `BacktestTests.runsEveryPulledReport`, only here.\n"
            "- `A.firstOnBullet`, `A.secondOnBullet`, since an update.\n\n## Next\n")
        (self.repo / "tools" / "test_bad.py").write_text(
            "import unittest\nclass T(unittest.TestCase):\n    def test_bad(self): self.fail('x')\n")
        r = self.run_script("unit")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("failed (known): runsEveryPulledReport\n", r.stdout)
        self.assertIn("failed (known): secondOnBullet\n", r.stdout)
        self.assertIn("failed (new): brandNewBreakage\n", r.stdout)
        self.assertIn("failed (new): paramBreakage\n", r.stdout)
        self.assertNotIn("param(x:)", r.stdout)
        self.assertIn("failed (new): test_bad\n", r.stdout)
        self.assertIn("unit FAILED", r.stdout)


class HanScan(unittest.TestCase):
    """han_files from tools/test.sh, run by /bin/sh: Han text in a telemetry file is counted, an error is not read as none."""
    def scan(self, files, grep_stub=None):
        tmp = Path(tempfile.mkdtemp(prefix="hanscan-"))
        self.addCleanup(shutil.rmtree, tmp, ignore_errors=True)
        (tmp / "Documents" / "Telemetry").mkdir(parents=True)
        for name, body in files.items():
            (tmp / "Documents" / "Telemetry" / name).write_bytes(body.encode())
        src = (ROOT / "tools/test.sh").read_text()
        fn = src[src.index("han_files() {"):]
        fn = fn[:fn.index("\n}\n") + 3]
        env = dict(os.environ)
        if grep_stub:
            (tmp / "bin").mkdir()
            (tmp / "bin" / "grep").write_text(grep_stub)
            (tmp / "bin" / "grep").chmod(0o755)
            env["PATH"] = f"{tmp}/bin:{env['PATH']}"
        return subprocess.run(["/bin/sh", "-c", fn + '\nhan_files "$0"', str(tmp / "Documents")], env=env, capture_output=True, text=True, timeout=30)

    def test_han_text_is_counted(self):
        r = self.scan({"a.event.json": '{"text":"你好"}', "b.event.json": '{"n":1}'})
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "1"), r.stderr)

    def test_no_han_text_counts_zero(self):
        r = self.scan({"b.event.json": '{"n":1,"kana":"ひら"}'})
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "0"), r.stderr)

    def test_matcher_error_fails(self):
        r = self.scan({"a.event.json": "{}"}, grep_stub="#!/bin/sh\nexit 2\n")
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(r.stdout.strip(), "")


class Bounded(unittest.TestCase):
    def bounded(self, limit, *cmd):
        return subprocess.run(["sh", "-c", '. "$0"; bounded "$@"', str(ROOT / "tools/bounded.sh"), str(limit), *cmd],
                              capture_output=True, text=True, timeout=30)

    def test_a_command_that_finishes_prints_no_stopping_message(self):
        r = self.bounded(2, "true")
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        r = self.bounded(2, "false")
        self.assertEqual((r.returncode, r.stderr), (1, ""))

    def test_no_child_process_outlives_a_command_that_finishes_first(self):
        script = ('. "$0"; for i in $(seq 40); do bounded 30 true; done; '
                  'bounded 30 sh -c "sleep 0.2"; ps -o pid=,ppid=,command= -ax | grep "[s]leep 30" || true')
        r = subprocess.run(["sh", "-c", script, str(ROOT / "tools/bounded.sh")], capture_output=True, text=True, timeout=60)
        self.assertEqual((r.stdout.strip(), r.stderr), ("", ""))

    def test_cleanup_never_fails_a_caller_running_under_set_e(self):
        script = 'set -eu; . "$0"; for i in $(seq 40); do bounded 37 true; done; echo ok'
        r = subprocess.run(["sh", "-c", script, str(ROOT / "tools/bounded.sh")], capture_output=True, text=True, timeout=60)
        self.assertEqual((r.returncode, r.stdout.strip(), r.stderr), (0, "ok", ""))

    def test_a_real_stop_does_not_wait_for_the_kill_grace(self):
        t = time.monotonic()
        self.bounded(1, "sleep", "20")
        self.assertLess(time.monotonic() - t, 4)

    def test_a_command_that_overruns_is_stopped_and_says_so(self):
        r = self.bounded(1, "sleep", "20")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("stopping 'sleep 20' after 1s", r.stderr)


class DeviceProbeLabel(unittest.TestCase):
    def test_label_that_is_not_a_plain_name_is_refused_before_anything_is_deleted(self):
        for label in ["../..", ".", "..", "a/b", "-x", "a..b"]:
            r = subprocess.run(["bash", str(ROOT / "tools/device_probe.sh"), label, "SomeUITests"],
                               capture_output=True, text=True, timeout=30)
            self.assertEqual(r.returncode, 1, label)
            self.assertIn("plain name", r.stderr, label)


if __name__ == "__main__":
    unittest.main()
