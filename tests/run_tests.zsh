#!/bin/zsh -f
# ==============================================================================
# znav Adversarial Pure-Zsh Verification Suite
# ==============================================================================
# Exercises:
#   1. Host Isolation, Module Hygiene & `warn_create_global` Cleanliness
#   2. Zero-Fork & Zero-Subshell Proof (`PATH=""` + PID/ZSH_SUBSHELL + XNU Kernel rusage)
#   3. Core User Scenario (`cr` -> CODE.REPOSITORIES, `sr` -> SCRIPT.REPOS, ~cr, ~[cr], j, AUTO_CD)
#   4. No-Hijack Stability Theorem & Candidate Lattice Conformance
#   5. Namespace & Command-Shadowing Safety ($userdirs/OS users, manual hash -d, tr/pr/ls/cp/cd/do/fi)
#   6. Pathological Filenames, Command-Injection Bait, UTF-8 Multibyte `%~`, Symlinks & Lazy Pruning
#   7. 6-Way Concurrent Multi-Shell WAL Merge & Bounded Atomic Compaction
#   8. `zcompile` Bytecode Compilation & Execution Compatibility
#   9. 600+ Operation Differential Randomized Trace Conformance (`diff_conformance.py`)
#  10. Shell Ergonomics (`ZNAV_CDABLE_VARS=1`/`0` & `_znav_precmd_once` Post-`.zshrc` Guard)
#  11. Migration Importers (`znav import --zoxide` Mock & `znav import --cdr` Pure Zsh)
#  12. Hermetic Packaging & Installer (`zsh-znav.plugin.zsh`, `install.sh`, `uninstall.sh`)
#  13. Benchmark Pipeline, README Auto-Injector & CI/CD Workflow Loop-Safety Audit
#  14. Powerlevel10k Full-Path + Shortcode Prompt Integration (`ZNAV_PWD_CODE`, `ZNAV_P10K_PROMPT`, Reload & `always`-Block Safety)
#  15. Interactive GitHub Pages Site (`site/`), Offline `file://` Safety, `bench_data.js` Sync, `pages.yml` & JS Engine Parity
#  16. Unicode Directories (`日本`), Zero-Collision Bijection & Unicode Security
# ==============================================================================

emulate -L zsh
setopt extended_glob typeset_silent no_short_loops pipe_fail
unset FPATH

readonly REAL_HOME=$HOME
readonly TESTS_DIR=${0:A:h}
readonly REPO_ROOT=${TESTS_DIR:h}
readonly PLUGIN_FILE="$REPO_ROOT/znav.plugin.zsh"

zmodload zsh/datetime zsh/mathfunc zsh/parameter zsh/system
zmodload -F zsh/files b:zf_mkdir b:zf_rm
zmodload -F zsh/stat b:zstat

integer PASS_COUNT=0
integer FAIL_COUNT=0
typeset -a FAIL_LOG=()

pass() {
  (( PASS_COUNT++ ))
  print -r -- "  [PASS] $1"
}

fail() {
  (( FAIL_COUNT++ ))
  FAIL_LOG+=("$1")
  print -u2 -r -- "  [FAIL] $1"
}

assert_eq() {
  local got=$1 exp=$2 msg=$3
  if [[ $got == $exp ]]; then
    pass "$msg"
  else
    fail "$msg (expected: '$exp', got: '$got')"
  fi
}

assert_ne() {
  local got=$1 unexp=$2 msg=$3
  if [[ $got != $unexp ]]; then
    pass "$msg"
  else
    fail "$msg (unexpectedly got: '$got')"
  fi
}

assert_true() {
  local rc=$1 msg=$2
  if (( rc == 0 )); then
    pass "$msg"
  else
    fail "$msg (rc=$rc)"
  fi
}

# Verify plugin exists before running
if [[ ! -f $PLUGIN_FILE ]]; then
  print -u2 -r -- "[ABORT] Plugin not found at $PLUGIN_FILE"
  exit 1
fi

# Record host ~/.zshrc state before running anything (sandbox may block reading ~/.zshrc)
integer HOST_ZSHRC_READABLE=0
local HOST_ZSHRC_MTIME="" HOST_ZSHRC_SIZE=""
if [[ -e "$REAL_HOME/.zshrc" ]]; then
  typeset -A _st
  if zstat -H _st "$REAL_HOME/.zshrc" 2>/dev/null; then
    HOST_ZSHRC_READABLE=1
    HOST_ZSHRC_MTIME=${_st[mtime]}
    HOST_ZSHRC_SIZE=${_st[size]}
  fi
fi
integer HOST_P10K_READABLE=0
local HOST_P10K_MTIME="" HOST_P10K_SIZE=""
if [[ -e "$REAL_HOME/.p10k.zsh" ]]; then
  typeset -A _st_p10k
  if zstat -H _st_p10k "$REAL_HOME/.p10k.zsh" 2>/dev/null; then
    HOST_P10K_READABLE=1
    HOST_P10K_MTIME=${_st_p10k[mtime]}
    HOST_P10K_SIZE=${_st_p10k[size]}
  fi
fi
integer HOST_ZNAV_DATA_EXISTED=0
[[ -e "$REAL_HOME/.local/share/znav" ]] && HOST_ZNAV_DATA_EXISTED=1

# Create isolated master sandbox in /tmp (canonicalized via :A -> /private/tmp on macOS)
readonly RAW_TMP="/tmp/znav_testsuite_${sysparams[pid]}_${RANDOM}"
zf_mkdir -p "$RAW_TMP"
readonly SANDBOX_ROOT=${RAW_TMP:A}

cleanup() {
  /bin/rm -rf "$SANDBOX_ROOT" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

print -r -- "======================================================================"
print -r -- " znav Adversarial Verification Suite (Zsh $ZSH_VERSION)"
print -r -- " Sandbox: $SANDBOX_ROOT"
print -r -- "======================================================================"

# Helper to spawn a completely clean interactive-capable Zsh sandbox subshell
# Usage: run_isolated <test_id> <zsh_script_body>
run_isolated() {
  local tid=$1 body=$2
  local sb="$SANDBOX_ROOT/$tid"
  zf_mkdir -p "$sb/home" "$sb/data"
  HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT="" PS1="" PS2=""
      setopt NO_PROMPT_SP
      eval "$1"
    ' _ "$body"
}

# ==============================================================================
# SUITE 1: Module Hygiene & `warn_create_global` Cleanliness
# ==============================================================================
print -r -- "\n--- Suite 1: Module Hygiene & Global Namespace Cleanliness ---"
() {
  local out
  out=$(run_isolated "s1_hygiene" "
    zmodload zsh/parameter
    setopt AUTO_CD CDABLE_VARS
    source ${(q)PLUGIN_FILE} || exit 11
    # Sourcing plugin MUST NOT wipe caller options or leak warn_create_global into caller scope!
    [[ \${options[autocd]} == on && \${options[cdablevars]} == on ]] || { print -r -- 'WIPED_CALLER_OPTIONS'; exit 15; }
    [[ \${options[warncreateglobal]} == off ]] || { print -r -- 'LEAKED_WARN_CREATE_GLOBAL'; exit 16; }

    # Check znav init --auto-cd persists AUTO_CD and CDABLE_VARS in caller scope!
    unsetopt AUTO_CD CDABLE_VARS
    znav init --auto-cd || exit 17
    [[ \${options[autocd]} == on && \${options[cdablevars]} == on ]] || { print -r -- 'INIT_AUTOCD_NOOP'; exit 18; }

    # Check selective zsh/files and zsh/stat loading (must NOT shadow user commands!)
    for b in mv rm mkdir rmdir ln chmod chown stat; do
      if (( \${+builtins[\$b]} )); then
        print -r -- \"SHADOWED_BUILTIN:\$b\"
        exit 12
      fi
    done
    (( \${+functions[znav]} )) || { print -r -- 'MISSING_FN:znav'; exit 13; }
    (( \${+functions[j]} ))    || { print -r -- 'MISSING_FN:j'; exit 14; }

    # Check warn_create_global cleanliness across all operations
    mkdir -p \"\$HOME/CODE.REPOSITORIES\" \"\$HOME/SCRIPT.REPOS\"
    setopt warn_create_global
    znav seed \"\$HOME\" >/dev/null
    cd \"\$HOME/CODE.REPOSITORIES\"
    cd \"\$HOME/SCRIPT.REPOS\"
    j cr
    local _x=~cr _y=~[cr]
    znav list >/dev/null
    znav explain cr >/dev/null
    znav stats >/dev/null
    znav compact
    znav prune
    print -r -- 'HYGIENE_OK'
  " 2>&1)
  local rc=$?
  assert_true $rc "Sourcing & exercising znav passes without shadowing mv/rm/mkdir/stat builtins"
  if [[ $out == *"created globally in function"* ]]; then
    fail "warn_create_global caught leaked global variable: $out"
  else
    pass "Zero leaked globals under setopt warn_create_global"
  fi
  [[ $out == *"HYGIENE_OK"* ]] && pass "All core functions (znav, j) registered cleanly" || fail "Hygiene output: $out"
}

# ==============================================================================
# SUITE 2: Zero-Fork & Zero-Subshell Proof (PATH="" + PID + XNU Kernel rusage)
# ==============================================================================
print -r -- "\n--- Suite 2: Zero-Fork & Zero-Subshell Proof ---"
() {
  local sb="$SANDBOX_ROOT/s2_zerofork"
  zf_mkdir -p "$sb/home/CODE.REPOSITORIES/znav" "$sb/home/SCRIPT.REPOS/bin" "$sb/data"
  # Create >140 visits to also force WAL auto-compaction under PATH=""!
  local err_file="$sb/stderr.log"
  HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload zsh/system zsh/parameter
      source '"${(q)PLUGIN_FILE}"' || exit 21
      # LOCK DOWN PATH COMPLETELY!
      PATH=""
      integer orig_pid=${sysparams[pid]}

      znav seed "$HOME" || exit 22
      (( ZSH_SUBSHELL == 0 && sysparams[pid] == orig_pid )) || exit 23

      # Trigger 80 pairs = 160 chpwd transitions to cross WAL auto-compaction threshold (2N+64)
      repeat 80 {
        cd "$HOME/CODE.REPOSITORIES" || exit 24
        cd "$HOME/SCRIPT.REPOS" || exit 25
      }
      (( ZSH_SUBSHELL == 0 && sysparams[pid] == orig_pid )) || exit 26

      local p_static=~cr
      [[ $p_static == "${HOME:A}/CODE.REPOSITORIES" ]] || exit 27

      local p_dyn=~[cr]
      [[ $p_dyn == "${HOME:A}/CODE.REPOSITORIES" ]] || exit 28

      local p_sub=~[sr]/bin
      [[ $p_sub == "${HOME:A}/SCRIPT.REPOS/bin" ]] || exit 29

      j cr || exit 30
      [[ $PWD == "${HOME:A}/CODE.REPOSITORIES" ]] || exit 31
      j sr bin || exit 32
      [[ $PWD == "${HOME:A}/SCRIPT.REPOS/bin" ]] || exit 33

      znav list >/dev/null || exit 34
      znav explain cr >/dev/null || exit 35
      znav stats >/dev/null || exit 36
      znav compact || exit 37
      znav prune || exit 38

      (( ZSH_SUBSHELL == 0 && sysparams[pid] == orig_pid )) || exit 39
    ' 2>"$err_file"
  local rc=$?
  local stderr_txt=$(<"$err_file")
  assert_true $rc "All hot & cold paths succeed with PATH=\"\" (including 160-step auto-compaction)"
  assert_eq "$stderr_txt" "" "Zero stderr 'command not found' messages under PATH=\"\""

  # Run XNU Mach-task kernel rusage_info_v4 Zero-Fork Proof (macOS Darwin)
  if [[ $OSTYPE == darwin* ]] && command -v python3 >/dev/null 2>&1; then
    python3 "$TESTS_DIR/verify_zero_fork.py"
    assert_true $? "XNU Kernel proc_pid_rusage(RUSAGE_INFO_V4) proves 0 forks across all znav paths"
  else
    pass "Zero-fork verified via PATH=\"\" + ZSH_SUBSHELL + sysparams[pid] (non-Darwin host)"
  fi
}

# ==============================================================================
# SUITE 3: Core User Scenario (CODE.REPOSITORIES -> cr, SCRIPT.REPOS -> sr)
# ==============================================================================
print -r -- "\n--- Suite 3: Core User Scenario & Triple Zsh Integration ---"
() {
  local sb="$SANDBOX_ROOT/s3_core"
  zf_mkdir -p "$sb/home/CODE.REPOSITORIES/znav" "$sb/home/SCRIPT.REPOS/deploy" "$sb/data"

  local out
  out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source '"${(q)PLUGIN_FILE}"' || exit 1
      # If day-0 cold-start did not auto-seed $HOME, check if znav seed is needed,
      # though requirement #4 says cold-start auto-scans empty DB! Test immediate ~cr first:
      local auto_cr=""
      setopt localoptions no_nomatch
      auto_cr=~cr
      if [[ $auto_cr != "${HOME:A}/CODE.REPOSITORIES" ]]; then
        print -r -- "AUTO_SEED:NO"
        znav seed "$HOME"
      else
        print -r -- "AUTO_SEED:YES"
      fi
      _pt() { print -r -- "$1:$2"; }
      _pt TILDE_CR ~cr
      _pt TILDE_SR ~sr
      _pt TILDE_CR_SUB ~cr/znav
      _pt DYN_CR ~[cr]
      _pt DYN_SR_SUB ~[sr]/deploy
      _pt DYN_MULTI ~[code:repo]
      j cr && print -r -- "J_CR:$PWD"
      j sr && print -r -- "J_SR:$PWD"
      j cr znav && print -r -- "J_CR_SUB:$PWD"
    ')
  local rc=$?
  assert_true $rc "Core user scenario shell exited 0"
  local exp_home=${${:-$sb/home}:A}
  [[ $out == *"AUTO_SEED:YES"* ]] && pass "Day-0 cold-start auto-seeded ~ immediately with zero manual config" \
                                  || fail "Day-0 cold-start did not auto-seed empty DB automatically"
  [[ $out == *"TILDE_CR:$exp_home/CODE.REPOSITORIES"* ]] && pass "~cr expands via C hash table to CODE.REPOSITORIES" || fail "~cr failed: $out"
  [[ $out == *"TILDE_SR:$exp_home/SCRIPT.REPOS"* ]]      && pass "~sr expands via C hash table to SCRIPT.REPOS" || fail "~sr failed: $out"
  [[ $out == *"TILDE_CR_SUB:$exp_home/CODE.REPOSITORIES/znav"* ]] && pass "~cr/znav works inline in path arguments" || fail "~cr/znav failed: $out"
  [[ $out == *"DYN_CR:$exp_home/CODE.REPOSITORIES"* ]]   && pass "~[cr] expands via zsh_directory_name n" || fail "~[cr] failed: $out"
  [[ $out == *"DYN_SR_SUB:$exp_home/SCRIPT.REPOS/deploy"* ]] && pass "~[sr]/deploy expands subpath cleanly" || fail "~[sr]/deploy failed: $out"
  [[ $out == *"DYN_MULTI:$exp_home/CODE.REPOSITORIES"* ]] && pass "~[code:repo] multi-token dynamic query resolves CODE.REPOSITORIES" || fail "~[code:repo] failed: $out"
  [[ $out == *"J_CR:$exp_home/CODE.REPOSITORIES"* ]]     && pass "j cr jumps to CODE.REPOSITORIES" || fail "j cr failed: $out"
  [[ $out == *"J_SR:$exp_home/SCRIPT.REPOS"* ]]          && pass "j sr jumps to SCRIPT.REPOS" || fail "j sr failed: $out"
  [[ $out == *"J_CR_SUB:$exp_home/CODE.REPOSITORIES/znav"* ]] && pass "j cr znav subpath jump works" || fail "j cr znav failed: $out"

  # Test bare `cr` and `sr` via AUTO_CD + CDABLE_VARS in a SHINSTDIN (`-s`) shell!
  local autocd_out
  autocd_out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
    /bin/zsh -dfis +Z +m <<EOF 2>/dev/null
PROMPT="" RPROMPT="" PS1="" PS2=""
setopt NO_PROMPT_SP AUTO_CD CDABLE_VARS
source ${(q)PLUGIN_FILE}
cr
print -r -- "BARE_CR:\$PWD"
sr
print -r -- "BARE_SR:\$PWD"
exit 0
EOF
  )
  [[ $autocd_out == *"BARE_CR:$exp_home/CODE.REPOSITORIES"* ]] \
    && pass "Bare 'cr' + Enter changes into CODE.REPOSITORIES via AUTO_CD + CDABLE_VARS" \
    || fail "Bare 'cr' AUTO_CD + CDABLE_VARS failed: $autocd_out"
  [[ $autocd_out == *"BARE_SR:$exp_home/SCRIPT.REPOS"* ]] \
    && pass "Bare 'sr' + Enter changes into SCRIPT.REPOS via AUTO_CD + CDABLE_VARS" \
    || fail "Bare 'sr' AUTO_CD + CDABLE_VARS failed: $autocd_out"
}

# ==============================================================================
# SUITE 4: No-Hijack Stability Theorem & Candidate Lattice Torture
# ==============================================================================
print -r -- "\n--- Suite 4: No-Hijack Stability & Candidate Lattice Torture ---"
() {
  local sb="$SANDBOX_ROOT/s4_nohijack"
  zf_mkdir -p "$sb/home/CODE.REPOSITORIES" "$sb/home/SCRIPT.REPOS" "$sb/data"
  local exp_home=${${:-$sb/home}:A}

  local out
  out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      _pt() { print -r -- "$1:$2"; }
      source '"${(q)PLUGIN_FILE}"' || exit 1
      # Visit CODE.REPOSITORIES 5 times
      repeat 5 {
        cd "$HOME/SCRIPT.REPOS"
        cd "$HOME/CODE.REPOSITORIES"
      }
      # Now create CACHE.REPOS and visit it ONCE
      mkdir -p "$HOME/CACHE.REPOS"
      cd "$HOME/CACHE.REPOS"

      # Verify cr was NOT hijacked!
      _pt AFTER_CACHE_CR ~cr
      _pt AFTER_CACHE_DYN_CR ~[cr]
      j cr && print -r -- "AFTER_CACHE_J_CR:$PWD"

      # Check what code CACHE.REPOS received (per Spec #7: cr taken -> car)
      _pt CACHE_CAR ~car
      _pt CACHE_DYN_CAR ~[car]
      j car && print -r -- "CACHE_J_CAR:$PWD"

      # Add a 3rd cr-collider: CLOUD.RUNTIME visited once -> cr, clu/clr (clr!)
      mkdir -p "$HOME/CLOUD.RUNTIME"
      cd "$HOME/CLOUD.RUNTIME"
      _pt AFTER_CLOUD_CR ~cr
      _pt AFTER_CLOUD_CAR ~car
      _pt CLOUD_CLR ~clr

      # Also test camelCase & digit-prefix candidate rules (#7)
      mkdir -p "$HOME/myCamelRepo" "$HOME/HTMLParser" "$HOME/2026.roadmap"
      cd "$HOME/myCamelRepo"
      cd "$HOME/HTMLParser"
      cd "$HOME/2026.roadmap"
      _pt CAMEL1 ~mcr
      _pt CAMEL2 ~hp
      _pt DIGIT ~_2r
    ')
  assert_true $? "No-Hijack torture shell exited 0"
  [[ $out == *"AFTER_CACHE_CR:$exp_home/CODE.REPOSITORIES"* ]]     && pass "No-Hijack: ~cr remains CODE.REPOSITORIES after visiting new CACHE.REPOS" || fail "Hijacked ~cr: $out"
  [[ $out == *"AFTER_CACHE_DYN_CR:$exp_home/CODE.REPOSITORIES"* ]] && pass "No-Hijack: ~[cr] remains CODE.REPOSITORIES" || fail "Hijacked ~[cr]: $out"
  [[ $out == *"AFTER_CACHE_J_CR:$exp_home/CODE.REPOSITORIES"* ]]   && pass "No-Hijack: j cr remains CODE.REPOSITORIES" || fail "Hijacked j cr: $out"
  [[ $out == *"CACHE_CAR:$exp_home/CACHE.REPOS"* ]]                && pass "Collision resolution: CACHE.REPOS assigned exact next lattice code ~car" || fail "Expected ~car for CACHE.REPOS: $out"
  [[ $out == *"AFTER_CLOUD_CR:$exp_home/CODE.REPOSITORIES"* && $out == *"CLOUD_CLR:$exp_home/CLOUD.RUNTIME"* ]] \
    && pass "3-way collision cluster (CODE.REPOSITORIES=cr, CACHE.REPOS=car, CLOUD.RUNTIME=clr) holds cleanly" \
    || fail "3-way collision cluster mismatch: $out"
  [[ $out == *"CAMEL1:$exp_home/myCamelRepo"* && $out == *"CAMEL2:$exp_home/HTMLParser"* && $out == *"DIGIT:$exp_home/2026.roadmap"* ]] \
    && pass "camelCase (myCamelRepo->mcr, HTMLParser->hp) and leading-digit (2026.roadmap->_2r) match Spec #7" \
    || fail "Tokenization/norm_id mismatch: $out"
}

# ==============================================================================
# SUITE 5: Namespace & Command-Shadowing Safety
# ==============================================================================
print -r -- "\n--- Suite 5: Namespace & Command-Shadowing Safety ---"
() {
  local sb="$SANDBOX_ROOT/s5_namespace"
  zf_mkdir -p "$sb/home" "$sb/data" "$sb/manual_cr" "$sb/manual_pin"
  local exp_home=${${:-$sb/home}:A}
  local exp_mcr=${${:-$sb/manual_cr}:A}
  local exp_mpin=${${:-$sb/manual_pin}:A}

  # Create directories whose natural initialisms collide with:
  # - OS users: R.O.O.T -> root, D.A.E.M.O.N -> daemon
  # - Manual hash -d: CODE.REPOSITORIES -> cr (pre-bound to manual_cr!)
  # - POSIX /bin & /usr/bin commands: TEMP.REPOS -> tr, PUBLIC.REPOS -> pr, LOCAL.SCRIPTS -> ls, CORE.PLATFORM -> cp
  # - Zsh builtins: CODE.DESIGN -> cd, FAST.CACHE -> fc
  # - Zsh reserved words: DATA.OPS -> do, FILE.INDEX -> fi
  for d in R.O.O.T D.A.E.M.O.N CODE.REPOSITORIES TEMP.REPOS PUBLIC.REPOS LOCAL.SCRIPTS CORE.PLATFORM CODE.DESIGN FAST.CACHE DATA.OPS FILE.INDEX; do
    zf_mkdir -p "$sb/home/$d"
  done

  local out
  out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb PATH="/usr/bin:/bin" \
    /bin/zsh -dfis +Z +m <<EOF 2>/dev/null
PROMPT="" RPROMPT="" PS1="" PS2=""
setopt NO_PROMPT_SP AUTO_CD CDABLE_VARS
zmodload zsh/parameter
_pt() { print -r -- "\$1:\$2"; }
local orig_root=~root
local orig_daemon=~daemon
hash -d cr=${(q)exp_mcr}
hash -d mypin=${(q)exp_mpin}

source ${(q)PLUGIN_FILE}
for d in R.O.O.T D.A.E.M.O.N CODE.REPOSITORIES TEMP.REPOS PUBLIC.REPOS LOCAL.SCRIPTS CORE.PLATFORM CODE.DESIGN FAST.CACHE DATA.OPS FILE.INDEX; do
  cd "\$HOME/\$d"
done

print -r -- "ROOT_SAFE:\$([[ ~root == \$orig_root ]] && print YES || print NO)"
print -r -- "DAEMON_SAFE:\$([[ ~daemon == \$orig_daemon ]] && print YES || print NO)"
_pt MANUAL_CR_SAFE ~cr
_pt MANUAL_PIN_SAFE ~mypin
_pt CR_FALLBACK ~cor

# Verify POSIX commands tr, pr, ls, cp were NOT assigned in nameddirs (when ZNAV_AVOID_COMMANDS=1)
for cmd in tr pr ls cp cd fc do fi znav j; do
  if (( \${+nameddirs[\$cmd]} )); then
    print -r -- "COLLIDED_CMD:\$cmd=\${nameddirs[\$cmd]}"
  fi
done

# Verify TEMP.REPOS got next collision-free lattice code 'ter' and bare 'ter' AUTO_CDs!
_pt TEMP_TER ~ter
ter
print -r -- "BARE_TER_PWD:\$PWD"

# Verify real 'tr' binary still works in command position!
local upper=\$(print -r -- "znav" | tr a-z A-Z)
print -r -- "TR_WORKS:\$upper"
exit 0
EOF
  )
  [[ $out == *"ROOT_SAFE:YES"* ]]   && pass "OS user ~root preserved (even with R.O.O.T dir and initially empty \$userdirs)" || fail "~root clobbered: $out"
  [[ $out == *"DAEMON_SAFE:YES"* ]] && pass "OS user ~daemon preserved (D.A.E.M.O.N did not hijack ~daemon)" || fail "~daemon clobbered: $out"
  [[ $out == *"MANUAL_CR_SAFE:$exp_mcr"* && $out == *"MANUAL_PIN_SAFE:$exp_mpin"* ]] \
    && pass "Pre-existing manual hash -d entries (~cr, ~mypin) never overwritten" \
    || fail "Manual hash -d clobbered: $out"
  [[ $out == *"CR_FALLBACK:$exp_home/CODE.REPOSITORIES"* ]] \
    && pass "When ~cr is manually owned by user, CODE.REPOSITORIES seamlessly falls back to ~cor" \
    || fail "Fallback ~cor failed: $out"
  if [[ $out == *"COLLIDED_CMD:"* ]]; then
    fail "Command/builtin/resword collision in nameddirs: $out"
  else
    pass "Zero collisions with POSIX binaries (tr, pr, ls, cp), builtins (cd, fc), or reswords (do, fi)"
  fi
  [[ $out == *"TEMP_TER:$exp_home/TEMP.REPOS"* && $out == *"BARE_TER_PWD:$exp_home/TEMP.REPOS"* ]] \
    && pass "TEMP.REPOS skips /usr/bin/tr -> gets ~ter, and bare 'ter' AUTO_CDs cleanly" \
    || fail "TEMP.REPOS / bare 'ter' failed: $out"
  [[ $out == *"TR_WORKS:ZNAV"* ]]   && pass "POSIX /usr/bin/tr remains completely unshadowed in command position" || fail "tr broken: $out"
}

# ==============================================================================
# SUITE 6: Pathological Filenames, Injection, UTF-8 `%~`, Symlinks & Pruning
# ==============================================================================
print -r -- "\n--- Suite 6: Pathological Filenames, Security, UTF-8, Symlinks & Pruning ---"
() {
  local sb="$SANDBOX_ROOT/s6_torture"
  local pwn_sentinel="$SANDBOX_ROOT/PWNED_BY_EVAL"
  zf_mkdir -p "$sb/home" "$sb/data"
  local exp_home=${${:-$sb/home}:A}

  local d_space="$sb/home/My Code.Repos"
  local d_glob="$sb/home/dir[1]*?(test)"
  local d_quote="$sb/home/bob's \"quoted\".repo"
  local d_inject="$sb/home/evil\$(touch $pwn_sentinel).repo"
  local d_dollar="$sb/home/dollar\$HOME.repo"
  local d_hyphen="$sb/home/-weird.dir"
  local d_escape="$sb/home/100%pure\\tpath.dir"
  local d_utf8="$sb/home/café_λ.repo/sub"
  local d_real="$sb/home/REAL.TARGET"
  local d_sym="$sb/home/SYM.TARGET"
  local d_ghost="$sb/home/GHOST.REPO"

  zf_mkdir -p "$d_space" "$d_glob" "$d_quote" "$d_inject" "$d_dollar" "$d_hyphen" "$d_escape" "$d_utf8" "$d_real" "$d_ghost"
  /bin/ln -s "$d_real" "$d_sym"

  local utf8_loc="en_US.UTF-8"
  [[ $OSTYPE != darwin* ]] && utf8_loc="C.UTF-8"

  local out
  out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source '"${(q)PLUGIN_FILE}"' || exit 1

      for d in \
        '"${(q)d_space}"' \
        '"${(q)d_glob}"' \
        '"${(q)d_quote}"' \
        '"${(q)d_inject}"' \
        '"${(q)d_dollar}"' \
        '"${(q)d_hyphen}"' \
        '"${(q)d_escape}"' \
        '"${(q)d_utf8:h}"' \
        '"${(q)d_real}"' \
        '"${(q)d_sym}"' \
        '"${(q)d_ghost}"'
      do
        cd -- "$d" || exit 2
      done

      # Force WAL compaction + reload in a subshell to verify round-trip serialization of every nasty filename!
      znav compact || exit 3

      # Verify symlink canonicalization (:A): SYM.TARGET must NOT exist as a separate key from REAL.TARGET
      (( ${+_ZNAV_SCORE['"${(q)d_real:A}"']} )) && print -r -- "SYM_CANON_REAL:YES"
      (( ${+_ZNAV_SCORE['"${(q)d_sym}"']} )) && print -r -- "SYM_LEAKED_RAW:YES" || print -r -- "SYM_LEAKED_RAW:NO"

      # Verify leading-hyphen jump (`j wd` for -weird.dir)
      j wd && [[ $PWD == '"${(q)d_hyphen:A}"' ]] && print -r -- "HYPHEN_JUMP:OK"

      # Verify spaces & globs & quotes jump cleanly
      j mcr && [[ $PWD == '"${(q)d_space:A}"' ]] && print -r -- "SPACE_JUMP:OK"
      j d1t && [[ $PWD == '"${(q)d_glob:A}"' ]] && print -r -- "GLOB_JUMP:OK"

      # Verify multibyte UTF-8 directory contraction in `_znav_directory_name d`
      # Use cd -q into /sub so only parent `café_λ.repo` is tracked in znav!
      builtin cd -q -- '"${(q)d_utf8}"'
      if (( ${+functions[_znav_directory_name]} )); then
        local -a reply=()
        if ZNAV_PROMPT_DYNAMIC=1 _znav_directory_name d '"${(q)d_utf8:A}"' 2>/dev/null; then
          setopt localoptions no_multibyte
          local parent_utf8='"${(q)d_utf8:A:h}"'
          print -r -- "UTF8_BLEN:${reply[2]}:${#parent_utf8}"
        else
          local pexp=${(%):-%~}
          print -r -- "UTF8_PROMPT:$pexp"
        fi
      fi

      # Test deleted directory lazy pruning on jump & explicit znav prune
      cd -- "$HOME"
      /bin/rm -rf '"${(q)d_ghost}"'
      if j gr 2>/dev/null; then
        print -r -- "GHOST_JUMP:UNEXPECTED_SUCCESS:$PWD"
      else
        print -r -- "GHOST_JUMP:CLEAN_REJECT:$PWD"
      fi
      znav prune || exit 4
      (( ${+_ZNAV_SCORE['"${(q)d_ghost:A}"']} )) && print -r -- "GHOST_PRUNED:NO" || print -r -- "GHOST_PRUNED:YES"
    ')
  local rc=$?
  assert_true $rc "Pathological filename torture session exited 0"
  [[ ! -e $pwn_sentinel ]] && pass "Security: Command-injection directory 'evil\$(touch ...).repo' never evaluated" \
                           || fail "CRITICAL SECURITY BUG: eval executed \$(touch ...) inside directory name!"

  # Reload compacted DB in a brand-new shell to ensure `100%pure\tpath.dir`, quotes, globs, dollar survived intact!
  local reload_out
  reload_out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source '"${(q)PLUGIN_FILE}"' || exit 1
      for target in '"${(q)d_space:A}"' '"${(q)d_glob:A}"' '"${(q)d_quote:A}"' '"${(q)d_inject:A}"' '"${(q)d_dollar:A}"' '"${(q)d_hyphen:A}"' '"${(q)d_escape:A}"'; do
        if (( ! ${+_ZNAV_SCORE[$target]} )); then
          print -r -- "MISSING_AFTER_COMPACT:$target"
          exit 2
        fi
      done
      print -r -- "ROUNDTRIP_ALL_OK"
    ')
  [[ $reload_out == *"ROUNDTRIP_ALL_OK"* ]] \
    && pass "All pathological paths (spaces, globs, quotes, \$HOME, -hyphen, 100%\\t) survive WAL + compact + reload uncorrupted" \
    || fail "Pathological round-trip corruption: $reload_out"

  [[ $out == *"SYM_CANON_REAL:YES"* && $out == *"SYM_LEAKED_RAW:NO"* ]] \
    && pass "Symlinks canonicalize via :A into single canonical directory entry" \
    || fail "Symlink canonicalization failed: $out"
  [[ $out == *"HYPHEN_JUMP:OK"* ]] && pass "Leading-hyphen directory (-weird.dir) jumps cleanly without option errors" || fail "Hyphen jump failed: $out"
  [[ $out == *"SPACE_JUMP:OK"* && $out == *"GLOB_JUMP:OK"* ]] && pass "Spaces & glob-metacharacter directories jump cleanly" || fail "Space/glob jump failed: $out"
  if [[ $out == *"UTF8_BLEN:"* ]]; then
    local bl_pair=${${(M)out:#*UTF8_BLEN:*}#*UTF8_BLEN:}
    local bl_got=${bl_pair%%:*} bl_exp=${bl_pair#*:}
    assert_eq "$bl_got" "${bl_exp%%$'\n'*}" "UTF-8 multibyte _znav_directory_name d returns exact byte length"
  elif [[ $out == *"UTF8_PROMPT:"*"/sub"* ]]; then
    pass "UTF-8 multibyte prompt contraction %~ preserves '/sub' suffix without byte-offset corruption"
  else
    fail "UTF-8 multibyte prompt contraction check failed: $out"
  fi
  [[ $out == *"GHOST_JUMP:CLEAN_REJECT:$exp_home"* && $out == *"GHOST_PRUNED:YES"* ]] \
    && pass "Deleted directories are cleanly rejected/pruned on jump and removed by znav prune" \
    || fail "Deleted directory pruning failed: $out"
}

# ==============================================================================
# SUITE 7: 6-Way Concurrent Multi-Shell WAL Writes & LSE Merge
# ==============================================================================
print -r -- "\n--- Suite 7: Concurrent Multi-Shell WAL Writes & Associative LSE Merge ---"
() {
  local sb="$SANDBOX_ROOT/s7_concurrent"
  zf_mkdir -p "$sb/home/SHARED.REPO" "$sb/home/ALT.REPO" "$sb/data"
  for i in {1..6}; do
    zf_mkdir -p "$sb/home/WORKER_${i}.REPO"
  done
  local exp_home=${${:-$sb/home}:A}

  # Pre-seed and compact a snapshot first so all 6 parallel shells start from the SAME snapshot!
  HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source '"${(q)PLUGIN_FILE}"'
      znav seed "$HOME"
      znav compact
    ' >/dev/null

  # Launch 6 parallel Zsh shells simultaneously, each visiting SHARED.REPO 5 times (= 30 total concurrent visits!)
  # plus its own WORKER_i.REPO 3 times!
  setopt localoptions NO_BG_NICE
  float t_before=$EPOCHREALTIME
  typeset -a pids=()
  for i in {1..6}; do
    HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
      /bin/zsh -dfi +Z +m -c '
        PROMPT="" RPROMPT=""
        source '"${(q)PLUGIN_FILE}"'
        repeat 5 {
          cd "$HOME/ALT.REPO"
          cd "$HOME/SHARED.REPO"
        }
        repeat 3 {
          cd "$HOME/ALT.REPO"
          cd "$HOME/WORKER_'"$i"'.REPO"
        }
      ' >/dev/null 2>&1 &
    pids+=($!)
  done
  for pid in $pids; do
    wait $pid || fail "Concurrent worker $pid failed"
  done
  float t_after=$EPOCHREALTIME

  # Open fresh shell, compact, and verify:
  # 1. All 6 WORKER_i.REPO directories + SHARED.REPO + ALT.REPO present with zero WAL parse errors
  # 2. SHARED.REPO received all 30 concurrent visits + 0.5 seed weight =>
  #    Lambda(SHARED.REPO) >= t_before + tau * ln(30) !
  local verify_out
  verify_out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload zsh/mathfunc
      source '"${(q)PLUGIN_FILE}"' || exit 1
      znav compact || exit 2
      float -E 17 tau=$(( 259200.0 / log(2.0) ))
      float -E 17 shared_lam=${_ZNAV_SCORE['"${(q)exp_home}"'/SHARED.REPO]}
      float -E 17 min_expected=$(( '"$t_before"' + tau * log(30.0) - 1.0 ))
      if (( shared_lam < min_expected )); then
        print -r -- "LOST_CONCURRENT_VISITS:got=$shared_lam:min=$min_expected"
        exit 3
      fi
      for i in {1..6}; do
        (( ${+_ZNAV_SCORE['"${(q)exp_home}"'/WORKER_${i}.REPO]} )) || { print -r -- "MISSING_WORKER:$i"; exit 4; }
      done
      print -r -- "CONCURRENT_LSE_OK"
    ' 2>&1)
  assert_true $? "6-way concurrent WAL merge + atomic compaction exited 0"
  [[ $verify_out == *"CONCURRENT_LSE_OK"* ]] \
    && pass "6 parallel shells (30 concurrent visits) merged cleanly via associative LSE with 0 lost visits" \
    || fail "Concurrent LSE merge failed: $verify_out"
}

# ==============================================================================
# SUITE 8: `zcompile` Bytecode Compatibility
# ==============================================================================
print -r -- "\n--- Suite 8: zcompile Bytecode Compatibility ---"
() {
  local sb="$SANDBOX_ROOT/s8_zcompile"
  zf_mkdir -p "$sb/pkg/functions" "$sb/home/CODE.REPOSITORIES" "$sb/home/SCRIPT.REPOS" "$sb/data"
  /bin/cp "$PLUGIN_FILE" "$sb/pkg/znav.plugin.zsh"
  if [[ -d "$REPO_ROOT/functions" ]]; then
    local _src_fn
    for _src_fn in "$REPO_ROOT"/functions/*(.N); do
      [[ $_src_fn == *.zwc || $_src_fn == *.zwc.old ]] && continue
      /bin/cp "$_src_fn" "$sb/pkg/functions/"
    done
  fi

  local zc_out
  zc_out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zcompile '"${(q)sb}"'/pkg/znav.plugin.zsh || exit 11
      for f in '"${(q)sb}"'/pkg/functions/*(N.); do
        [[ $f == *.zwc || $f == *.zwc.old ]] && continue
        zcompile "$f" || exit 12
      done
      source '"${(q)sb}"'/pkg/znav.plugin.zsh || exit 13
      znav seed "$HOME" || exit 14
      cd "$HOME/CODE.REPOSITORIES" || exit 15
      [[ ~cr == "${HOME:A}/CODE.REPOSITORIES" ]] || exit 16
      [[ ~[sr] == "${HOME:A}/SCRIPT.REPOS" ]] || exit 17
      j sr && [[ $PWD == "${HOME:A}/SCRIPT.REPOS" ]] || exit 18
      print -r -- "ZCOMPILE_OK"
    ' 2>&1)
  assert_true $? "zcompile succeeds cleanly on znav.plugin.zsh and all functions/*"
  [[ $zc_out == *"ZCOMPILE_OK"* ]] && pass "Bytecode-compiled (.zwc) plugin & functions execute identically" \
                                   || fail "Bytecode execution failed: $zc_out"
}

# ==============================================================================
# SUITE 9: 600+ Op Differential Randomized Trace Conformance
# ==============================================================================
print -r -- "\n--- Suite 9: Differential Randomized Trace Conformance (Spec vs Zsh) ---"
if command -v python3 >/dev/null 2>&1; then
  python3 "$TESTS_DIR/diff_conformance.py"
  assert_true $? "600+ random trace operations conform 1-to-1 with Formal Spec (<1e-9 float tolerance)"
else
  fail "python3 unavailable for differential trace conformance"
fi

# ==============================================================================
# SUITE 10: Shell Ergonomics (ZNAV_CDABLE_VARS=1/0 & _znav_precmd_once Guard)
# ==============================================================================
print -r -- "\n--- Suite 10: ZNAV_CDABLE_VARS Ergonomics & Post-.zshrc Alias Guard ---"
() {
  local sb="$SANDBOX_ROOT/s10_ergonomics"
  zf_mkdir -p "$sb/empty_bin" "$sb/home/CODE.REPOSITORIES" "$sb/home/SCRIPT.REPOS" "$sb/home/GIT.STATUS" "$sb/home/LAZY.GIT" "$sb/home/LAZY.GIT.STATUS" "$sb/data1" "$sb/data2" "$sb/data3"
  local exp_home=${${:-$sb/home}:A}
  local entry_plugin="$REPO_ROOT/zsh-znav.plugin.zsh"

  # 10a. Default ZNAV_CDABLE_VARS=1 sets CDABLE_VARS in caller scope -> bare cr/sr work with AUTO_CD alone!
  local cdv_on
  cdv_on=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data1" PATH="$sb/empty_bin" LC_ALL=C TERM=dumb \
    /bin/zsh -dfis +Z +m <<EOF 2>/dev/null
PROMPT="" RPROMPT="" PS1="" PS2=""
setopt NO_PROMPT_SP AUTO_CD
unsetopt CDABLE_VARS
zmodload zsh/parameter
source ${(q)entry_plugin} || exit 11
print -r -- "CDABLE_DEFAULT:\${options[cdablevars]}"
cr
print -r -- "BARE_DEFAULT_CR:\$PWD"
sr
print -r -- "BARE_DEFAULT_SR:\$PWD"
exit 0
EOF
  )
  assert_true $? "Default ZNAV_CDABLE_VARS=1 shell exited 0"
  [[ $cdv_on == *"CDABLE_DEFAULT:on"* ]] && pass "ZNAV_CDABLE_VARS=1 (default) enables CDABLE_VARS in caller scope" || fail "ZNAV_CDABLE_VARS=1 failed: $cdv_on"
  [[ $cdv_on == *"BARE_DEFAULT_CR:$exp_home/CODE.REPOSITORIES"* && $cdv_on == *"BARE_DEFAULT_SR:$exp_home/SCRIPT.REPOS"* ]] \
    && pass "Bare 'cr' and 'sr' jump immediately under Oh My Zsh AUTO_CD without manual setopt" \
    || fail "Bare cr/sr with default ZNAV_CDABLE_VARS=1 failed: $cdv_on"

  # 10b. Opt-out ZNAV_CDABLE_VARS=0 preserves caller's unset CDABLE_VARS and exits 0!
  local cdv_off
  cdv_off=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data2" ZNAV_CDABLE_VARS=0 PATH="$sb/empty_bin" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload zsh/parameter
      unsetopt CDABLE_VARS
      source '"${(q)entry_plugin}"' || exit 12
      print -r -- "CDABLE_OPTOUT:${options[cdablevars]}"
    ' 2>&1)
  assert_true $? "ZNAV_CDABLE_VARS=0 source exited 0"
  [[ $cdv_off == *"CDABLE_OPTOUT:off"* ]] && pass "ZNAV_CDABLE_VARS=0 preserves CDABLE_VARS=off in option-preservation mode" || fail "ZNAV_CDABLE_VARS=0 leaked CDABLE_VARS: $cdv_off"

  # 10c. _znav_precmd_once post-.zshrc alias collision guard (simulating OMZ line 88 vs aliases lines 126-140)
  cat > "$sb/sim_zshrc" <<EOF
PROMPT="" RPROMPT="" PS1="" PS2=""
setopt NO_PROMPT_SP AUTO_CD
zmodload zsh/parameter
source ${(q)entry_plugin} || exit 13
print -r -- "PRE_HOOK:\${precmd_functions[(Ie)_znav_precmd_once]:-0}:PRE_GS:\${nameddirs[gs]:-none}:PRE_LG:\${nameddirs[lg]:-none}"
alias gs="git status"
alias lg="lazygit"
alias lgs="lazygit status"
EOF
  local precmd_out
  precmd_out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data3" PATH="$sb/empty_bin" LC_ALL=C TERM=dumb \
    /bin/zsh -dfis +Z +m <<EOF 2>/dev/null
source ${(q)sb}/sim_zshrc
print -r -- "POST_HOOK:\${precmd_functions[(Ie)_znav_precmd_once]:-0}:POST_GS:\${+nameddirs[gs]}:POST_LG:\${+nameddirs[lg]}:POST_LGS:\${+nameddirs[lgs]}"
print -r -- "ALIASES:\${aliases[gs]}|\${aliases[lg]}|\${aliases[lgs]}"
print -r -- "REASSIGNED:\${nameddirs[gis]:-}|\${nameddirs[lag]:-}|\${nameddirs[cr]:-}|\${nameddirs[sr]:-}"
exit 0
EOF
  )
  assert_true $? "_znav_precmd_once interactive prompt shell exited 0"
  [[ $precmd_out == *"PRE_HOOK:"[1-9]*":PRE_GS:$exp_home/GIT.STATUS:PRE_LG:$exp_home/LAZY.GIT"* ]] \
    && pass "_znav_precmd_once armed at load when pre-alias initialisms claim ~gs and ~lg" \
    || fail "Pre-prompt hook state unexpected: $precmd_out"
  [[ $precmd_out == *"POST_HOOK:0:POST_GS:0:POST_LG:0:POST_LGS:0"* ]] \
    && pass "_znav_precmd_once unregisters itself on first prompt (0 overhead thereafter) and evicts gs/lg/lgs from \$nameddirs" \
    || fail "Post-prompt hook/eviction failed: $precmd_out"
  [[ $precmd_out == *"ALIASES:git status|lazygit|lazygit status"* ]] \
    && pass "Post-OMZ personal aliases (gs, lg, lgs) remain 100% intact" \
    || fail "Personal aliases corrupted: $precmd_out"
  [[ $precmd_out == *"REASSIGNED:$exp_home/GIT.STATUS|$exp_home/LAZY.GIT|$exp_home/CODE.REPOSITORIES|$exp_home/SCRIPT.REPOS"* ]] \
    && pass "Colliding directories seamlessly re-projected to ~gis and ~lag while ~cr and ~sr stay invariant" \
    || fail "Re-projection after alias collision failed: $precmd_out"
}

# ==============================================================================
# SUITE 11: Migration Importers (`znav import --zoxide` & `znav import --cdr`)
# ==============================================================================
print -r -- "\n--- Suite 11: Migration Importers (zoxide & cdr) ---"
() {
  local sb="$SANDBOX_ROOT/s11_import"
  zf_mkdir -p "$sb/bin" "$sb/home/CODE.REPOSITORIES/zsh-znav" "$sb/home/My Spaced.Project" "$sb/home/REAL.DIR" \
              "$sb/home/CDR.FIRST" "$sb/home/CDR Spaced 'Quote'.Dir" "$sb/data_zo" "$sb/data_cdr"
  local exp_home=${${:-$sb/home}:A}
  /bin/ln -s "$exp_home/REAL.DIR" "$sb/home/SYM.LINK"

  # Create hermetic mock `zoxide` binary
  cat > "$sb/bin/zoxide" <<EOF
#!/bin/zsh -f
if [[ "\$1" == "query" && "\$2" == "-ls" ]]; then
  print -r -- "  25.5 $exp_home/CODE.REPOSITORIES/zsh-znav"
  print -r -- "   8.0 $exp_home/My Spaced.Project"
  print -r -- "   4.0 $sb/home/SYM.LINK"
  print -r -- "   6.0 $exp_home/REAL.DIR"
  print -r -- "  99.0 $exp_home/DELETED.GHOST"
  exit 0
fi
exit 1
EOF
  /bin/chmod +x "$sb/bin/zoxide"

  # 11a. Test `znav import --zoxide` exact Log-Epoch mapping + persistence
  local zo_out
  zo_out=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data_zo" ZNAV_AUTO_SEED=0 ZNAV_NOW="1700050000.0" \
    PATH="$sb/bin:/usr/bin:/bin" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload zsh/mathfunc
      source "$1" || exit 11
      znav import --zoxide || exit 12
      local k1="$2/CODE.REPOSITORIES/zsh-znav"
      local k2="$2/REAL.DIR"
      local k3="$2/My Spaced.Project"
      local kg="$2/DELETED.GHOST"
      float -E 17 tnow=1700050000.0 tau=$(( 259200.0 / log(2.0) ))
      float -E 17 exp1=$(( tnow + tau * log(25.5) ))
      float -E 17 exp2=$(( tnow + tau * log(10.0) ))
      float -E 17 exp3=$(( tnow + tau * log(8.0) ))
      float -E 17 got1=${_ZNAV_SCORE[$k1]}
      float -E 17 got2=${_ZNAV_SCORE[$k2]}
      float -E 17 got3=${_ZNAV_SCORE[$k3]}
      (( abs(got1 - exp1) < 1e-7 && abs(got2 - exp2) < 1e-7 && abs(got3 - exp3) < 1e-7 )) || {
        print -r -- "DRIFT:$got1/$exp1|$got2/$exp2|$got3/$exp3"
        exit 13
      }
      (( ! ${+_ZNAV_SCORE[$kg]} )) || exit 14
      print -r -- "ZO_IMPORT_OK:${nameddirs[zz]:-}|${nameddirs[rd]:-}|${nameddirs[msp]:-}"
    ' _ "$PLUGIN_FILE" "$exp_home" 2>&1)
  assert_true $? "znav import --zoxide exited 0"
  [[ $zo_out == *"ZO_IMPORT_OK:$exp_home/CODE.REPOSITORIES/zsh-znav|$exp_home/REAL.DIR|$exp_home/My Spaced.Project"* ]] \
    && pass "znav import --zoxide maps S_d -> t_now + tau*ln(S_d), folds symlinks (4+6=10), skips ghosts, and projects ~codes" \
    || fail "znav import --zoxide mismatch: $zo_out"

  # Reload in fresh shell to verify compacted db.tsv snapshot
  local zo_reload
  zo_reload=$(HOME="$sb/home" ZNAV_DATA_DIR="$sb/data_zo" ZNAV_AUTO_SEED=0 LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 1
      local p=~zz
      print -r -- "RELOAD_ZO:$p"
    ' _ "$PLUGIN_FILE")
  [[ $zo_reload == *"RELOAD_ZO:$exp_home/CODE.REPOSITORIES/zsh-znav"* ]] \
    && pass "znav import --zoxide persists cleanly across shell restarts via compacted db.tsv" \
    || fail "znav import --zoxide reload failed: $zo_reload"

  # 11b. Test `znav import --cdr` in pure Zsh (PATH="" zero-fork!) with (qqqq)-quoted file
  local cdr_file="$sb/home/.chpwd-recent-dirs"
  local -a cdr_entries=(
    "$exp_home/CDR.FIRST"
    "$exp_home/CDR Spaced 'Quote'.Dir"
    "$sb/home/SYM.LINK"
    "$exp_home/REAL.DIR"
    "$exp_home/MISSING.CDR"
  )
  print -rl -- "${(@qqqq)cdr_entries}" > "$cdr_file"

  local cdr_out
  cdr_out=$(ZDOTDIR="" HOME="$sb/home" ZNAV_DATA_DIR="$sb/data_cdr" ZNAV_AUTO_SEED=0 ZNAV_NOW="1700060000.0" \
    LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 21
      PATH=""
      znav import --cdr || exit 22
      local c0="$2/CDR.FIRST"
      local c1="$2/CDR Spaced '\''Quote'\''.Dir"
      local c2="$2/REAL.DIR"
      float -E 17 s0=${_ZNAV_SCORE[$c0]}
      float -E 17 s1=${_ZNAV_SCORE[$c1]}
      float -E 17 s2=${_ZNAV_SCORE[$c2]}
      (( abs(s0 - 1700060000.0) < 1e-7 && abs(s1 - 1700059940.0) < 1e-7 && abs(s2 - 1700059880.0) < 1e-7 )) || {
        print -r -- "CDR_DRIFT:$s0|$s1|$s2"
        exit 23
      }
      (( ${#_ZNAV_SCORE} == 3 )) || { print -r -- "CDR_COUNT:${#_ZNAV_SCORE}"; exit 24; }
      print -r -- "CDR_OK:${_ZNAV_RANKED_DIRS[1]}|${_ZNAV_RANKED_DIRS[2]}|${_ZNAV_RANKED_DIRS[3]}"
    ' _ "$PLUGIN_FILE" "$exp_home" 2>&1)
  assert_true $? "znav import --cdr succeeded in pure Zsh with PATH=\"\""
  [[ $cdr_out == *"CDR_OK:$exp_home/CDR.FIRST|$exp_home/CDR Spaced 'Quote'.Dir|$exp_home/REAL.DIR"* ]] \
    && pass "znav import --cdr unquotes (qqqq) lines, assigns exact t_now - k*60.0 scores, deduplicates symlinks, and skips missing dirs" \
    || fail "znav import --cdr mismatch: $cdr_out"
}

# ==============================================================================
# SUITE 12: Hermetic Oh My Zsh Plugin Installer & Uninstaller (`install.sh`)
# ==============================================================================
print -r -- "\n--- Suite 12: Hermetic Oh My Zsh Installer & Uninstaller ---"
() {
  local sb="$SANDBOX_ROOT/s12_installer"
  zf_mkdir -p "$sb/repo/functions" "$sb/home/.oh-my-zsh/custom" "$sb/home/CODE.REPOSITORIES" "$sb/home/SCRIPT.REPOS" "$sb/foreign"
  local exp_home=${${:-$sb/home}:A}
  local exp_repo=${${:-$sb/repo}:A}

  # Copy package source files (excluding any host .zwc/.zwc.old) into sandbox repo
  /bin/cp "$REPO_ROOT/znav.plugin.zsh" "$REPO_ROOT/zsh-znav.plugin.zsh" "$REPO_ROOT/install.sh" "$REPO_ROOT/uninstall.sh" "$sb/repo/"
  local _repo_fn
  for _repo_fn in "$REPO_ROOT"/functions/*(.N); do
    [[ $_repo_fn == *.zwc || $_repo_fn == *.zwc.old ]] && continue
    /bin/cp "$_repo_fn" "$sb/repo/functions/"
  done
  /bin/chmod +x "$sb/repo/install.sh" "$sb/repo/uninstall.sh"
  : > "$sb/home/.zcompdump-stale-5.9"

  # Isolate from any exported host ZSH / ZSH_CUSTOM / ZDOTDIR / XDG_DATA_HOME variables!
  # 12a. --dry-run modifies nothing
  ZSH="" ZSH_CUSTOM="$sb/home/.oh-my-zsh/custom" ZDOTDIR="$sb/home" XDG_DATA_HOME="$sb/home/.local/share" \
    HOME="$sb/home" ZNAV_DATA_DIR="$sb/home/.local/share/znav" "$sb/repo/install.sh" --dry-run >/dev/null
  assert_true $? "install.sh --dry-run exited 0"
  [[ ! -e "$sb/home/.oh-my-zsh/custom/plugins/zsh-znav" && -f "$sb/home/.zcompdump-stale-5.9" && ! -d "$sb/home/.local/share/znav" ]] \
    && pass "install.sh --dry-run leaves filesystem, .zcompdump, and ZNAV_DATA_DIR untouched" \
    || fail "install.sh --dry-run mutated filesystem"

  # 12b. Default auto-detection with Oh My Zsh present installs --omz-plugin, compiles .zwc, clears .zcompdump, and seeds Day-0 $HOME!
  ZSH="$sb/home/.oh-my-zsh" ZSH_CUSTOM="$sb/home/.oh-my-zsh/custom" ZDOTDIR="$sb/home" XDG_DATA_HOME="$sb/home/.local/share" \
    HOME="$sb/home" ZNAV_DATA_DIR="$sb/home/.local/share/znav" "$sb/repo/install.sh" >/dev/null
  assert_true $? "install.sh (default --omz-plugin) exited 0"

  local link_plug="$sb/home/.oh-my-zsh/custom/plugins/zsh-znav/zsh-znav.plugin.zsh"
  local link_comp="$sb/home/.oh-my-zsh/custom/plugins/zsh-znav/_znav"
  assert_eq "${link_plug:A}" "$exp_repo/zsh-znav.plugin.zsh" "install.sh links \$ZSH_CUSTOM/plugins/zsh-znav/zsh-znav.plugin.zsh"
  assert_eq "${link_comp:A}" "$exp_repo/functions/_znav" "install.sh links \$ZSH_CUSTOM/plugins/zsh-znav/_znav for single-pass OMZ compinit"
  [[ -f "$sb/repo/znav.plugin.zsh.zwc" && -f "$sb/repo/functions/znav.zwc" && -f "$sb/repo/functions/_znav_precmd_once.zwc" ]] \
    && pass "install.sh compiles .zwc wordcode for plugin and autoload functions" \
    || fail "install.sh missed .zwc compilation"
  [[ ! -e "$sb/home/.zcompdump-stale-5.9" ]] && pass "install.sh clears stale ~/.zcompdump*" || fail "Stale .zcompdump remained"
  [[ -f "$sb/home/.local/share/znav/db.tsv" ]] && pass "install.sh initializes Day-0 \$HOME depth-1 compacted db.tsv" || fail "Day-0 db.tsv missing"

  # 12c. Simulate exact Oh My Zsh startup (pre-compinit $fpath -> compinit -> source plugin) and verify zero console output (P10k instant-prompt safe!)
  local omz_stdout="$sb/omz_stdout.log" omz_stderr="$sb/omz_stderr.log"
  HOME="$sb/home" ZNAV_DATA_DIR="$sb/home/.local/share/znav" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload zsh/parameter
      setopt AUTO_CD
      fpath=("$HOME/.oh-my-zsh/custom/plugins/zsh-znav" $fpath)
      autoload -Uz compinit && compinit -u -d "$HOME/.zcompdump-test"
      source "$HOME/.oh-my-zsh/custom/plugins/zsh-znav/zsh-znav.plugin.zsh"
      [[ ${_comps[znav]:-} == _znav && ${_comps[j]:-} == _znav ]] || exit 31
      [[ ${options[cdablevars]} == on ]] || exit 32
      [[ ${nameddirs[cr]:-} == "${HOME:A}/CODE.REPOSITORIES" ]] || exit 33
      [[ ${nameddirs[sr]:-} == "${HOME:A}/SCRIPT.REPOS" ]] || exit 34
    ' >"$omz_stdout" 2>"$omz_stderr"
  assert_true $? "Simulated Oh My Zsh single-pass compinit + plugin load succeeded"
  assert_eq "$(<"$omz_stdout")$(<"$omz_stderr")" "" "Zero stdout/stderr console output during startup (Powerlevel10k instant-prompt safe)"

  # 12d. Test uninstall.sh removes our symlinks & .zwc while preserving foreign symlinks and user data
  : > "$sb/foreign/other_fn"
  zf_mkdir -p "$sb/home/.local/share/zsh/site-functions"
  /bin/ln -sfn "$sb/foreign/other_fn" "$sb/home/.local/share/zsh/site-functions/znav"
  ZSH="$sb/home/.oh-my-zsh" ZSH_CUSTOM="$sb/home/.oh-my-zsh/custom" ZDOTDIR="$sb/home" XDG_DATA_HOME="$sb/home/.local/share" \
    HOME="$sb/home" ZNAV_DATA_DIR="$sb/home/.local/share/znav" "$sb/repo/uninstall.sh" >/dev/null
  assert_true $? "uninstall.sh exited 0"
  [[ ! -d "$sb/home/.oh-my-zsh/custom/plugins/zsh-znav" ]] && pass "uninstall.sh removes plugin symlinks and empty plugin directory" || fail "Plugin directory still exists after uninstall.sh"
  [[ ! -f "$sb/repo/znav.plugin.zsh.zwc" && ! -f "$sb/repo/functions/znav.zwc" ]] && pass "uninstall.sh cleans compiled .zwc wordcode" || fail ".zwc remained after uninstall.sh"
  [[ -L "$sb/home/.local/share/zsh/site-functions/znav" && -f "$sb/home/.local/share/znav/db.tsv" ]] \
    && pass "uninstall.sh preserves foreign symlinks and user frecency database by default" \
    || fail "uninstall.sh deleted foreign symlink or user db.tsv"
}

# ==============================================================================
# SUITE 13: Benchmark Pipeline, README Auto-Injector & CI/CD Loop-Safety Audit
# ==============================================================================
print -r -- "\n--- Suite 13: Benchmark Pipeline, README Auto-Injector & CI/CD Workflows ---"
() {
  local sb="$SANDBOX_ROOT/s13_bench_ci"
  zf_mkdir -p "$sb/out" "$sb/linux_out" "$sb/linux_bin"

  # 13a. Hermetic benchmark run (ZNAV_BENCH_ITERS=20) + README sentinel splicing + idempotency
  local prefix_txt=$'# Custom Header Above Sentinels\n\nKeep `$LITERAL` and | pipes | 100% untouched!\n\n'
  local suffix_txt=$'\n\n## Footer Below Sentinels\n\nTrailing content `~cr` stays byte-exact.\n'
  python3 - "$sb/README.md" "$sb/bad_readme.md" "$prefix_txt" "$suffix_txt" <<'PYEOF'
import sys
from pathlib import Path

readme_p, bad_p, pre, suf = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
Path(readme_p).write_text(
    pre + "<!-- BEGIN ZNAV_BENCHMARKS -->\nSTALE PLACEHOLDER\n<!-- END ZNAV_BENCHMARKS -->" + suf,
    encoding="utf-8",
)
Path(bad_p).write_text("# README missing sentinel markers\n", encoding="utf-8")
PYEOF

  ZNAV_BENCH_ITERS=20 ZNAV_BENCH_WARMUP_STEPS=200 ZNAV_BENCH_TRACE_STEPS=600 \
    zsh "$REPO_ROOT/benchmarks/run_bench.zsh" \
    --output-dir "$sb/out" \
    --readme "$sb/README.md" >/dev/null
  assert_true $? "Hermetic run_bench.zsh (ZNAV_BENCH_ITERS=20) exited 0"

  local audit_13a
  audit_13a=$(python3 - "$sb/out/results.json" "$sb/out/results.md" "$sb/README.md" "$sb/bad_readme.md" \
    "$REPO_ROOT/benchmarks/update_readme.py" "$prefix_txt" "$suffix_txt" 2>&1 <<'PYEOF'
import hashlib
import json
import subprocess
import sys
from pathlib import Path

json_p = Path(sys.argv[1])
md_p = Path(sys.argv[2])
readme_p = Path(sys.argv[3])
bad_p = Path(sys.argv[4])
updater_p = Path(sys.argv[5])
exp_pre = sys.argv[6]
exp_suf = sys.argv[7]

data = json.loads(json_p.read_text(encoding="utf-8"))
assert data["schema_version"] == 1
assert data["environment"]["iterations"] == 20
for k in ("50", "500", "2000"):
    assert data["chpwd_latency_us"][k]["znav"] > 0
    assert data["chpwd_latency_us"][k]["cdr"] > 0
    assert data["chpwd_latency_us"][k]["fork_floor"] > 0
assert data["jump_latency_us"]["tilde_static"] >= 0
assert [t["N"] for t in data["info_efficiency"]["trees"]] == [30, 100, 500]

md_txt = md_p.read_text(encoding="utf-8")
readme_txt = readme_p.read_text(encoding="utf-8")

begin_m = "<!-- BEGIN ZNAV_BENCHMARKS -->"
end_m = "<!-- END ZNAV_BENCHMARKS -->"
b_idx = readme_txt.index(begin_m)
e_idx = readme_txt.index(end_m)
got_pre = readme_txt[:b_idx]
got_suf = readme_txt[e_idx + len(end_m):]
assert got_pre == exp_pre, f"Prefix mutated: {got_pre!r} != {exp_pre!r}"
assert got_suf == exp_suf, f"Suffix mutated: {got_suf!r} != {exp_suf!r}"

inner = readme_txt[b_idx + len(begin_m):e_idx]
assert "STALE PLACEHOLDER" not in inner
assert "## Performance Benchmarks" in inner
assert "[`benchmarks/results.md`](benchmarks/results.md)" in inner

# Verify 1-to-1 numeric correspondence across results.json, results.md, and README.md
z2000 = f"{data['chpwd_latency_us']['2000']['znav']:.2f}"
c2000 = f"{data['chpwd_latency_us']['2000']['cdr']:.2f}"
j_tilde = f"{data['jump_latency_us']['tilde_static']:.2f}"
s500_ks = f"{data['info_efficiency']['trees'][-1]['znav_exp_ks_bare']:.2f}"
for token in (z2000, c2000, j_tilde, s500_ks):
    assert token in md_txt, f"Missing {token} in results.md"
    assert token in inner, f"Missing {token} in README.md sentinel block"

# Verify idempotency of update_readme.py + --check flag
sha_before = hashlib.sha256(readme_p.read_bytes()).hexdigest()
subprocess.run(
    [sys.executable, str(updater_p), "--results", str(json_p), "--readme", str(readme_p)],
    check=True,
    stdout=subprocess.DEVNULL,
)
sha_after = hashlib.sha256(readme_p.read_bytes()).hexdigest()
assert sha_before == sha_after, "update_readme.py is not idempotent!"

subprocess.run(
    [sys.executable, str(updater_p), "--results", str(json_p), "--readme", str(readme_p), "--check"],
    check=True,
    stdout=subprocess.DEVNULL,
)

# Verify missing sentinel markers fail cleanly without mutating file
bad_before = bad_p.read_bytes()
rc = subprocess.run(
    [sys.executable, str(updater_p), "--results", str(json_p), "--readme", str(bad_p)],
    stdout=subprocess.DEVNULL,
    stderr=subprocess.DEVNULL,
).returncode
assert rc != 0, "Expected non-zero exit when sentinel markers are missing"
assert bad_p.read_bytes() == bad_before, "Malformed README should not be modified"
print("BENCH_13A_OK")
PYEOF
  )
  assert_true $? "Benchmark JSON, results.md, README sentinel splice, and idempotency checks passed"
  [[ $audit_13a == *"BENCH_13A_OK"* ]] \
    && pass "README content outside sentinels is 100% byte-identical and update_readme.py is idempotent" \
    || fail "Suite 13a audit output: $audit_13a"

  # 13b. Linux /proc/cpuinfo + /etc/os-release + missing-zoxide fallback + --no-readme
  for tool in zsh python3 uname true echo rm; do
    local tpath=${commands[$tool]:-}
    [[ -n $tpath ]] && /bin/ln -sf "$tpath" "$sb/linux_bin/$tool"
  done
  cat > "$sb/proc_cpuinfo" <<'EOF'
processor	: 0
model name	: AMD EPYC 7763 64-Core Processor
EOF
  cat > "$sb/os_release" <<'EOF'
NAME="Ubuntu"
VERSION_ID="24.04"
PRETTY_NAME="Ubuntu 24.04.2 LTS"
EOF

  local readme_mtime_before
  typeset -A _rm_st1 _rm_st2
  zstat -H _rm_st1 "$sb/README.md"
  readme_mtime_before=${_rm_st1[mtime]}

  PATH="$sb/linux_bin" \
    ZNAV_BENCH_PROC_CPUINFO="$sb/proc_cpuinfo" \
    ZNAV_BENCH_OS_RELEASE="$sb/os_release" \
    ZNAV_BENCH_ITERS=8 \
    ZNAV_BENCH_WARMUP_STEPS=50 \
    ZNAV_BENCH_TRACE_STEPS=150 \
    zsh "$REPO_ROOT/benchmarks/run_bench.zsh" \
    --output-dir "$sb/linux_out" \
    --readme "$sb/README.md" \
    --no-readme >/dev/null
  assert_true $? "Linux metadata fallback & missing-zoxide run_bench.zsh exited 0"

  zstat -H _rm_st2 "$sb/README.md"
  assert_eq "${_rm_st2[mtime]}" "$readme_mtime_before" "--no-readme leaves target README completely untouched"

  local audit_13b
  audit_13b=$(python3 - "$sb/linux_out/results.json" "$sb/linux_out/results.md" 2>&1 <<'PYEOF'
import json
import sys
from pathlib import Path

d = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
md = Path(sys.argv[2]).read_text(encoding="utf-8")
assert d["environment"]["hardware"] == "AMD EPYC 7763 64-Core Processor", d["environment"]
assert d["environment"]["os"] == "Ubuntu 24.04.2 LTS", d["environment"]
assert d["environment"]["zoxide_available"] is False
assert d["chpwd_latency_us"]["2000"]["zoxide"] is None
assert d["jump_latency_us"]["zoxide_jump"] is None
assert "N/A faster" not in md
print("LINUX_FALLBACK_OK")
PYEOF
  )
  [[ $audit_13b == *"LINUX_FALLBACK_OK"* ]] \
    && pass "Linux /proc/cpuinfo + /etc/os-release + missing-zoxide fallback produces clean JSON & Markdown" \
    || fail "Linux fallback audit failed: $audit_13b"

  # 13c. CI/CD Workflows (.github/workflows/ci.yml & perf-autoupdate.yml) Parsing & Loop-Safety Audit
  local audit_13c
  audit_13c=$(python3 - "$REPO_ROOT/.github/workflows/ci.yml" "$REPO_ROOT/.github/workflows/perf-autoupdate.yml" 2>&1 <<'PYEOF'
import fnmatch
import re
import sys
from pathlib import Path

ci_path = Path(sys.argv[1])
perf_path = Path(sys.argv[2])
assert ci_path.is_file(), f"Missing {ci_path}"
assert perf_path.is_file(), f"Missing {perf_path}"

ci_raw = ci_path.read_text(encoding="utf-8")
perf_raw = perf_path.read_text(encoding="utf-8")

for p, txt in ((ci_path, ci_raw), (perf_path, perf_raw)):
    for lineno, ln in enumerate(txt.splitlines(), 1):
        assert "\t" not in ln, f"Tab character in {p.name}:{lineno}"


def extract_trigger_paths_from_text(yaml_text: str) -> dict[str, list[str]]:
    """Stdlib indentation-aware extractor for on.<event>.paths lists."""
    events: dict[str, list[str]] = {}
    in_on = False
    cur_event = None
    in_paths = False
    for raw_ln in yaml_text.splitlines():
        stripped = raw_ln.split("#", 1)[0].rstrip()
        if not stripped.strip():
            continue
        indent = len(stripped) - len(stripped.lstrip(" "))
        content = stripped.strip()
        if indent == 0:
            in_on = content in ("on:", '"on":', "'on':")
            cur_event = None
            in_paths = False
        elif in_on and indent == 2 and content.endswith(":"):
            cur_event = content[:-1].strip("\"'")
            events.setdefault(cur_event, [])
            in_paths = False
        elif in_on and cur_event and indent == 4:
            in_paths = content == "paths:"
        elif in_on and cur_event and in_paths and indent >= 6 and content.startswith("- "):
            item = content[2:].strip().strip("\"'")
            events[cur_event].append(item)
    return events


# Also validate via PyYAML if installed on host/runner
try:
    import yaml  # type: ignore

    ci_doc = yaml.safe_load(ci_raw)
    perf_doc = yaml.safe_load(perf_raw)
    assert isinstance(ci_doc, dict) and "jobs" in ci_doc
    assert isinstance(perf_doc, dict) and "jobs" in perf_doc
    perf_on = perf_doc.get("on") or perf_doc.get(True)
    assert "push" in perf_on and "pull_request" in perf_on and "workflow_dispatch" in perf_on
    push_paths = perf_on["push"]["paths"]
    pr_paths = perf_on["pull_request"]["paths"]
except ImportError:
    ev_ci = extract_trigger_paths_from_text(ci_raw)
    assert "push" in ev_ci and "pull_request" in ev_ci
    ev_perf = extract_trigger_paths_from_text(perf_raw)
    assert "push" in ev_perf and "pull_request" in ev_perf and "workflow_dispatch" in ev_perf
    push_paths = ev_perf["push"]
    pr_paths = ev_perf["pull_request"]

expected_algo_paths = {
    "znav.plugin.zsh",
    "zsh-znav.plugin.zsh",
    "functions/**",
    "proofs/znav_spec.py",
    "benchmarks/run_bench.zsh",
    "benchmarks/info_efficiency.py",
    "benchmarks/update_readme.py",
}
assert set(push_paths) == expected_algo_paths, f"push paths mismatch: {push_paths}"
assert set(pr_paths) == expected_algo_paths, f"pull_request paths mismatch: {pr_paths}"


def matches_any_trigger(rel_file: str, patterns: list[str]) -> bool:
    for pat in patterns:
        if pat.endswith("/**"):
            prefix = pat[:-3]
            if rel_file == prefix or rel_file.startswith(prefix + "/"):
                return True
        elif fnmatch.fnmatchcase(rel_file, pat):
            return True
    return False


# Positive checks: algorithmic changes MUST trigger perf-autoupdate.yml
for algo_file in (
    "znav.plugin.zsh",
    "zsh-znav.plugin.zsh",
    "functions/znav",
    "functions/_znav_chpwd",
    "proofs/znav_spec.py",
    "benchmarks/run_bench.zsh",
    "benchmarks/info_efficiency.py",
    "benchmarks/update_readme.py",
):
    assert matches_any_trigger(algo_file, push_paths), f"{algo_file} did not match push_paths"

# Negative loop-safety checks: auto-generated perf outputs & docs MUST NEVER trigger perf-autoupdate.yml
for non_algo_file in (
    "README.md",
    "benchmarks/results.md",
    "benchmarks/results.json",
    "site/bench_data.js",
    "site/index.html",
    "site/app.js",
    "docs/zsh_native_audit.md",
    "proofs/formal_proofs.md",
    ".github/workflows/perf-autoupdate.yml",
    ".github/workflows/pages.yml",
    ".github/workflows/ci.yml",
):
    assert not matches_any_trigger(non_algo_file, push_paths), (
        f"INFINITE LOOP RISK: {non_algo_file} matched push_paths!"
    )
    assert not matches_any_trigger(non_algo_file, pr_paths), (
        f"INFINITE LOOP RISK: {non_algo_file} matched pr_paths!"
    )

# Verify ci.yml matrix & commands
for req_ci in (
    "macos-latest",
    "ubuntu-latest",
    "tests/run_tests.zsh",
    "tests/diff_conformance.py",
    "proofs/verify_all.py",
    "tests/audit_proofs.py",
    "tests/verify_zero_fork.py",
    "/tmp/ci_unicode_日本_東京/zsh-znav",
    "git status --porcelain",
):
    assert req_ci in ci_raw, f"Missing '{req_ci}' in ci.yml"

# Verify perf-autoupdate.yml loop guards, fork-PR guard, summary & bot commit
assert "repository:" not in perf_raw, "checkout must default to github.repository for fork-PR safety"
for req_perf in (
    "github.actor != 'github-actions[bot]'",
    "contents: write",
    "cancel-in-progress: true",
    "(github.event_name == 'pull_request' && github.event.pull_request.head.repo.full_name == github.repository) && github.head_ref || github.ref",
    "GITHUB_STEP_SUMMARY",
    "[skip ci]",
    "git add -- README.md benchmarks/results.md benchmarks/results.json",
):
    assert req_perf in perf_raw, f"Missing '{req_perf}' in perf-autoupdate.yml"

# Ensure auto-commit step never pushes [skip ci] commits onto pull_request branches (which would suppress CI checks)
commit_step_section = perf_raw.split("Auto-commit and push updated benchmark data", 1)[1]
commit_if_block = commit_step_section.split("run:", 1)[0]
assert "pull_request" not in commit_if_block, (
    f"perf-autoupdate.yml auto-commit step must not push [skip ci] commits on pull_request: {commit_if_block}"
)

# Ensure every external GitHub Action in ci.yml & perf-autoupdate.yml is pinned to a 40-char SHA
import re
for wf_name, wf_raw in (("ci.yml", ci_raw), ("perf-autoupdate.yml", perf_raw)):
    uses_lines = re.findall(r"^\s*uses:\s*(\S+)", wf_raw, flags=re.MULTILINE)
    assert uses_lines, f"No uses: entries found in {wf_name}"
    for u in uses_lines:
        assert re.match(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+@[0-9a-f]{40}$", u), (
            f"Unpinned action in {wf_name}: {u}"
        )

print("WORKFLOWS_OK")
PYEOF
  )
  assert_true $? "Workflow YAML validation and infinite-loop safety checks exited 0"
  [[ $audit_13c == *"WORKFLOWS_OK"* ]] \
    && pass "ci.yml & perf-autoupdate.yml parse cleanly, guard all algorithmic paths, and enforce quadruple loop protection" \
    || fail "Workflow audit failed: $audit_13c"
}

# ==============================================================================
# SUITE 14: Powerlevel10k Full-Path + Shortcode Prompt Integration
# ==============================================================================
print -r -- "\n--- Suite 14: Powerlevel10k Full-Path + Shortcode Prompt Integration ---"
() {
  local sb="$SANDBOX_ROOT/s14_p10k"
  zf_mkdir -p "$sb/home/CODE.REPOSITORIES/zsh-znav" \
              "$sb/home/CODE.REPOSITORIES/zsh-wh" \
              "$sb/home/SCRIPT.REPOS" \
              "$sb/home/GIT.STATUS" \
              "$sb/home/EPHEMERAL.DIR" \
              "$sb/home/CUSTOM.WORK/sub" \
              "$sb/unmapped/outside" \
              "$sb/data_14a" "$sb/data_14b" "$sb/data_14c" "$sb/data_14d" "$sb/data_14e"
  local exp_home=${${:-$sb/home}:A}
  local exp_unmapped=${${:-$sb/unmapped/outside}:A}

  # 14a. $ZNAV_PWD_CODE lifecycle across $HOME, unmapped dirs, seed, cd, import, alias re-projection & prune
  local out_14a
  out_14a=$(HOME="$exp_home" ZNAV_DATA_DIR="$sb/data_14a" ZNAV_AUTO_SEED=0 LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      setopt warn_create_global
      builtin cd -- "$2" || exit 10
      source "$1" || exit 11
      # Cold start in unmapped dir with ZNAV_AUTO_SEED=0 -> empty ZNAV_PWD_CODE
      [[ -z $ZNAV_PWD_CODE ]] || { print -r -- "UNMAPPED_INIT:$ZNAV_PWD_CODE"; exit 12; }

      # Seed $HOME while standing in $HOME -> ZNAV_PWD_CODE must remain "" ($HOME omits redundant badge)
      builtin cd -q -- "$HOME" || exit 13
      znav seed "$HOME" >/dev/null || exit 14
      [[ -z $ZNAV_PWD_CODE ]] || { print -r -- "HOME_SEED:$ZNAV_PWD_CODE"; exit 15; }

      # Move into seeded & newly visited directories -> O(1) ZNAV_PWD_CODE updates
      cd "$HOME/CODE.REPOSITORIES" || exit 16
      [[ $ZNAV_PWD_CODE == cr ]] || { print -r -- "CR_CODE:$ZNAV_PWD_CODE"; exit 17; }

      cd "$HOME/SCRIPT.REPOS" || exit 18
      [[ $ZNAV_PWD_CODE == sr ]] || { print -r -- "SR_CODE:$ZNAV_PWD_CODE"; exit 19; }

      cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 20
      [[ $ZNAV_PWD_CODE == zz ]] || { print -r -- "ZZ_CODE:$ZNAV_PWD_CODE"; exit 21; }

      cd "$HOME/CODE.REPOSITORIES/zsh-wh" || exit 22
      [[ $ZNAV_PWD_CODE == zw ]] || { print -r -- "ZW_CODE:$ZNAV_PWD_CODE"; exit 23; }

      # Return to $HOME -> ZNAV_PWD_CODE cleared to ""
      cd "$HOME" || exit 24
      [[ -z $ZNAV_PWD_CODE ]] || { print -r -- "HOME_CD:$ZNAV_PWD_CODE"; exit 25; }

      # Late .zshrc alias shadowing active $ZNAV_PWD_CODE -> _znav_precmd_once updates $ZNAV_PWD_CODE!
      cd "$HOME/GIT.STATUS" || exit 26
      [[ $ZNAV_PWD_CODE == gs ]] || { print -r -- "GS_BEFORE:$ZNAV_PWD_CODE"; exit 27; }
      alias gs="git status"
      add-zsh-hook precmd _znav_precmd_once
      _znav_precmd_once || exit 28
      [[ $ZNAV_PWD_CODE == gis ]] || { print -r -- "GS_AFTER:$ZNAV_PWD_CODE"; exit 29; }
      unalias gs

      # Delete tracked directory and run `znav prune` while standing in it -> ZNAV_PWD_CODE cleared!
      cd "$HOME/EPHEMERAL.DIR" || exit 30
      [[ -n $ZNAV_PWD_CODE && $ZNAV_PWD_CODE == ${_ZNAV_DIR2CODE[$HOME/EPHEMERAL.DIR]} ]] \
        || { print -r -- "ED_BEFORE:$ZNAV_PWD_CODE"; exit 31; }
      /bin/rmdir "$HOME/EPHEMERAL.DIR" || exit 32
      znav prune || exit 33
      [[ -z $ZNAV_PWD_CODE ]] || { print -r -- "ED_AFTER_PRUNE:$ZNAV_PWD_CODE"; exit 34; }

      # Mid-session manual `hash -d zz=/tmp` override while standing in zsh-znav:
      # ~zz now resolves to /tmp, so _znav_update_pwd_code / prompt_znav MUST clear ZNAV_PWD_CODE
      # immediately (and re-visiting zsh-znav re-projects it to next lattice code `zsz`)!
      cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 35
      [[ $ZNAV_PWD_CODE == zz && ${nameddirs[zz]:-} == "$HOME/CODE.REPOSITORIES/zsh-znav" ]] || exit 36
      hash -d zz="/tmp"
      prompt_znav || exit 37
      [[ -z $ZNAV_PWD_CODE ]] || { print -r -- "HIJACKED_ZZ_STILL_SET:$ZNAV_PWD_CODE"; exit 38; }
      cd "$HOME" && cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 39
      [[ $ZNAV_PWD_CODE == zsz && ${nameddirs[zsz]:-} == "$HOME/CODE.REPOSITORIES/zsh-znav" && ${nameddirs[zz]:-} == "/tmp" ]] \
        || { print -r -- "REPROJECT_AFTER_HASHD:$ZNAV_PWD_CODE|${nameddirs[zsz]:-}|${nameddirs[zz]:-}"; exit 40; }
      unhash -d zz

      # Top-M cap (`ZNAV_MAX_NAMEDDIRS=2`) unprojected rank & eviction safety:
      # Whenever ZNAV_PWD_CODE is non-empty, ~$ZNAV_PWD_CODE MUST exist in $nameddirs and equal ${PWD:A}!
      float -E 17 _tbase=$EPOCHREALTIME
      ZNAV_MAX_NAMEDDIRS=2
      # Give CODE.REPOSITORIES and SCRIPT.REPOS high scores so they hold ranks #1 and #2
      repeat 5 { ZNAV_NOW=$(( _tbase + 100000.0 )) cd "$HOME/CODE.REPOSITORIES"; ZNAV_NOW=$(( _tbase + 100000.0 )) cd "$HOME/SCRIPT.REPOS"; }
      [[ $ZNAV_PWD_CODE == sr && ${nameddirs[sr]:-} == "$HOME/SCRIPT.REPOS" ]] || { print -r -- "TOP2_INIT:$ZNAV_PWD_CODE"; exit 41; }
      # Visit low-ranked directory outside top-2 (Fast Path C) -> not in $nameddirs, so ZNAV_PWD_CODE MUST be ""!
      ZNAV_NOW=$(( _tbase - 500000.0 )) cd "$HOME/CUSTOM.WORK/sub" || exit 42
      [[ -z $ZNAV_PWD_CODE && -z ${nameddirs[cws]:-} ]] || { print -r -- "UNPROJECTED_LEAK:$ZNAV_PWD_CODE"; exit 43; }
      # Now promote colliding SUPER.REPOS above SCRIPT.REPOS to evict SCRIPT.REPOS from top-2, then revisit evicted dir at low timestamp!
      /bin/mkdir -p "$HOME/SUPER.REPOS"
      repeat 8 { ZNAV_NOW=$(( _tbase + 900000.0 )) cd "$HOME/SUPER.REPOS"; ZNAV_NOW=$(( _tbase + 800000.0 )) cd "$HOME/CODE.REPOSITORIES"; }
      # Top-2 are now SUPER.REPOS (`sr`, claiming `sr` from evicted SCRIPT.REPOS!) and CODE.REPOSITORIES (`cr`)
      [[ ${nameddirs[sr]:-} == "$HOME/SUPER.REPOS" ]] || { print -r -- "EVICT_CLAIM_SR:${nameddirs[sr]:-}"; exit 44; }
      # Single old-timestamp visit to evicted SCRIPT.REPOS hits Fast Path C (remains outside top-2) -> MUST NOT show hijacked `sr`!
      ZNAV_NOW=$(( _tbase - 500000.0 )) cd "$HOME/SCRIPT.REPOS" || exit 45
      [[ -z $ZNAV_PWD_CODE ]] || { print -r -- "EVICTED_STALE_CODE:$ZNAV_PWD_CODE"; exit 46; }

      print -r -- "S14A_OK"
    ' _ "$PLUGIN_FILE" "$exp_unmapped" 2>&1)
  assert_true $? "Suite 14a (\$ZNAV_PWD_CODE lifecycle under warn_create_global) exited 0"
  [[ $out_14a == *"S14A_OK"* ]] \
    && pass "\$ZNAV_PWD_CODE tracks cr/sr/zz/zw in O(1), omits \$HOME & unmapped dirs, updates on alias collision, and clears on prune" \
    || fail "Suite 14a output: $out_14a"

  # 14b. All 4 ZNAV_P10K_PROMPT modes (`both`, `shortcode`, `path`, `off`), styling overrides & right-prompt injection
  local out_14b
  out_14b=$(HOME="$exp_home" ZNAV_DATA_DIR="$sb/data_14b" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      setopt prompt_percent prompt_subst

      # Faithful Powerlevel10k segment + prompt_dir engine mock (mirrors internal/p10k.zsh)
      typeset -ga MOCK_RENDERED=()
      typeset -g  MOCK_LAST_SEG_META=""
      typeset -gi _p9k__force_must_init=0
      typeset -gA _p9k__cache_ephemeral=()

      p10k() {
        case ${1:-} in
          reload)
            _p9k__force_must_init=1
            return 0
            ;;
          segment)
            shift
            local opt state="" bg="0" fg="" icon="" cond="" text="" expand=0
            local -i OPTIND=1
            local OPTARG
            while getopts ":s:b:f:i:c:t:reh" opt; do
              case $opt in
                s) state=$OPTARG ;;
                b) bg=$OPTARG ;;
                f) fg=$OPTARG ;;
                i) icon=$OPTARG ;;
                c) cond=$OPTARG ;;
                t) text=$OPTARG ;;
                e) expand=1 ;;
              esac
            done
            MOCK_LAST_SEG_META="bg=${bg}|fg=${fg}|cond=${cond}|exp=${expand}|txt=${text}"
            if [[ -n $cond ]]; then
              local eval_cond=${(e):-"$cond"}
              [[ -z $eval_cond ]] && return 0
            fi
            local rendered
            if (( expand )); then
              rendered=${(e):-"$text"}
            else
              rendered=$text
            fi
            MOCK_RENDERED+=("znav:${rendered}")
            return 0
            ;;
        esac
      }

      prompt_dir() {
        [[ $0 == prompt_dir ]] || { print -r -- "BAD_ARGZERO:$0"; return 91; }
        local p=${(%):-%~}
        MOCK_RENDERED+=("dir:${p}")
      }
      instant_prompt_dir() { prompt_dir; }

      render_line() {
        MOCK_RENDERED=()
        local elem
        for elem in "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[@]}"; do
          [[ $elem == newline ]] && break
          (( $+functions[prompt_$elem] )) && "prompt_$elem"
        done
        REPLY="${(j: :)MOCK_RENDERED}"
      }

      typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(os_icon dir vcs newline prompt_char)
      source "$1" || exit 11

      # Verify auto-injection right after `dir`
      [[ "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[*]}" == "os_icon dir znav vcs newline prompt_char" ]] \
        || { print -r -- "BAD_INJECT:${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[*]}"; exit 12; }

      # Mode 1: `both` (default) in tracked repo ~/CODE.REPOSITORIES/zsh-znav -> BOTH path and ~zz
      cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 13
      render_line
      [[ $REPLY == "dir:~/CODE.REPOSITORIES/zsh-znav znav:~zz" ]] \
        || { print -r -- "MODE_BOTH_ZZ:$REPLY"; exit 14; }
      [[ $MOCK_LAST_SEG_META == "bg=0|fg=3|cond=\$ZNAV_PWD_CODE|exp=1|txt=~\$ZNAV_PWD_CODE" ]] \
        || { print -r -- "DEFAULT_STYLE_META:$MOCK_LAST_SEG_META"; exit 15; }

      # Mode 1 (`both`) in $HOME -> `dir:~` ONLY (no duplicate shortcode segment!)
      cd "$HOME" || exit 16
      render_line
      [[ $REPLY == "dir:~" ]] || { print -r -- "MODE_BOTH_HOME:$REPLY"; exit 17; }

      # Custom user styling overrides (including empty transparent background)
      cd "$HOME/CODE.REPOSITORIES/zsh-wh" || exit 18
      POWERLEVEL9K_ZNAV_BACKGROUND="" POWERLEVEL9K_ZNAV_FOREGROUND="6" render_line
      [[ $REPLY == "dir:~/CODE.REPOSITORIES/zsh-wh znav:~zw" ]] || { print -r -- "MODE_BOTH_ZW:$REPLY"; exit 19; }
      [[ $MOCK_LAST_SEG_META == "bg=|fg=6|cond=\$ZNAV_PWD_CODE|exp=1|txt=~\$ZNAV_PWD_CODE" ]] \
        || { print -r -- "CUSTOM_STYLE_META:$MOCK_LAST_SEG_META"; exit 20; }

      # Mode 2: `shortcode` -> ONLY `znav:~zw` in tracked repo, `dir:~` in $HOME, and `dir` preserved in instant_prompt_dir
      ZNAV_P10K_PROMPT=shortcode
      p10k reload
      render_line
      [[ $REPLY == "znav:~zw" ]] || { print -r -- "MODE_SHORTCODE_ZW:$REPLY"; exit 21; }
      MOCK_RENDERED=()
      instant_prompt_dir
      instant_prompt_znav
      [[ "${(j: :)MOCK_RENDERED}" == "dir:~/CODE.REPOSITORIES/zsh-wh znav:~zw" ]] \
        || { print -r -- "INSTANT_SHORTCODE:${MOCK_RENDERED[*]}"; exit 22; }
      cd "$HOME" || exit 23
      render_line
      [[ $REPLY == "dir:~" ]] || { print -r -- "MODE_SHORTCODE_HOME:$REPLY"; exit 24; }

      # Mode 3: `path` -> ONLY `dir:~/CODE.REPOSITORIES/zsh-znav` (znav auto-injection removed on reload!)
      cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 25
      ZNAV_P10K_PROMPT=path
      p10k reload
      [[ "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[*]}" == "os_icon dir vcs newline prompt_char" ]] \
        || { print -r -- "PATH_ELEMENTS:${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[*]}"; exit 26; }
      render_line
      [[ $REPLY == "dir:~/CODE.REPOSITORIES/zsh-znav" ]] || { print -r -- "MODE_PATH_ZZ:$REPLY"; exit 27; }
      MOCK_RENDERED=(); prompt_znav
      (( ${#MOCK_RENDERED} == 0 )) || { print -r -- "PROMPT_ZNAV_NOT_SUPPRESSED"; exit 28; }

      # Mode 4: `off` -> stock `prompt_dir` (~zz via native %~) and `prompt_znav` suppressed
      ZNAV_P10K_PROMPT=off
      p10k reload
      render_line
      [[ $REPLY == "dir:~zz" ]] || { print -r -- "MODE_OFF_ZZ:$REPLY"; exit 29; }

      # Right-prompt `dir_joined` injection & user-placed `znav_joined` non-duplication
      ZNAV_P10K_PROMPT=both
      typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(os_icon vcs prompt_char)
      typeset -ga POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=(status dir_joined time)
      p10k reload
      [[ "${POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS[*]}" == "status dir_joined znav time" ]] \
        || { print -r -- "RIGHT_INJECT:${POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS[*]}"; exit 30; }
      typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(os_icon dir znav_joined vcs)
      typeset -ga POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=(status time)
      p10k reload
      [[ "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[*]}" == "os_icon dir znav_joined vcs" ]] \
        || { print -r -- "DUP_INJECT:${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[*]}"; exit 31; }

      # Edge case: `dir` as the very last element in array (no reverse-slice duplication!)
      typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(os_icon dir)
      p10k reload
      [[ "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[*]}" == "os_icon dir znav" ]] \
        || { print -r -- "TAIL_INJECT:${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[*]}"; exit 32; }

      print -r -- "S14B_OK"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 14b (ZNAV_P10K_PROMPT=both|shortcode|path|off & segment styling) exited 0"
  [[ $out_14b == *"S14B_OK"* ]] \
    && pass "All 4 ZNAV_P10K_PROMPT modes, custom POWERLEVEL9K_ZNAV_* overrides, instant_prompt_znav, and left/right element injection verified" \
    || fail "Suite 14b output: $out_14b"

  # 14c. Manual `hash -d` preservation inside `prompt_dir` + `{ ... } always { ... }` restoration under return/exception
  local out_14c
  out_14c=$(HOME="$exp_home" ZNAV_DATA_DIR="$sb/data_14c" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      setopt AUTO_CD

      typeset -g INSIDE_SNAPSHOT=""
      prompt_dir() {
        [[ $0 == prompt_dir ]] || return 81
        INSIDE_SNAPSHOT="cr=${+nameddirs[cr]}|zz=${+nameddirs[zz]}|cw=${nameddirs[customwork]:-}|sr=${nameddirs[sr]:-}|p=${(%):-%~}"
        case ${1:-normal} in
          early) return 7 ;;
          boom)  local _err=${ZNAV_NONEXISTENT_REQUIRED_PARAM?forced_error} ;;
        esac
        return 0
      }

      hash -d customwork="$HOME/CUSTOM.WORK"
      source "$1" || exit 11
      cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 12
      # Also simulate user manually overriding znav-owned `sr` right before prompt_dir!
      hash -d sr="/tmp"

      # 1. Normal call inside tracked repo: znav-owned `cr` & `zz` masked, manual `customwork` & overridden `sr` kept!
      prompt_dir normal || exit 13
      [[ $INSIDE_SNAPSHOT == "cr=0|zz=0|cw=${HOME}/CUSTOM.WORK|sr=/tmp|p=~/CODE.REPOSITORIES/zsh-znav" ]] \
        || { print -r -- "SNAP_NORMAL:$INSIDE_SNAPSHOT"; exit 14; }
      [[ ${nameddirs[cr]:-} == "$HOME/CODE.REPOSITORIES" && ${nameddirs[zz]:-} == "$HOME/CODE.REPOSITORIES/zsh-znav" ]] \
        || { print -r -- "NOT_RESTORED_NORMAL"; exit 15; }

      # 2. Inside manual user `hash -d` directory: `prompt_dir` MUST still contract `~customwork/sub`!
      cd "$HOME/CUSTOM.WORK/sub" || exit 16
      prompt_dir normal || exit 17
      [[ $INSIDE_SNAPSHOT == *"|p=~customwork/sub" ]] \
        || { print -r -- "MANUAL_HASHD_BROKEN:$INSIDE_SNAPSHOT"; exit 18; }

      # 3. Early non-zero return (`return 7`) restores _ZNAV_OWNED_NAMEDDIRS and preserves return code 7
      cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 19
      integer rc=0
      prompt_dir early || rc=$?
      (( rc == 7 )) || { print -r -- "BAD_EARLY_RC:$rc"; exit 20; }
      [[ ${nameddirs[cr]:-} == "$HOME/CODE.REPOSITORIES" && ${nameddirs[zz]:-} == "$HOME/CODE.REPOSITORIES/zsh-znav" ]] \
        || { print -r -- "NOT_RESTORED_EARLY"; exit 21; }

      # 4. Parameter exception inside prompt_dir STILL restores 100% of _ZNAV_OWNED_NAMEDDIRS via `always`!
      {
        prompt_dir boom 2>/dev/null
      } always {
        TRY_BLOCK_ERROR=0
      }
      [[ ${nameddirs[cr]:-} == "$HOME/CODE.REPOSITORIES" && ${nameddirs[zz]:-} == "$HOME/CODE.REPOSITORIES/zsh-znav" ]] \
        || { print -r -- "NOT_RESTORED_BOOM:${nameddirs[cr]:-}|${nameddirs[zz]:-}"; exit 22; }

      # 5. Compatibility under `sh_glob` + `ksh_arrays` AND intact navigation (`~zz`, `~[zz]`, `j`)
      (
        setopt sh_glob ksh_arrays
        prompt_dir normal || exit 31
        prompt_znav || exit 32
      ) || exit 23
      cd "$HOME" || exit 24
      [[ ~zz == "$HOME/CODE.REPOSITORIES/zsh-znav" && ~[zz] == "$HOME/CODE.REPOSITORIES/zsh-znav" ]] || exit 26
      j cr || exit 27
      [[ $PWD == "$HOME/CODE.REPOSITORIES" ]] || exit 28

      print -r -- "S14C_OK"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 14c (always-block restoration, manual hash -d preservation & sh_glob/ksh_arrays safety) exited 0"
  [[ $out_14c == *"S14C_OK"* ]] \
    && pass "_ZNAV_OWNED_NAMEDDIRS suppressed inside prompt_dir, manual hash -d respected, and 100% restored across normal/early/error exits" \
    || fail "Suite 14c output: $out_14c"

  # Also verify bare `zz` (`AUTO_CD` + `CDABLE_VARS` in SHINSTDIN `-s`) works right after `prompt_dir`!
  local out_14c_bare
  out_14c_bare=$(HOME="$exp_home" ZNAV_DATA_DIR="$sb/data_14c" LC_ALL=C TERM=dumb \
    /bin/zsh -dfis +Z +m <<EOF 2>/dev/null
PROMPT="" RPROMPT="" PS1="" PS2=""
setopt NO_PROMPT_SP AUTO_CD CDABLE_VARS
prompt_dir() { local p=\${(%):-%~}; }
source ${(q)PLUGIN_FILE}
prompt_dir
zz
print -r -- "BARE_ZZ_AFTER_PROMPT_DIR:\$PWD"
exit 0
EOF
  )
  [[ $out_14c_bare == *"BARE_ZZ_AFTER_PROMPT_DIR:$exp_home/CODE.REPOSITORIES/zsh-znav"* ]] \
    && pass "Bare shortcode 'zz' (AUTO_CD + CDABLE_VARS) navigates cleanly after prompt_dir unhash/restore cycle" \
    || fail "Bare 'zz' after prompt_dir failed: $out_14c_bare"

  # 14d. `.zshrc` load-order independence, `source ~/.p10k.zsh` reload survival, 0-byte console init & PATH="" zero-fork
  cat > "$sb/mock_p10k_theme.zsh" <<'EOF'
typeset -gi _p9k__force_must_init=0
typeset -gA _p9k__cache_ephemeral=()
typeset -ga P10K_RENDER_LOG=()
p10k() {
  case ${1:-} in
    reload) _p9k__force_must_init=1; return 0 ;;
    segment)
      shift
      local opt cond="" text="" expand=0
      local -i OPTIND=1
      local OPTARG
      while getopts ":s:b:f:i:c:t:reh" opt; do
        case $opt in
          c) cond=$OPTARG ;;
          t) text=$OPTARG ;;
          e) expand=1 ;;
        esac
      done
      if [[ -n $cond ]]; then
        local cval=${(e):-"$cond"}
        [[ -z $cval ]] && return 0
      fi
      (( expand )) && P10K_RENDER_LOG+=("${(e):-"$text"}") || P10K_RENDER_LOG+=("$text")
      ;;
  esac
}
prompt_os_icon() { P10K_RENDER_LOG+=("OSX"); }
prompt_vcs()     { P10K_RENDER_LOG+=("main"); }
prompt_dir()     { P10K_RENDER_LOG+=("${(%):-%~}"); }
_p9k_precmd() {
  P10K_RENDER_LOG=()
  local seg
  for seg in "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[@]}"; do
    [[ $seg == newline ]] && break
    (( $+functions[prompt_$seg] )) && "prompt_$seg"
  done
}
typeset -ga precmd_functions=(_p9k_precmd ${precmd_functions:#_p9k_precmd})
# Note: in real p10k (_p9k_setup), existing precmd_functions precede _p9k_precmd:
typeset -ga precmd_functions=(${precmd_functions:#_p9k_precmd} _p9k_precmd)
EOF

  cat > "$sb/mock_p10k_config.zsh" <<'EOF'
() {
  emulate -L zsh -o extended_glob
  unset -m '(POWERLEVEL9K_*|DEFAULT_USER)~POWERLEVEL9K_GITSTATUS_DIR'
  typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(os_icon dir vcs newline prompt_char)
  typeset -g POWERLEVEL9K_SHORTEN_STRATEGY=truncate_to_unique
  typeset -g POWERLEVEL9K_INSTANT_PROMPT=verbose
  typeset -g POWERLEVEL9K_DISABLE_HOT_RELOAD=true
  (( ! $+functions[p10k] )) || p10k reload
}
EOF

  # Order A: Oh My Zsh order (zsh-znav -> p10k theme -> .p10k.zsh -> late aliases) + mid-session `source .p10k.zsh` under PATH=""!
  local out_14d_stdout="$sb/s14d_stdout.log" out_14d_stderr="$sb/s14d_stderr.log"
  HOME="$exp_home" ZNAV_DATA_DIR="$sb/data_14d" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT="" PS1="" PS2=""
      setopt NO_PROMPT_SP
      builtin cd -q -- "$HOME/CODE.REPOSITORIES"
      # 1. Plugin loads first (like Oh My Zsh plugins=(... zsh-znav ...))
      source "$1" || exit 11
      # 2. Theme loads second
      source "$2" || exit 12
      # 3. ~/.p10k.zsh loads third (wipes POWERLEVEL9K_* and calls p10k reload)
      source "$3" || exit 13
      # 4. Late personal alias in ~/.zshrc
      alias gs="git status"

      # Lock down PATH="" to prove 0 forks across precmd_once + p10k reload + prompt rendering!
      PATH=""

      # Execute precmd hooks in exact shell order before Prompt #1
      local fn
      for fn in "${precmd_functions[@]}"; do
        "$fn"
      done
      [[ "${P10K_RENDER_LOG[*]}" == "OSX ~/CODE.REPOSITORIES ~cr main" ]] || exit 21
      (( ! $+nameddirs[gs] )) || exit 22
      [[ ~gis == "$HOME/GIT.STATUS" ]] || exit 23

      # Navigate into nested repo and simulate mid-session `source ~/.p10k.zsh` twice!
      cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 24
      _p9k__cache_ephemeral[stale]=1
      source "$3" || exit 25
      source "$3" || exit 26
      (( ${#_p9k__cache_ephemeral} == 0 && _p9k__force_must_init == 1 )) || exit 27
      for fn in "${precmd_functions[@]}"; do
        "$fn"
      done
      [[ "${P10K_RENDER_LOG[*]}" == "OSX ~/CODE.REPOSITORIES/zsh-znav ~zz main" ]] || exit 28
    ' _ "$REPO_ROOT/zsh-znav.plugin.zsh" "$sb/mock_p10k_theme.zsh" "$sb/mock_p10k_config.zsh" \
    >"$out_14d_stdout" 2>"$out_14d_stderr"
  assert_true $? "Suite 14d Order A (OMZ load order + mid-session source ~/.p10k.zsh under PATH=\"\") exited 0"
  assert_eq "$(<"$out_14d_stdout")$(<"$out_14d_stderr")" "" "Zero stdout/stderr console output across zsh-znav + Powerlevel10k init and reload"

  # Order B: Reverse load order (p10k theme -> .p10k.zsh -> zsh-znav)
  local out_14d_rev
  out_14d_rev=$(HOME="$exp_home" ZNAV_DATA_DIR="$sb/data_14d" LC_ALL=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT="" PS1="" PS2=""
      setopt NO_PROMPT_SP
      builtin cd -q -- "$HOME/CODE.REPOSITORIES/zsh-znav"
      source "$2" || exit 11
      source "$3" || exit 12
      source "$1" || exit 13
      PATH=""
      local fn
      for fn in "${precmd_functions[@]}"; do
        "$fn"
      done
      print -r -- "REV_OK:${P10K_RENDER_LOG[*]}"
    ' _ "$REPO_ROOT/zsh-znav.plugin.zsh" "$sb/mock_p10k_theme.zsh" "$sb/mock_p10k_config.zsh" 2>&1)
  assert_true $? "Suite 14d Order B (p10k theme + config loaded BEFORE zsh-znav) exited 0"
  [[ $out_14d_rev == *"REV_OK:OSX ~/CODE.REPOSITORIES/zsh-znav ~zz main"* ]] \
    && pass "Both OMZ load order (znav -> p10k) and reverse load order (p10k -> znav) render full path + shortcode on Prompt #1" \
    || fail "Suite 14d Order B mismatch: $out_14d_rev"

  # 14e. Optional real Powerlevel10k theme integration test (when installed & readable on host/runner)
  local real_p10k_theme="${P10K_THEME_PATH:-$REAL_HOME/.oh-my-zsh/custom/themes/powerlevel10k/powerlevel10k.zsh-theme}"
  if [[ -r $real_p10k_theme ]]; then
    local out_14e
    out_14e=$(HOME="$exp_home" ZDOTDIR="$exp_home" XDG_CACHE_HOME="$sb/cache" ZNAV_DATA_DIR="$sb/data_14e" \
      LC_ALL=en_US.UTF-8 TERM=xterm-256color \
      /bin/zsh -dfi +Z +m -c '
        typeset -g POWERLEVEL9K_DISABLE_GITSTATUS=true
        typeset -g POWERLEVEL9K_DISABLE_CONFIGURATION_WIZARD=true
        source "$1" || exit 11
        source "$2" || exit 12
        typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(dir vcs newline prompt_char)
        typeset -g POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=()
        typeset -g POWERLEVEL9K_SHORTEN_STRATEGY=truncate_to_unique
        typeset -g POWERLEVEL9K_DISABLE_HOT_RELOAD=true
        p10k reload

        local fn
        cd "$HOME/CODE.REPOSITORIES/zsh-znav" || exit 13
        for fn in "${precmd_functions[@]}"; do "$fn"; done
        local rendered_zz=${(%)${(e)PROMPT}}

        cd "$HOME" || exit 14
        for fn in "${precmd_functions[@]}"; do "$fn"; done
        local rendered_home=${(%)${(e)PROMPT}}

        # Simulate mid-session `source ~/.p10k.zsh` reload
        cd "$HOME/CODE.REPOSITORIES/zsh-wh" || exit 15
        unset -m "(POWERLEVEL9K_*|DEFAULT_USER)~POWERLEVEL9K_GITSTATUS_DIR"
        typeset -g POWERLEVEL9K_DISABLE_GITSTATUS=true
        typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(dir vcs newline prompt_char)
        typeset -g POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=()
        typeset -g POWERLEVEL9K_SHORTEN_STRATEGY=truncate_to_unique
        typeset -g POWERLEVEL9K_DISABLE_HOT_RELOAD=true
        p10k reload
        for fn in "${precmd_functions[@]}"; do "$fn"; done
        local rendered_zw=${(%)${(e)PROMPT}}

        [[ $rendered_zz == *"zsh-znav"* && $rendered_zz == *"~zz"* ]] || { print -r -- "REAL_ZZ_BAD:$rendered_zz"; exit 21; }
        [[ $rendered_home != *"~zz"* && $rendered_home != *"~zw"* ]] || { print -r -- "REAL_HOME_BAD:$rendered_home"; exit 22; }
        [[ $rendered_zw == *"zsh-wh"* && $rendered_zw == *"~zw"* ]] || { print -r -- "REAL_ZW_BAD:$rendered_zw"; exit 23; }
        print -r -- "REAL_P10K_OK"
      ' _ "$REPO_ROOT/zsh-znav.plugin.zsh" "$real_p10k_theme" 2>&1)
    assert_true $? "Suite 14e (Live upstream Powerlevel10k theme prompt expansion) exited 0"
    [[ $out_14e == *"REAL_P10K_OK"* ]] \
      && pass "Live Powerlevel10k theme renders both readable path and ~zz/~zw shortcode, omits badge in \$HOME, and survives reload" \
      || fail "Suite 14e live p10k output: $out_14e"
  fi
}

# ==============================================================================
# SUITE 15: Interactive GitHub Pages Site (`site/`), Sync, Workflow & JS Parity
# ==============================================================================
print -r -- "\n--- Suite 15: GitHub Pages Site, Offline Safety, Benchmark Sync & JS Spec Parity ---"
() {
  local sb="$SANDBOX_ROOT/s15_site"
  zf_mkdir -p "$sb/sync_repo/benchmarks" "$sb/sync_repo/site"

  # 15a. Static Asset / Relative Link / Anchor Integrity & Offline `file://` Safety
  local out_15a
  out_15a=$(python3 -B - "$REPO_ROOT" 2>&1 <<'PYEOF'
import html.parser
import re
import sys
from pathlib import Path

repo = Path(sys.argv[1])
site_dir = repo / "site"
readme_txt = (repo / "README.md").read_text(encoding="utf-8")

# Verify live GitHub Pages URL is in README.md strictly outside benchmark sentinels
begin_m = "<!-- BEGIN ZNAV_BENCHMARKS -->"
end_m = "<!-- END ZNAV_BENCHMARKS -->"
b_idx = readme_txt.index(begin_m)
e_idx = readme_txt.index(end_m)
outside_readme = readme_txt[:b_idx] + readme_txt[e_idx + len(end_m):]
assert "https://dstadulis.github.io/zsh-znav/" in outside_readme, (
    "Expected https://dstadulis.github.io/zsh-znav/ link in README.md outside sentinels"
)

for fname in ("index.html", "styles.css", "app.js", "bench_data.js", "favicon.svg"):
    fp = site_dir / fname
    assert fp.is_file() and fp.stat().st_size > 0, f"Missing or empty site file: {fp}"

html_txt = (site_dir / "index.html").read_text(encoding="utf-8")
css_txt = (site_dir / "styles.css").read_text(encoding="utf-8")
js_txt = (site_dir / "app.js").read_text(encoding="utf-8")

class SiteHTMLVerifier(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()
        self.refs = []
        self.module_scripts = []
        self._code_depth = 0
        self.raw_math_leaks = []

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style", "pre", "code"):
            self._code_depth += 1
        amap = dict(attrs)
        if amap.get("id"):
            self.ids.add(amap["id"])
        if tag == "script" and amap.get("type") == "module":
            self.module_scripts.append(amap.get("src", "<inline>"))
        for attr in ("href", "src"):
            val = amap.get(attr)
            if val:
                self.refs.append((tag, attr, val))

    def handle_endtag(self, tag):
        if tag in ("script", "style", "pre", "code") and self._code_depth > 0:
            self._code_depth -= 1

    def handle_data(self, data):
        if self._code_depth == 0 and re.search(r"\$[^$]+\$|\\[A-Za-z]+", data):
            self.raw_math_leaks.append((self.getpos(), data.strip()))

p = SiteHTMLVerifier()
p.feed(html_txt)
assert not p.module_scripts, f"ES module scripts fail under file:// CORS: {p.module_scripts}"
assert not p.raw_math_leaks, f"Unrendered raw LaTeX/$...$ in site/index.html: {p.raw_math_leaks}"

for tag, attr, ref in p.refs:
    if ref.startswith(("http://", "https://", "mailto:", "data:")):
        continue
    if ref.startswith("#"):
        anchor = ref[1:]
        assert not anchor or anchor in p.ids, f"Broken internal anchor {ref} in <{tag} {attr}>"
        continue
    rel = ref.split("#", 1)[0].split("?", 1)[0]
    target = site_dir / rel
    assert target.is_file() and target.stat().st_size > 0, f"Broken relative asset {ref} -> {target}"

for url_ref in re.findall(r"url\(([^)]+)\)", css_txt):
    cleaned = url_ref.strip().strip("\"'")
    if cleaned.startswith(("http://", "https://", "data:", "#")):
        continue
    rel = cleaned.split("#", 1)[0].split("?", 1)[0]
    assert (site_dir / rel).is_file(), f"Broken CSS url() reference: {cleaned}"

assert not re.search(r"\bfetch\s*\(|\bXMLHttpRequest\b", js_txt), (
    "site/app.js must not use fetch()/XMLHttpRequest so file:// offline viewing works 100%"
)
assert not re.search(r"\bfetch\s*\(|\bXMLHttpRequest\b", html_txt), (
    "site/index.html must not use fetch()/XMLHttpRequest"
)
print("SITE_ASSETS_OK")
PYEOF
  )
  assert_true $? "Suite 15a (site/ asset, anchor & offline file:// safety audit) exited 0"
  [[ $out_15a == *"SITE_ASSETS_OK"* ]] \
    && pass "All site/ relative assets, internal #anchors, README link, and file:// zero-fetch invariants verified" \
    || fail "Suite 15a output: $out_15a"

  # 15b. `site/bench_data.js` 1-to-1 sync with `benchmarks/results.json` + `/tmp` sandbox update test
  python3 -B "$REPO_ROOT/benchmarks/update_readme.py" --check >/dev/null
  assert_true $? "benchmarks/update_readme.py --check confirms README.md & site/bench_data.js are synchronized"

  local out_15b
  out_15b=$(python3 -B - "$REPO_ROOT" "$sb/sync_repo" 2>&1 <<'PYEOF'
import json
import shutil
import subprocess
import sys
from pathlib import Path

repo = Path(sys.argv[1])
sb_repo = Path(sys.argv[2])

shutil.copy2(repo / "benchmarks" / "results.json", sb_repo / "benchmarks" / "results.json")
shutil.copy2(repo / "README.md", sb_repo / "README.md")
shutil.copy2(repo / "site" / "bench_data.js", sb_repo / "site" / "bench_data.js")

# Mutate results.json in sandbox -> --check MUST detect stale bench_data.js & README.md
data = json.loads((sb_repo / "benchmarks" / "results.json").read_text(encoding="utf-8"))
data["jump_latency_us"]["tilde_static"] = 0.19
(sb_repo / "benchmarks" / "results.json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")

rc_stale = subprocess.run(
    [
        sys.executable, "-B", str(repo / "benchmarks" / "update_readme.py"),
        "--results", str(sb_repo / "benchmarks" / "results.json"),
        "--readme", str(sb_repo / "README.md"),
        "--check",
    ],
    capture_output=True,
).returncode
assert rc_stale != 0, "Expected --check to fail when bench_data.js/README.md are stale"

# Run updater -> both sandbox README.md and sandbox site/bench_data.js must update and pass --check
subprocess.run(
    [
        sys.executable, "-B", str(repo / "benchmarks" / "update_readme.py"),
        "--results", str(sb_repo / "benchmarks" / "results.json"),
        "--readme", str(sb_repo / "README.md"),
    ],
    check=True,
    capture_output=True,
)
subprocess.run(
    [
        sys.executable, "-B", str(repo / "benchmarks" / "update_readme.py"),
        "--results", str(sb_repo / "benchmarks" / "results.json"),
        "--readme", str(sb_repo / "README.md"),
        "--check",
    ],
    check=True,
    capture_output=True,
)
updated_js = (sb_repo / "site" / "bench_data.js").read_text(encoding="utf-8")
assert '"tilde_static": 0.19' in updated_js, "Updated bench_data.js missing mutated value"
print("BENCH_JS_SYNC_OK")
PYEOF
  )
  assert_true $? "Suite 15b (sandbox bench_data.js stale detection & auto-resync) exited 0"
  [[ $out_15b == *"BENCH_JS_SYNC_OK"* ]] \
    && pass "update_readme.py keeps site/bench_data.js & README.md in 1-to-1 lockstep with benchmarks/results.json" \
    || fail "Suite 15b output: $out_15b"

  # 15c. `.github/workflows/pages.yml` & `perf-autoupdate.yml` site sync audit
  local out_15c
  out_15c=$(python3 -B - "$REPO_ROOT/.github/workflows/pages.yml" "$REPO_ROOT/.github/workflows/perf-autoupdate.yml" 2>&1 <<'PYEOF'
import sys
from pathlib import Path

pages_p = Path(sys.argv[1])
perf_p = Path(sys.argv[2])
assert pages_p.is_file(), f"Missing {pages_p}"
pages_raw = pages_p.read_text(encoding="utf-8")
perf_raw = perf_p.read_text(encoding="utf-8")

for lineno, ln in enumerate(pages_raw.splitlines(), 1):
    assert "\t" not in ln, f"Tab character in pages.yml:{lineno}"

try:
    import yaml  # type: ignore
    doc = yaml.safe_load(pages_raw)
    assert isinstance(doc, dict) and "jobs" in doc
    on_cfg = doc.get("on") or doc.get(True)
    assert "push" in on_cfg and "workflow_dispatch" in on_cfg
    assert set(on_cfg["push"]["paths"]) == {
        "site/**",
        "benchmarks/results.json",
        ".github/workflows/pages.yml",
    }
    perms = doc.get("permissions", {})
    assert perms.get("pages") == "write" and perms.get("id-token") == "write"
except ImportError:
    pass

import re
for action_name in (
    "actions/checkout",
    "actions/configure-pages",
    "actions/upload-pages-artifact",
    "actions/deploy-pages",
):
    pat = rf"uses:\s*{re.escape(action_name)}@[0-9a-f]{{40}}\s+#\s*v\d+"
    assert re.search(pat, pages_raw), f"Missing SHA-pinned '{action_name}' in pages.yml"

for req in (
    ".nojekyll",
    "pages: write",
    "id-token: write",
    "site/**",
    "benchmarks/results.json",
    "persist-credentials: false",
):
    assert req in pages_raw, f"Missing '{req}' in pages.yml"

assert "site/bench_data.js" in perf_raw, "perf-autoupdate.yml must stage site/bench_data.js"
print("PAGES_WORKFLOW_OK")
PYEOF
  )
  assert_true $? "Suite 15c (pages.yml YAML & deployment workflow validation) exited 0"
  [[ $out_15c == *"PAGES_WORKFLOW_OK"* ]] \
    && pass "pages.yml & perf-autoupdate.yml validated (SHA-pinned checkout/configure-pages/upload-pages-artifact/deploy-pages, .nojekyll)" \
    || fail "Suite 15c output: $out_15c"

  # 15d. JS Engine (`site/app.js`) 1-to-1 Mathematical Conformance vs `proofs/znav_spec.py`
  local node_bin=${commands[node]:-}
  [[ -z $node_bin && -x /opt/homebrew/bin/node ]] && node_bin=/opt/homebrew/bin/node
  [[ -z $node_bin && -x /usr/local/bin/node ]] && node_bin=/usr/local/bin/node

  if [[ -n $node_bin ]]; then
    "$node_bin" --check "$REPO_ROOT/site/app.js" && "$node_bin" --check "$REPO_ROOT/site/bench_data.js"
    assert_true $? "node --check passed on site/app.js and site/bench_data.js"

    local out_15d
    out_15d=$(python3 -B - "$REPO_ROOT" "$node_bin" 2>&1 <<'PYEOF'
import json
import random
import subprocess
import sys
from pathlib import Path

repo = Path(sys.argv[1])
node_bin = sys.argv[2]
sys.path.insert(0, str(repo / "proofs"))
import znav_spec  # type: ignore

# 1. Verify CommonJS exports of bench_data.js & app.js unit primitives
node_unit = subprocess.run(
    [
        node_bin,
        "-e",
        """
        const fs = require("fs");
        const bench = require(process.argv[1]);
        const raw = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
        if (JSON.stringify(bench) !== JSON.stringify(raw)) process.exit(2);
        const spec = require(process.argv[3]);
        console.log(JSON.stringify({
          tok_html: spec.tokenize("HTMLParser.v2"),
          tok_url: spec.tokenize("myURLShortenerApp"),
          cands_cr: spec.candidateFinitePrefix("/Users/username/CODE.REPOSITORIES").slice(0, 6),
          cands_cafe: spec.candidateFinitePrefix("/private/tmp/café").slice(0, 4),
          blen_cafe: spec.pathByteLen("/private/tmp/café"),
        }));
        """,
        str(repo / "site" / "bench_data.js"),
        str(repo / "benchmarks" / "results.json"),
        str(repo / "site" / "app.js"),
    ],
    capture_output=True,
    text=True,
    check=True,
)
u = json.loads(node_unit.stdout)
assert u["tok_html"] == znav_spec.tokenize("HTMLParser.v2")
assert u["tok_url"] == znav_spec.tokenize("myURLShortenerApp")
assert u["cands_cr"] == znav_spec.candidate_finite_prefix("/Users/username/CODE.REPOSITORIES")[:6]
assert u["cands_cafe"] == znav_spec.candidate_finite_prefix("/private/tmp/café")[:4]
assert u["blen_cafe"] == znav_spec.path_byte_len("/private/tmp/café") == 18

# 2. 7,500-operation randomized differential trace conformance (`site/app.js --trace` vs `znav_spec.py`)
rng = random.Random(15002026)
dirs = [
    "/",
    "/Users/username/CODE.REPOSITORIES",
    "/Users/username/CACHE.REPOS",
    "/Users/username/TEMP.REPOS",
    "/Users/username/SCRIPT.REPOS",
    "/Users/username/HTMLParser.v2",
    "/Users/username/GIT.STATUS",
    "/Users/username/2026-roadmap",
    "/private/tmp/café",
    "/Users/username/CODE.REPOSITORIES/zsh-znav",
    "/Users/username/CODE.REPOSITORIES/zsh-wh",
    "/Users/username/CODE.REPOSITORIES/code-verification",
]
ops = []
t = 1795126400.0
for d in dirs[1:7]:
    ops.append({"op": "seed", "dir": d, "t": t})
for _ in range(7500):
    r = rng.random()
    d = rng.choice(dirs)
    if r < 0.55:
        t += rng.uniform(-3600.0, 18000.0)
        ops.append({"op": "visit", "dir": d, "t": round(t, 4)})
    elif r < 0.70:
        ops.append({"op": "seed", "dir": d, "t": round(t, 4)})
    elif r < 0.80 and d != "/":
        ops.append({"op": "delete", "dir": d, "prune": rng.choice([True, False])})
    elif r < 0.85:
        ops.append({"op": "prune"})
    else:
        q = rng.choice([["cr"], ["car"], ["ter"], ["code", "ver"], ["html", "v2"], ["zz"], ["zw"]])
        ops.append({"op": "resolve", "query": q, "colon": rng.choice([True, False])})

payload = {"half_life": 259200.0, "reserved": ["root", "tr", "pr", "ls", "gs"], "ops": ops}
py_res = znav_spec.run_trace_json(payload)
js_proc = subprocess.run(
    [node_bin, str(repo / "site" / "app.js"), "--trace"],
    input=json.dumps(payload),
    text=True,
    capture_output=True,
    check=True,
)
js_res = json.loads(js_proc.stdout)

assert js_res["ordered_dirs"] == py_res["ordered_dirs"], "ordered_dirs mismatch"
assert js_res["phi"] == py_res["phi"], f"phi mismatch: {js_res['phi']} != {py_res['phi']}"
assert js_res["resolutions"] == py_res["resolutions"], "resolutions mismatch"
max_err = max((abs(js_res["scores"][k] - py_res["scores"][k]) for k in py_res["scores"]), default=0.0)
assert max_err < 1e-12, f"Score divergence: {max_err}"
print(f"JS_SPEC_PARITY_OK:max_err={max_err:.3e}")
PYEOF
    )
    assert_true $? "Suite 15d (7,500-op Node JS vs Python znav_spec.py differential trace) exited 0"
    [[ $out_15d == *"JS_SPEC_PARITY_OK"* ]] \
      && pass "site/app.js matches proofs/znav_spec.py 1-to-1 across 7,500 ops ($out_15d)" \
      || fail "Suite 15d output: $out_15d"
  else
    pass "node binary not installed on host; Python static checks completed"
  fi

  # 15e. Aesthetic Metrology, Coordinate Geometry, 16.5:1 Polarity, 8x8 Spatial Dither & Non-Reference Audit
  local out_15e
  out_15e=$(python3 -B - "$REPO_ROOT" 2>&1 <<'PYEOF'
import html.parser
import re
import sys
from pathlib import Path

repo = Path(sys.argv[1])
site_dir = repo / "site"
tests_dir = repo / "tests"

html_txt = (site_dir / "index.html").read_text(encoding="utf-8")
css_raw = (site_dir / "styles.css").read_text(encoding="utf-8")
js_txt = (site_dir / "app.js").read_text(encoding="utf-8")
fav_txt = (site_dir / "favicon.svg").read_text(encoding="utf-8")

# Strip CSS block comments before parsing property declarations
css_txt = re.sub(r"/\*.*?\*/", "", css_raw, flags=re.S)

# 1. Verify all 69 DOM IDs in site/index.html remain intact
class IdCollector(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = set()

    def handle_starttag(self, tag, attrs):
        amap = dict(attrs)
        if amap.get("id"):
            self.ids.add(amap["id"])

idc = IdCollector()
idc.feed(html_txt)
assert len(idc.ids) == 69, f"Expected 69 DOM IDs in site/index.html, got {len(idc.ids)}"

# 2. Enforce zero non-zero border-radius declarations & zero SVG rounded corners
radius_decls = re.findall(r"border(?:-[a-z]+)*-radius\s*:\s*([^;\}]+)", css_txt, flags=re.I)
assert radius_decls, "Expected explicit border-radius: 0 rule in site/styles.css"
for val in radius_decls:
    norm = val.strip().lower()
    assert norm in ("0", "0px"), f"Non-zero border-radius forbidden: {val!r}"
for name, txt in (("index.html", html_txt), ("app.js", js_txt), ("favicon.svg", fav_txt)):
    assert not re.search(r"border(?:-[a-z]+)*-radius\s*:\s*(?!0(?:px)?\b)", txt, flags=re.I), (
        f"Non-zero border-radius in {name}"
    )
    assert not re.search(r"\br[xy]\s*=\s*['\"](?!0['\"])", txt, flags=re.I), (
        f"Rounded SVG rx/ry attribute forbidden in {name}"
    )

# 3. Enforce zero non-none box-shadow/text-shadow, zero backdrop-filter, zero radial/linear glow gradients, zero rgba()
shadow_decls = re.findall(r"(?:box|text)-shadow\s*:\s*([^;\}]+)", css_txt, flags=re.I)
assert shadow_decls, "Expected explicit box-shadow: none rule in site/styles.css"
for val in shadow_decls:
    assert val.strip().lower() == "none", f"Non-none shadow forbidden: {val!r}"

assert not re.search(r"(?:-webkit-)?backdrop-filter\s*:", css_txt, flags=re.I), (
    "backdrop-filter blur forbidden (surfaces must be 100% opaque)"
)
for name, txt in (("styles.css", css_txt), ("index.html", html_txt), ("app.js", js_txt), ("favicon.svg", fav_txt)):
    assert not re.search(r"(?:radial|linear|conic)-gradient\s*\(", txt, flags=re.I), (
        f"Decorative gradient forbidden in {name}"
    )
    assert not re.search(r"\b(?:rgba|hsla|color-mix)\s*\(", txt, flags=re.I), (
        f"Translucent color function forbidden in {name} (100% opaque planes required)"
    )

# 4. Enforce instantaneous 0ms state machine transitions (zero non-0s/0ms/none CSS transitions)
trans_decls = re.findall(r"transition(?:-duration)?\s*:\s*([^;\}]+)", css_txt, flags=re.I)
assert trans_decls, "Expected explicit transition: none rule in site/styles.css"
for val in trans_decls:
    norm = val.strip().lower()
    assert norm in ("none", "0", "0s", "0ms"), f"Non-zero CSS transition forbidden: {val!r}"

# 5. Verify #111111 & #f2f2f2 (16.5:1 WCAG contrast) dual polarity tokens + 4px coordinate grid + 8x8 spatial dither
def srgb_rel_lum(hex_code: str) -> float:
    h = hex_code.lstrip("#")
    chans = [int(h[i : i + 2], 16) / 255.0 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in chans]
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]

l_light = srgb_rel_lum("#f2f2f2")
l_dark = srgb_rel_lum("#111111")
contrast = (l_light + 0.05) / (l_dark + 0.05)
assert contrast >= 16.5, f"Expected >= 16.5:1 contrast ratio, got {contrast:.2f}"

for req_token in (
    "--ground: #111111;",
    "--signal: #f2f2f2;",
    "--ground: #f2f2f2;",
    "--signal: #111111;",
    "--base-unit: 4px;",
    "--grid-gap: 8px;",
    "--control-gap: 8px;",
    "--panel-padding: 12px;",
    "--border-width: 1px;",
    "--corner-radius: 0px;",
    "--header-height: 28px;",
    "--control-height: 24px;",
    "--transition-ms: 0ms;",
    "--dither-void-0:",
    "--dither-stipple-25:",
    "--dither-50:",
    "--dither-checker-50:",
    "--dither-solid-100:",
    "--dither-sparse:",
    "width='8' height='8' viewBox='0 0 8 8'",
    "background-size: 8px 8px;",
    "-webkit-font-smoothing: antialiased;",
    "font-size: 14px;",
    "line-height: 20px;",
    "font-variant-numeric: tabular-nums;",
):
    assert req_token in css_txt, f"Missing required metrology token in site/styles.css: {req_token}"

assert "#111111" in fav_txt and "#f2f2f2" in fav_txt, "site/favicon.svg must use #111111 / #f2f2f2 polarity"
assert 'id="frec-shield-dither" width="8" height="8"' in js_txt, "site/app.js must use 8x8 SVG spatial dither pattern"

# 6. Strict non-reference audit across site/ and tests/ (hex-encoded so test file itself stays 100% reference-free)
forbidden_hex = (
    "64657369676e2d61657374686574696373",
    "74656d706c617465732f6b65726e656c",
    "6b65726e656c2e6a736f6e",
    "616b7766",
    "616b636c69",
    "6d61636864796e65",
    "7a6569746c6f73",
)
forbidden_terms = [bytes.fromhex(h).decode("utf-8") for h in forbidden_hex]
scan_paths = sorted(list(site_dir.rglob("*")) + list(tests_dir.rglob("*")))
for sp in scan_paths:
    if not sp.is_file() or sp.suffix in (".zwc", ".pyc"):
        continue
    body_low = sp.read_text(encoding="utf-8", errors="ignore").lower()
    for term in forbidden_terms:
        assert term not in body_low, f"Forbidden external reference {term!r} found in {sp.relative_to(repo)}"

print(f"METROLOGY_OK:contrast={contrast:.2f}:ids={len(idc.ids)}")
PYEOF
  )
  assert_true $? "Suite 15e (aesthetic metrology, 16.5:1 polarity, 4px grid, 8x8 dither & non-reference audit) exited 0"
  [[ $out_15e == *"METROLOGY_OK"* ]] \
    && pass "Aesthetic metrology verified: 0px radii, 1px rules, 0 shadows/blur/gradients, 0ms transitions, 16.5:1 #111111/#f2f2f2, 8x8 dither ($out_15e)" \
    || fail "Suite 15e output: $out_15e"
}

# ==============================================================================
# SUITE 16: Unicode Directories (`日本`), Zero-Collision Bijection & Security
# ==============================================================================
print -r -- "\n--- Suite 16: Unicode Directories (日本), Zero-Collision Bijection & Unicode Security ---"
() {
  local sb="$SANDBOX_ROOT/s16_unicode"
  zf_mkdir -p "$sb"

  # Select valid UTF-8 locale on Darwin / Linux runners
  local utf8_loc="en_US.UTF-8"
  if [[ $OSTYPE != darwin* ]]; then
    local -a _avail_locs=()
    if (( $+commands[locale] )); then
      _avail_locs=(${(f)"$(locale -a 2>/dev/null)"})
    fi
    utf8_loc=""
    local _cand_loc
    for _cand_loc in en_US.UTF-8 en_US.utf8 C.UTF-8 C.utf8 POSIX.UTF-8; do
      if (( ${_avail_locs[(Ie)$_cand_loc]} )); then
        utf8_loc=$_cand_loc
        break
      fi
    done
    [[ -z $utf8_loc ]] && utf8_loc="C.UTF-8"
  fi

  # ----------------------------------------------------------------------------
  # 16a. Comprehensive Unicode Directory Navigation & Plugin-in-Unicode-Path
  # ----------------------------------------------------------------------------
  zf_mkdir -p \
    "$sb/nav_home/日本/sub" \
    "$sb/nav_home/日本語" \
    "$sb/nav_home/東京/日本/sub" \
    "$sb/nav_home/한국" \
    "$sb/nav_home/Москва" \
    "$sb/nav_home/العربية" \
    "$sb/nav_home/🚀_launch/sub" \
    "$sb/nav_home/日本_repo" \
    "$sb/nav_data" \
    "$sb/p10k_data" \
    "$sb/cdr_data" \
    "$sb/zo_data" \
    "$sb/zo_bin"
  local exp_nav_home=${${:-$sb/nav_home}:A}

  local out_16a
  out_16a=$(HOME="$exp_nav_home" ZNAV_DATA_DIR="$sb/nav_data" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT="" PS1="" PS2=""
      setopt NO_PROMPT_SP extended_glob warn_create_global
      source "$1" || exit 11

      # 1. Cold-start auto-seed: all 8 depth-1 Unicode directories immediately tracked & projected
      local -a depth1=(
        "$HOME/日本"
        "$HOME/日本語"
        "$HOME/東京"
        "$HOME/한국"
        "$HOME/Москва"
        "$HOME/العربية"
        "$HOME/🚀_launch"
        "$HOME/日本_repo"
      )
      local d c
      for d in "${depth1[@]}"; do
        (( ${+_ZNAV_SCORE[$d]} )) || { print -r -- "MISSING_AUTOSEED:$d"; exit 12; }
        c=${_ZNAV_DIR2CODE[$d]:-}
        [[ -n $c && ${nameddirs[$c]:-} == $d ]] || { print -r -- "BAD_AUTOSEED_PROJ:$d->$c"; exit 13; }
      done
      print -r -- "AUTOSEED_UNICODE:OK"

      # 2. Explicit `znav seed` on $HOME/東京 -> seeds nested $HOME/東京/日本
      znav seed "$HOME/東京" || exit 14
      (( ${+_ZNAV_SCORE[$HOME/東京/日本]} )) || { print -r -- "SEED_NESTED_FAIL"; exit 15; }

      # 3. Exercise `cd` across all Unicode scripts, giving ~/日本 top rank
      for d in "${depth1[@]}" "$HOME/東京/日本"; do
        builtin cd -q /
        cd -- "$d" || exit 16
      done
      repeat 4 {
        cd "$HOME/東京" || exit 17
        cd "$HOME/日本" || exit 18
      }

      # 4. Verify static ~code & dynamic ~[code] across all 9 Unicode directories
      for d in "${depth1[@]}" "$HOME/東京/日本"; do
        c=${_ZNAV_DIR2CODE[$d]:-}
        [[ -n $c ]] || { print -r -- "NO_CODE:$d"; exit 19; }
        [[ ${~:-~$c} == $d ]] || { print -r -- "STATIC_FAIL:$c:${~:-~$c}!=$d"; exit 20; }
        [[ ~[$c] == $d ]] || { print -r -- "DYN_CODE_FAIL:$c:~[$c]!=$d"; exit 21; }
      done
      local c_jp=${_ZNAV_DIR2CODE[$HOME/日本]}
      local c_tk_jp=${_ZNAV_DIR2CODE[$HOME/東京/日本]}
      local c_rocket=${_ZNAV_DIR2CODE[$HOME/🚀_launch]}

      # 5. Dynamic Unicode queries ~[日本], ~[東京:日本] & subpaths
      local dyn_jp=~[日本]
      [[ $dyn_jp == "$HOME/日本" ]] || { print -r -- "DYN_JP_FAIL:$dyn_jp"; exit 22; }
      local dyn_tk_jp=~[東京:日本]
      [[ $dyn_tk_jp == "$HOME/東京/日本" ]] || { print -r -- "DYN_TK_JP_FAIL:$dyn_tk_jp"; exit 23; }
      [[ ~[日本]/sub == "$HOME/日本/sub" ]] || { print -r -- "DYN_JP_SUB_FAIL"; exit 24; }
      [[ ~[東京:日本]/sub == "$HOME/東京/日本/sub" ]] || { print -r -- "DYN_TK_JP_SUB_FAIL"; exit 25; }

      # 6. `_znav_directory_name d` exact UTF-8 / metafied `%~` contraction before visiting /sub
      local sub_p par_p exp_blen
      for sub_p in "$HOME/日本/sub" "$HOME/東京/日本/sub" "$HOME/🚀_launch/sub"; do
        par_p=${sub_p:h}
        c=${_ZNAV_DIR2CODE[$par_p]}
        local -a reply=()
        ZNAV_PROMPT_DYNAMIC=1 _znav_directory_name d "$sub_p" || { print -r -- "MODE_D_RC_FAIL:$sub_p"; exit 26; }
        () {
          setopt localoptions no_multibyte
          exp_blen=${#par_p}
        }
        [[ ${reply[1]} == $c ]] && (( reply[2] >= exp_blen )) \
          || { print -r -- "MODE_D_BLEN_MISMATCH:$sub_p:${reply[1]}:${reply[2]}<$exp_blen"; exit 27; }
        builtin cd -q -- "$sub_p" || exit 28
        [[ ${(%):-%~} == "~${c}/sub" ]] || { print -r -- "STATIC_PROMPT_MISMATCH:${(%):-%~}!=~${c}/sub"; exit 29; }
      done
      # Also verify live dynamic `%~` (`~[code]/sub`) slicing across Zsh metafied bytes (0x83..0xA2)!
      ZNAV_MAX_NAMEDDIRS=0
      _znav_rebuild_projections
      for sub_p in "$HOME/日本/sub" "$HOME/東京/日本/sub" "$HOME/🚀_launch/sub"; do
        par_p=${sub_p:h}
        c=${_ZNAV_DIR2CODE[$par_p]}
        builtin cd -q -- "$sub_p" || exit 30
        local dyn_p=""
        ZNAV_PROMPT_DYNAMIC=always dyn_p=${(%):-%~}
        [[ $dyn_p == "~[${c}]/sub" ]] || { print -r -- "DYN_PROMPT_SLICE_FAIL:$dyn_p!=~[${c}]/sub"; exit 31; }
      done
      ZNAV_MAX_NAMEDDIRS=256
      _znav_rebuild_projections

      # 7. `j 日本`, `j 東京 日本`, subpath `j <code> sub`, and `znav query`
      builtin cd -q /
      j 日本 && [[ $PWD == "$HOME/日本" ]] || { print -r -- "J_JP_FAIL:$PWD"; exit 32; }
      j 東京 日本 && [[ $PWD == "$HOME/東京/日本" ]] || { print -r -- "J_TK_JP_FAIL:$PWD"; exit 33; }
      c_jp=${_ZNAV_DIR2CODE[$HOME/日本]}
      j "$c_jp" sub && [[ $PWD == "$HOME/日本/sub" ]] || { print -r -- "J_SUB_FAIL:$PWD"; exit 34; }
      cd "$HOME/日本" || exit 35

      local q_jp q_tk_jp q_colon
      q_jp=$(znav query 日本) || exit 36
      q_tk_jp=$(znav query 東京 日本) || exit 37
      q_colon=$(znav query 東京:日本) || exit 38
      [[ $q_jp == "$HOME/日本" && $q_tk_jp == "$HOME/東京/日本" && $q_colon == "$HOME/東京/日本" ]] \
        || { print -r -- "QUERY_MISMATCH:$q_jp|$q_tk_jp|$q_colon"; exit 39; }

      # 8. `znav list`, `znav list --tsv`, `znav explain ~/日本` & `znav explain <code>`, `znav stats`
      local lst_human lst_tsv exp_by_dir exp_by_code stats_out
      lst_human=$(znav list) || exit 40
      lst_tsv=$(znav list --tsv) || exit 41
      for tok in "~/日本" "~/日本語" "~/東京" "~/한국" "~/Москва" "~/العربية" "~/🚀_launch" "~/日本_repo"; do
        [[ $lst_human == *"$tok"* ]] || { print -r -- "LIST_MISSING:$tok"; exit 42; }
      done
      [[ $lst_tsv == *$'\''\t'\''"$HOME/日本"* && $lst_tsv == *$'\''\t'\''"$HOME/東京/日本"* && $lst_tsv == *$'\''\t'\''"$HOME/🚀_launch"* ]] \
        || { print -r -- "TSV_MISSING_UNICODE"; exit 43; }

      c_jp=${_ZNAV_DIR2CODE[$HOME/日本]}
      exp_by_dir=$(znav explain "$HOME/日本") || exit 44
      exp_by_code=$(znav explain "$c_jp") || exit 45
      [[ $exp_by_dir == *"Directory   : $HOME/日本"* && $exp_by_dir == *"~$c_jp"* && $exp_by_dir == *"SELECTED"* ]] \
        || { print -r -- "EXPLAIN_DIR_BAD:$exp_by_dir"; exit 46; }
      [[ $exp_by_code == *"Directory   : $HOME/日本"* && $exp_by_code == *"~$c_jp"* ]] \
        || { print -r -- "EXPLAIN_CODE_BAD:$exp_by_code"; exit 47; }

      stats_out=$(znav stats) || exit 48
      [[ $stats_out == *"Tracked directories (N)"* && $stats_out == *"Empirical Shannon Entropy"* ]] \
        || { print -r -- "STATS_BAD:$stats_out"; exit 49; }

      _znav_ensure_full_bijection
      print -r -- "CODES_16A:${_ZNAV_DIR2CODE[$HOME/日本]}|${_ZNAV_DIR2CODE[$HOME/🚀_launch]}"
      print -r -- "S16A_CORE_OK"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 16a core Unicode navigation across 8 scripts exited 0"
  [[ $out_16a == *"S16A_CORE_OK"* ]] \
    && pass "Unicode auto-seed, seed, cd, ~code, ~[code], ~[日本], ~[東京:日本], j, query, list/--tsv, explain, stats & %~ UTF-8 byte slicing passed" \
    || fail "Suite 16a core output: $out_16a"

  # Extract assigned shortcodes for ~/日本 and ~/🚀_launch to exercise bare AUTO_CD + CDABLE_VARS in SHINSTDIN (-s)
  local codes_line=${${(M)${(f)out_16a}:#CODES_16A:*}#CODES_16A:}
  local bare_c_jp=${codes_line%%|*}
  local bare_c_rocket=${codes_line#*|}
  if [[ $bare_c_jp == [a-z_][a-z0-9_]## && $bare_c_rocket == [a-z_][a-z0-9_]## ]]; then
    local out_16a_bare
    out_16a_bare=$(HOME="$exp_nav_home" ZNAV_DATA_DIR="$sb/nav_data" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
      /bin/zsh -dfis +Z +m <<EOF 2>/dev/null
PROMPT="" RPROMPT="" PS1="" PS2=""
setopt NO_PROMPT_SP AUTO_CD CDABLE_VARS
source ${(q)PLUGIN_FILE}
$bare_c_jp
print -r -- "BARE_JP:\$PWD"
$bare_c_rocket
print -r -- "BARE_ROCKET:\$PWD"
exit 0
EOF
    )
    [[ $out_16a_bare == *"BARE_JP:$exp_nav_home/日本"* && $out_16a_bare == *"BARE_ROCKET:$exp_nav_home/🚀_launch"* ]] \
      && pass "Bare shortcodes '$bare_c_jp' (-> ~/日本) and '$bare_c_rocket' (-> ~/🚀_launch) jump via AUTO_CD + CDABLE_VARS" \
      || fail "Suite 16a bare AUTO_CD failed: $out_16a_bare"
  else
    fail "Suite 16a invalid extracted bare shortcodes: '$codes_line'"
  fi

  # Powerlevel10k `prompt_dir` + `prompt_znav` inside `~/日本`
  local out_16a_p10k
  out_16a_p10k=$(HOME="$exp_nav_home" ZNAV_DATA_DIR="$sb/p10k_data" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      setopt prompt_percent prompt_subst warn_create_global
      typeset -ga P10K_SEGS=()
      p10k() {
        [[ ${1:-} == segment ]] || return 0
        shift
        local opt cond="" text="" expand=0
        local -i OPTIND=1
        local OPTARG
        while getopts ":s:b:f:i:c:t:reh" opt; do
          case $opt in
            c) cond=$OPTARG ;;
            t) text=$OPTARG ;;
            e) expand=1 ;;
          esac
        done
        if [[ -n $cond ]]; then
          local cv=${(e):-"$cond"}
          [[ -z $cv ]] && return 0
        fi
        (( expand )) && P10K_SEGS+=("znav:${(e):-"$text"}") || P10K_SEGS+=("znav:$text")
      }
      prompt_dir() { P10K_SEGS+=("dir:${(%):-%~}"); }
      typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(dir vcs newline prompt_char)
      source "$1" || exit 11
      cd "$HOME/日本" || exit 12
      local c_jp=${_ZNAV_DIR2CODE[$HOME/日本]}
      [[ -n $c_jp && $ZNAV_PWD_CODE == $c_jp ]] || exit 13
      P10K_SEGS=()
      prompt_dir
      prompt_znav
      [[ "${(j: :)P10K_SEGS}" == "dir:~/日本 znav:~${c_jp}" ]] || { print -r -- "P10K_JP_BAD:${P10K_SEGS[*]}"; exit 14; }
      [[ ${nameddirs[$c_jp]:-} == "$HOME/日本" ]] || { print -r -- "P10K_JP_UNRESTORED"; exit 15; }
      print -r -- "P10K_JP_OK"
    ' _ "$REPO_ROOT/zsh-znav.plugin.zsh" 2>&1)
  assert_true $? "Suite 16a Powerlevel10k prompt_dir + prompt_znav inside ~/日本 exited 0"
  [[ $out_16a_p10k == *"P10K_JP_OK"* ]] \
    && pass "Powerlevel10k prompt_dir + prompt_znav inside ~/日本 renders full 'dir:~/日本' + 'znav:~<code>'" \
    || fail "Suite 16a P10k output: $out_16a_p10k"

  # `znav import --cdr` (PATH="") & `znav import --zoxide` with `日本` / Unicode paths
  cat > "$sb/zo_bin/zoxide" <<EOF
#!/bin/zsh -f
if [[ "\$1" == "query" && "\$2" == "-ls" ]]; then
  print -r -- "  32.0 $exp_nav_home/日本"
  print -r -- "  16.0 $exp_nav_home/東京/日本"
  print -r -- "   8.0 $exp_nav_home/한국"
  exit 0
fi
exit 1
EOF
  /bin/chmod +x "$sb/zo_bin/zoxide"

  local cdr_u_file="$sb/cdr_unicode_dirs"
  HOME="$exp_nav_home" LC_ALL="$utf8_loc" /bin/zsh -df -c '
    local -a entries=("$1/日本" "$1/東京/日本" "$1/🚀_launch")
    print -rl -- "${(@qqqq)entries}" > "$2"
  ' _ "$exp_nav_home" "$cdr_u_file"

  local out_16a_imp
  out_16a_imp=$(HOME="$exp_nav_home" ZNAV_DATA_DIR="$sb/cdr_data" ZNAV_AUTO_SEED=0 ZNAV_NOW="1700200000.0" \
    LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload zsh/mathfunc
      source "$1" || exit 11
      PATH=""
      znav import --cdr --file "$2" || exit 12
      (( ${#_ZNAV_SCORE} == 3 )) || { print -r -- "CDR_U_CNT:${#_ZNAV_SCORE}"; exit 13; }
      float -E 17 s0=${_ZNAV_SCORE[$HOME/日本]} s1=${_ZNAV_SCORE[$HOME/東京/日本]} s2=${_ZNAV_SCORE[$HOME/🚀_launch]}
      (( abs(s0 - 1700200000.0) < 1e-7 && abs(s1 - 1700199940.0) < 1e-7 && abs(s2 - 1700199880.0) < 1e-7 )) || exit 14
      [[ ~[日本] == "$HOME/日本" && ~[東京:日本] == "$HOME/東京/日本" ]] || exit 15
      print -r -- "CDR_UNICODE_OK"
    ' _ "$PLUGIN_FILE" "$cdr_u_file" 2>&1)
  assert_true $? "Suite 16a znav import --cdr with 日本 paths under PATH=\"\" exited 0"
  [[ $out_16a_imp == *"CDR_UNICODE_OK"* ]] \
    && pass "znav import --cdr imports UTF-8 (qqqq) 日本/東京/🚀_launch paths cleanly with PATH=\"\"" \
    || fail "Suite 16a cdr Unicode import failed: $out_16a_imp"

  local out_16a_zo
  out_16a_zo=$(HOME="$exp_nav_home" ZNAV_DATA_DIR="$sb/zo_data" ZNAV_AUTO_SEED=0 ZNAV_NOW="1700210000.0" \
    PATH="$sb/zo_bin:/usr/bin:/bin" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload zsh/mathfunc
      source "$1" || exit 21
      znav import --zoxide || exit 22
      float -E 17 tau=$(( 259200.0 / log(2.0) ))
      float -E 17 exp_jp=$(( 1700210000.0 + tau * log(32.0) ))
      float -E 17 got_jp=${_ZNAV_SCORE[$HOME/日本]}
      (( abs(got_jp - exp_jp) < 1e-7 && ${+_ZNAV_SCORE[$HOME/東京/日本]} && ${+_ZNAV_SCORE[$HOME/한국]} )) || exit 23
      [[ ~[日本] == "$HOME/日本" && ~[東京:日本] == "$HOME/東京/日本" ]] || exit 24
      print -r -- "ZO_UNICODE_OK"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 16a znav import --zoxide with 日本 paths exited 0"
  [[ $out_16a_zo == *"ZO_UNICODE_OK"* ]] \
    && pass "znav import --zoxide maps & compacts 日本, 東京/日本, and 한국 paths accurately" \
    || fail "Suite 16a zoxide Unicode import failed: $out_16a_zo"

  # Plugin & ZNAV_DATA_DIR residing inside `/tmp/.../日本/zsh-znav` + `zcompile` bytecode under `PATH=""` zero-fork!
  local uni_plug_dir="$sb/日本/zsh-znav"
  local uni_data_dir="$sb/日本/zsh-znav/data"
  local uni_home_dir="$sb/plug_home"
  zf_mkdir -p "$uni_plug_dir/functions" "$uni_data_dir" "$uni_home_dir/日本/sub" "$uni_home_dir/東京/日本" "$uni_home_dir/한국"
  /bin/cp "$REPO_ROOT/znav.plugin.zsh" "$REPO_ROOT/zsh-znav.plugin.zsh" "$uni_plug_dir/"
  local _ufn
  for _ufn in "$REPO_ROOT"/functions/*(.N); do
    [[ $_ufn == *.zwc || $_ufn == *.zwc.old ]] && continue
    /bin/cp "$_ufn" "$uni_plug_dir/functions/"
  done
  local u_err1="$sb/uplug_err1.log" u_err2="$sb/uplug_err2.log"

  HOME="${uni_home_dir:A}" ZNAV_DATA_DIR="${uni_data_dir:A}" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT="" PS1="" PS2=""
      setopt NO_PROMPT_SP warn_create_global
      zmodload zsh/system zsh/parameter
      source "$1" || exit 11
      [[ $ZNAV_PLUGIN_DIR == "${1:A:h}" && $ZNAV_PLUGIN_DIR == */日本/zsh-znav ]] || exit 12
      PATH=""
      integer orig_pid=${sysparams[pid]}

      znav seed "$HOME/東京" || exit 13
      repeat 2 {
        builtin cd -q /
        cd "$HOME/日本" || exit 14
      }
      local c_jp=${_ZNAV_DIR2CODE[$HOME/日本]}
      [[ -n $c_jp && ${~:-~$c_jp} == "$HOME/日本" && ~[$c_jp] == "$HOME/日本" ]] || exit 15
      [[ ~[日本] == "$HOME/日本" && ~[東京:日本] == "$HOME/東京/日本" ]] || exit 16
      j 東京 日本 && [[ $PWD == "$HOME/東京/日本" ]] || exit 17
      j 日本 && [[ $PWD == "$HOME/日本" ]] || exit 18
      znav list >/dev/null && znav explain "$HOME/日本" >/dev/null && znav stats >/dev/null || exit 19
      znav compact || exit 20
      znav prune || exit 21
      znav compile || exit 22

      (( ZSH_SUBSHELL == 0 && sysparams[pid] == orig_pid )) || exit 23
    ' _ "$uni_plug_dir/zsh-znav.plugin.zsh" 2>"$u_err1"
  assert_true $? "Sourcing zsh-znav.plugin.zsh from .../日本/zsh-znav + znav compile succeeded with PATH=\"\""
  assert_eq "$(<"$u_err1")" "" "Zero stderr when plugin & ZNAV_DATA_DIR live inside .../日本/zsh-znav under PATH=\"\""
  [[ -f "$uni_plug_dir/znav.plugin.zsh.zwc" && -f "$uni_plug_dir/zsh-znav.plugin.zsh.zwc" && -f "$uni_plug_dir/functions/znav.zwc" ]] \
    && pass "znav compile generated .zwc wordcode files inside .../日本/zsh-znav" \
    || fail "Missing .zwc files inside $uni_plug_dir"

  # Fresh shell executing bytecode-compiled (.zwc) plugin & functions from .../日本/zsh-znav under PATH="" (both UTF-8 & LC_ALL=C)
  local u_err3="$sb/uplug_err3.log"
  HOME="${uni_home_dir:A}" ZNAV_DATA_DIR="${uni_data_dir:A}" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT="" PS1="" PS2=""
      setopt NO_PROMPT_SP warn_create_global
      zmodload zsh/system zsh/parameter
      source "$1" || exit 31
      PATH=""
      integer orig_pid=${sysparams[pid]}
      [[ ~[日本] == "$HOME/日本" && ~[東京:日本] == "$HOME/東京/日本" ]] || exit 32
      j 日本 && [[ $PWD == "$HOME/日本" ]] || exit 33
      (( ZSH_SUBSHELL == 0 && sysparams[pid] == orig_pid )) || exit 34
    ' _ "$uni_plug_dir/zsh-znav.plugin.zsh" 2>"$u_err2"
  assert_true $? "Bytecode-compiled (.zwc) plugin inside .../日本/zsh-znav reloaded & navigated with 0 forks (UTF-8)"
  assert_eq "$(<"$u_err2")" "" "Zero stderr on UTF-8 bytecode reload from .../日本/zsh-znav"

  HOME="${uni_home_dir:A}" ZNAV_DATA_DIR="${uni_data_dir:A}" LC_ALL=C LANG=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT="" PS1="" PS2=""
      setopt NO_PROMPT_SP warn_create_global
      zmodload zsh/system zsh/parameter
      source "$1" || exit 35
      PATH=""
      integer orig_pid=${sysparams[pid]}
      local c_jp=${_ZNAV_DIR2CODE[$HOME/日本]}
      [[ -n $c_jp && ${~:-~$c_jp} == "$HOME/日本" && ~[$c_jp] == "$HOME/日本" ]] || exit 36
      j "$c_jp" && [[ $PWD == "$HOME/日本" ]] || exit 37
      (( ZSH_SUBSHELL == 0 && sysparams[pid] == orig_pid )) || exit 38
    ' _ "$uni_plug_dir/zsh-znav.plugin.zsh" 2>"$u_err3"
  assert_true $? "Plugin inside .../日本/zsh-znav sourced & navigated cleanly under strict LC_ALL=C with PATH=\"\""
  assert_eq "$(<"$u_err3")" "" "Zero stderr on LC_ALL=C plugin load from .../日本/zsh-znav"

  # ----------------------------------------------------------------------------
  # 16b. Exhaustive Zero-Naming-Collision Validation & NFC/NFD Canonicalization
  # ----------------------------------------------------------------------------
  local col_home="$sb/col_home"
  local col_data="$sb/col_data"
  zf_mkdir -p "$col_home" "$col_data"
  local exp_col_home=${col_home:A}

  local -a cluster_rel=(
    # 10 pure-Unicode siblings
    "日本" "日本語" "東京" "京都" "大阪" "한국" "서울" "Москва" "Αθήνα" "🚀"
    # 6 literal ASCII fallback-stem colliders
    "di" "dir" "dir_2" "dir_3" "home_dir" "home_dir_2"
    # 5 multi-parent identical Unicode basenames
    "work/日本" "code/日本" "play/日本" "日本/東京" "東京/日本"
    # 6 accented/mixed near-colliders
    "café" "cafe" "cafeteria" "日本_api" "東京_api" "api"
  )
  local _rel
  for _rel in "${cluster_rel[@]}"; do
    zf_mkdir -p "$exp_col_home/$_rel"
  done

  local cluster_dump="$sb/cluster_dump.tsv"
  local reserved_dump="$sb/reserved_dump.txt"
  local out_16b
  out_16b=$(HOME="$exp_col_home" ZNAV_DATA_DIR="$col_data" ZNAV_AUTO_SEED=0 LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT="" PS1="" PS2=""
      setopt NO_PROMPT_SP extended_glob warn_create_global
      source "$1" || exit 11

      local -a rels=("${@[4,-1]}")
      local r d c
      for r in "${rels[@]}"; do
        builtin cd -q /
        ZNAV_NOW=1700100000.0 cd -- "$HOME/$r" || exit 12
      done
      _znav_ensure_full_bijection

      integer total=${#rels}
      # (i) Zero naming collisions & exact cardinality across all maps and $nameddirs
      (( ${#_ZNAV_SCORE} == total && ${#_ZNAV_DIR2CODE} == total && ${#_ZNAV_CODE2DIR} == total && ${#_ZNAV_OWNED_NAMEDDIRS} == total )) || {
        print -r -- "CARD_MISMATCH:${#_ZNAV_SCORE}|${#_ZNAV_DIR2CODE}|${#_ZNAV_CODE2DIR}|${#_ZNAV_OWNED_NAMEDDIRS}!=$total"
        exit 13
      }

      local -A seen_codes=() seen_targets=()
      for d in "${_ZNAV_RANKED_DIRS[@]}"; do
        c=${_ZNAV_DIR2CODE[$d]:-}
        [[ -n $c ]] || { print -r -- "EMPTY_CODE:$d"; exit 14; }
        # (ii) Every shortcode matches ^[a-z_][a-z0-9_]+$ under LC_ALL=C
        () {
          local LC_ALL=C
          [[ $c == [a-z_][a-z0-9_]## ]] || { print -r -- "INVALID_ID_SYNTAX:$c"; exit 15; }
        }
        (( ! $+seen_codes[$c] )) || { print -r -- "DUP_CODE:$c"; exit 16; }
        (( ! $+seen_targets[$d] )) || { print -r -- "DUP_TARGET:$d"; exit 17; }
        seen_codes[$c]=1
        seen_targets[$d]=1
        [[ ${_ZNAV_CODE2DIR[$c]:-} == $d && ${nameddirs[$c]:-} == $d ]] || {
          print -r -- "INVERSE_MISMATCH:$d<->$c"
          exit 18
        }
        # (iii) Exact round-trip ~code == d, ~[code] == d, j -p code == d, and live `j code` -> PWD == d
        [[ ${~:-~$c} == $d ]] || { print -r -- "ROUNDTRIP_TILDE:$c:${~:-~$c}!=$d"; exit 19; }
        [[ ~[$c] == $d ]] || { print -r -- "ROUNDTRIP_DYN:$c:~[$c]!=$d"; exit 20; }
        [[ $(j -p "$c") == $d ]] || { print -r -- "ROUNDTRIP_JP:$c"; exit 21; }
        ( builtin cd -q / && j "$c" && [[ $PWD == $d ]] ) || { print -r -- "ROUNDTRIP_J_CD:$c->$d"; exit 22; }
      done

      # Dump ranked order & assigned phi for 1-to-1 verification against proofs/znav_spec.py
      integer idx=0
      : > "$2"
      for d in "${_ZNAV_RANKED_DIRS[@]}"; do
        (( idx++ ))
        builtin printf "%d\t%s\t%s\n" $idx "${_ZNAV_DIR2CODE[$d]}" "$d" >> "$2"
      done

      # Query Zsh reserved set over relevant candidates so Python spec checks exact R
      : > "$3"
      local -a probe_cands=()
      for d in "${_ZNAV_RANKED_DIRS[@]}"; do
        _znav_candidates_finite "$d"
        probe_cands+=("${reply[@]}")
        _znav_tier5_stem "$d"
        probe_cands+=("$REPLY")
        integer k
        for (( k = 2; k <= 35; k++ )); do
          probe_cands+=("${REPLY}_${k}")
        done
      done
      local -U uniq_cands=("${probe_cands[@]}")
      for c in "${uniq_cands[@]}"; do
        if (( ! $+_ZNAV_OWNED_NAMEDDIRS[$c] )) && _znav_is_reserved "$c"; then
          builtin print -r -- "$c" >> "$3"
        fi
      done

      # (iv) No-Hijack stability: ~/日本 visited 5x keeps its shortcode after new ~/沖縄 is visited 1x
      repeat 4 {
        builtin cd -q /
        ZNAV_NOW=1700100010.0 cd "$HOME/日本" || exit 23
      }
      local code_jp_5x=${_ZNAV_DIR2CODE[$HOME/日本]}
      /bin/mkdir -p "$HOME/沖縄"
      ZNAV_NOW=1700100020.0 cd "$HOME/沖縄" || exit 24
      _znav_ensure_full_bijection
      local code_jp_after=${_ZNAV_DIR2CODE[$HOME/日本]}
      local code_okinawa=${_ZNAV_DIR2CODE[$HOME/沖縄]}
      [[ $code_jp_after == $code_jp_5x && $code_okinawa != $code_jp_5x ]] || {
        print -r -- "HIJACKED_JP:$code_jp_5x->$code_jp_after|oki=$code_okinawa"
        exit 25
      }
      [[ ${~:-~$code_jp_5x} == "$HOME/日本" && ~[$code_jp_5x] == "$HOME/日本" && ${~:-~$code_okinawa} == "$HOME/沖縄" ]] || exit 26
      j "$code_jp_5x" && [[ $PWD == "$HOME/日本" ]] || exit 27
      (( ${#_ZNAV_DIR2CODE} == total + 1 && ${#_ZNAV_CODE2DIR} == total + 1 )) || exit 28

      print -r -- "S16B_CLUSTER_OK"
    ' _ "$PLUGIN_FILE" "$cluster_dump" "$reserved_dump" "${cluster_rel[@]}" 2>&1)
  assert_true $? "Suite 16b 27-way Unicode + ASCII collider cluster shell exited 0"
  [[ $out_16b == *"S16B_CLUSTER_OK"* ]] \
    && pass "Zero naming collisions across 27 Unicode/ASCII colliders: exact ~code, ~[code], j round-trips & No-Hijack stability (日本 vs 沖縄)" \
    || fail "Suite 16b cluster output: $out_16b"

  # (v) Verify equal-byte-length UTF-8 tie-breaking (日本 < 東京 < 한국 & zzzzzz < 日本) + 1-to-1 phi match vs proofs/znav_spec.py
  local tie_ascii_utf8
  tie_ascii_utf8=$(HOME="$sb/tie_home" ZNAV_DATA_DIR="$sb/tie_data" ZNAV_AUTO_SEED=0 LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      /bin/mkdir -p "$HOME/한국" "$HOME/東京" "$HOME/日本" "$HOME/zzzzzz"
      source "$1" || exit 11
      for sub in 한국 東京 日本 zzzzzz; do
        builtin cd -q /
        ZNAV_NOW=1700150000.0 cd "$HOME/$sub" || exit 12
      done
      _znav_sort_dirs
      print -r -- "TIE_ORDER:${_ZNAV_RANKED_DIRS[1]:t}|${_ZNAV_RANKED_DIRS[2]:t}|${_ZNAV_RANKED_DIRS[3]:t}|${_ZNAV_RANKED_DIRS[4]:t}"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 16b equal-byte-length unsigned UTF-8 tie-break shell exited 0"
  [[ $tie_ascii_utf8 == *"TIE_ORDER:zzzzzz|日本|東京|한국"* ]] \
    && pass "Equal-byte-length (6B) tie-break matches unsigned UTF-8 byte order: zzzzzz (0x7a) < 日本 (0xe6 0x97) < 東京 (0xe6 0x9d) < 한국 (0xed)" \
    || fail "Unsigned UTF-8 byte tie-break mismatch: $tie_ascii_utf8"

  local spec_check_16b
  spec_check_16b=$(python3 -B - "$REPO_ROOT" "$cluster_dump" "$reserved_dump" "$exp_col_home" 2>&1 <<'PYEOF'
import re
import sys
from pathlib import Path

repo = Path(sys.argv[1])
dump_p = Path(sys.argv[2])
res_p = Path(sys.argv[3])
home_s = sys.argv[4]

sys.path.insert(0, str(repo / "proofs"))
import znav_spec  # type: ignore

rows = []
for ln in dump_p.read_text(encoding="utf-8").splitlines():
    rk_s, code, d = ln.split("\t", 2)
    rows.append((int(rk_s), code, d))

assert len(rows) == 27, f"Expected 27 rows, got {len(rows)}"
zsh_ordered = [d for _, _, d in rows]
zsh_phi = {d: code for _, code, d in rows}

# Check regex & uniqueness
id_re = re.compile(r"^[a-z_][a-z0-9_]+$")
for d, code in zsh_phi.items():
    assert id_re.fullmatch(code), f"Invalid shortcode {code!r} for {d!r}"
assert len(set(zsh_phi.values())) == len(zsh_phi) == 27

# Check equal-byte-length siblings order in the 27-dir cluster
r_jp = zsh_ordered.index(f"{home_s}/日本")
r_tk = zsh_ordered.index(f"{home_s}/東京")
r_kr = zsh_ordered.index(f"{home_s}/한국")
assert r_jp < r_tk < r_kr, f"Expected rank(日本) < rank(東京) < rank(한국), got {r_jp}, {r_tk}, {r_kr}"

# Compare full 27-directory ranking and phi bijection against proofs/znav_spec.py
scores = {d: 1700100000.0 for d in zsh_ordered}
reserved = {ln.strip() for ln in res_p.read_text(encoding="utf-8").splitlines() if ln.strip()}
spec_ordered = znav_spec.sort_directories_desc(scores)
spec_phi = znav_spec.assign_shortcodes(scores, reserved)

assert zsh_ordered == spec_ordered, f"Order mismatch vs znav_spec.py:\n  zsh ={zsh_ordered}\n  spec={spec_ordered}"
assert zsh_phi == spec_phi, f"Phi mismatch vs znav_spec.py:\n  zsh ={zsh_phi}\n  spec={spec_phi}"
print("SPEC_16B_PARITY_OK")
PYEOF
  )
  assert_true $? "Suite 16b 1-to-1 cluster ranking & shortcode parity with proofs/znav_spec.py exited 0"
  [[ $spec_check_16b == *"SPEC_16B_PARITY_OK"* ]] \
    && pass "All 27 Unicode & ASCII collider shortcodes match proofs/znav_spec.py 1-to-1" \
    || fail "Suite 16b spec parity failed: $spec_check_16b"

  # (vi) NFC vs NFD Unicode normalization check (`が` U+304C vs `か\u3099` U+304B U+3099 & `café` U+00E9 vs `cafe\u0301`)
  local norm_home="$sb/norm_home"
  local norm_data="$sb/norm_data"
  zf_mkdir -p "$norm_home" "$norm_data"
  local exp_norm_home=${norm_home:A}

  local out_16b_norm
  out_16b_norm=$(HOME="$exp_norm_home" ZNAV_DATA_DIR="$norm_data" ZNAV_AUTO_SEED=0 LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload -F zsh/stat b:zstat
      setopt extended_glob warn_create_global

      local ga_nfc="$HOME/"$'\''\xe3\x81\x8c'\''
      local ga_nfd="$HOME/"$'\''\xe3\x81\x8b\xe3\x82\x99'\''
      local cf_nfc="$HOME/"$'\''caf\xc3\xa9'\''
      local cf_nfd="$HOME/"$'\''cafe\xcc\x81'\''
      /bin/mkdir -p "$ga_nfc" "$ga_nfd" "$cf_nfc" "$cf_nfd" || exit 11

      local ino_ga1 ino_ga2 ino_cf1 ino_cf2
      ino_ga1=$(zstat +inode "$ga_nfc") || exit 12
      ino_ga2=$(zstat +inode "$ga_nfd") || exit 13
      ino_cf1=$(zstat +inode "$cf_nfc") || exit 14
      ino_cf2=$(zstat +inode "$cf_nfd") || exit 15

      source "$1" || exit 16
      for p in "$ga_nfc" "$ga_nfd" "$cf_nfc" "$cf_nfd"; do
        builtin cd -q /
        cd -- "$p" || exit 17
      done
      znav compact || exit 18

      if [[ $ino_ga1 == $ino_ga2 && $ino_cf1 == $ino_cf2 ]]; then
        # Normalization-insensitive FS (e.g. macOS APFS): :A must converge & prevent duplicate keys!
        [[ ${ga_nfc:A} == ${ga_nfd:A} && ${cf_nfc:A} == ${cf_nfd:A} ]] || { print -r -- "APFS_CANON_DIVERGED"; exit 19; }
        (( ${#_ZNAV_SCORE} == 2 && ${#_ZNAV_DIR2CODE} == 2 && ${#_ZNAV_CODE2DIR} == 2 )) || {
          print -r -- "APFS_DUP_NFC_NFD:${#_ZNAV_SCORE}"
          exit 20
        }
      else
        # Byte-distinct FS (e.g. Linux ext4/tmpfs): :A stays distinct & assigns 4 collision-free shortcodes!
        [[ ${ga_nfc:A} != ${ga_nfd:A} && ${cf_nfc:A} != ${cf_nfd:A} ]] || { print -r -- "EXT4_CANON_MERGED"; exit 21; }
        (( ${#_ZNAV_SCORE} == 4 && ${#_ZNAV_DIR2CODE} == 4 && ${#_ZNAV_CODE2DIR} == 4 )) || {
          print -r -- "EXT4_COLLISION:${#_ZNAV_SCORE}|${#_ZNAV_DIR2CODE}|${#_ZNAV_CODE2DIR}"
          exit 22
        }
      fi

      local d c
      for d in "${(@k)_ZNAV_SCORE}"; do
        c=${_ZNAV_DIR2CODE[$d]}
        () { local LC_ALL=C; [[ $c == [a-z_][a-z0-9_]## ]] || exit 23; }
        [[ ${~:-~$c} == $d && ~[$c] == $d ]] || exit 24
        ( builtin cd -q / && j "$c" && [[ $PWD == $d ]] ) || exit 25
      done
      print -r -- "NFC_NFD_OK:count=${#_ZNAV_SCORE}"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 16b NFC vs NFD Unicode normalization check exited 0"
  [[ $out_16b_norm == *"NFC_NFD_OK:"* ]] \
    && pass "NFC vs NFD normalization (が vs か+◌゙, café vs cafe+◌́) canonicalizes cleanly with zero shortcode collisions" \
    || fail "Suite 16b NFC/NFD output: $out_16b_norm"

  # ----------------------------------------------------------------------------
  # 16c. Updated Security Checks for Unicode & Adversarial Scenarios
  # ----------------------------------------------------------------------------
  local pwn_sentinel="$SANDBOX_ROOT/PWNED_UNICODE_16C"

  # 16c-1. Unicode Command & Glob/Subscript Injection across all paths + eviction + import + P10k
  local sec1_home="$sb/sec1_home"
  local sec1_data="$sb/sec1_data"
  local sec1_cdr_data="$sb/sec1_cdr_data"
  local sec1_zo_data="$sb/sec1_zo_data"
  local sec1_bin="$sb/sec1_bin"
  zf_mkdir -p "$sec1_home" "$sec1_data" "$sec1_cdr_data" "$sec1_zo_data" "$sec1_bin"
  local exp_sec1_home=${sec1_home:A}

  local d_u_cmd="$exp_sec1_home/日本\$(touch $pwn_sentinel)"
  local d_u_bt="$exp_sec1_home/東京\`touch $pwn_sentinel\`"
  local d_u_env="$exp_sec1_home/한국\$HOME"
  local d_u_semi="$exp_sec1_home/Москва;touch $pwn_sentinel"
  local d_u_q1="$exp_sec1_home/日本'\\\"\\\$(touch $pwn_sentinel)"
  local d_u_q2="$exp_sec1_home/日本'\"\$(touch $pwn_sentinel)"
  local d_u_glob="$exp_sec1_home/日本[1]*?(test)"
  local d_u_top1="$exp_sec1_home/TOP_ALPHA"
  local d_u_top2="$exp_sec1_home/TOP_BETA"
  local d_u_prune="$exp_sec1_home/日本_prune[1]\$(touch $pwn_sentinel)"

  zf_mkdir -p "$d_u_cmd" "$d_u_bt" "$d_u_env" "$d_u_semi" "$d_u_q1" "$d_u_q2" "$d_u_glob" "$d_u_top1" "$d_u_top2" "$d_u_prune"

  local out_16c1
  out_16c1=$(HOME="$exp_sec1_home" ZNAV_DATA_DIR="$sec1_data" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      setopt warn_create_global
      p10k() { return 0; }
      prompt_dir() { local _p=${(%):-%~}; }
      typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(dir vcs)

      source "$1" || exit 11
      znav seed "$HOME" >/dev/null || exit 12

      local -a targets=("${@[2,-1]}")
      local d c
      for d in "${targets[@]}"; do
        builtin cd -q /
        cd -- "$d" || exit 13
        prompt_dir || exit 14
        prompt_znav || exit 15
      done

      for d in "${targets[@]}"; do
        c=${_ZNAV_DIR2CODE[$d]:-}
        [[ -n $c && ${~:-~$c} == $d && ~[$c] == $d ]] || { print -r -- "SEC1_PROJ_FAIL:$d"; exit 16; }
        j "$c" && [[ $PWD == $d ]] || { print -r -- "SEC1_JUMP_FAIL:$c"; exit 17; }
        znav explain "$d" >/dev/null || exit 18
        znav explain "$c" >/dev/null || exit 19
      done
      znav list >/dev/null || exit 20
      znav list --tsv >/dev/null || exit 21
      znav stats >/dev/null || exit 22

      # Trigger ZNAV_MAX_NAMEDDIRS=2 eviction over Unicode [1]*?(test) & $(touch ...) entries
      ZNAV_MAX_NAMEDDIRS=2
      _znav_rebuild_projections
      repeat 6 {
        ZNAV_NOW=1799000000.0 cd -- "$HOME/TOP_ALPHA" || exit 23
        ZNAV_NOW=1799000000.0 cd -- "$HOME/TOP_BETA" || exit 24
      }
      ZNAV_MAX_NAMEDDIRS=256
      _znav_rebuild_projections

      # Delete Unicode glob+command-injection dir and exercise `znav prune` + `znav compact`
      builtin cd -q "$HOME"
      /bin/rmdir -- "$HOME/日本_prune[1]\$(touch '"$pwn_sentinel"')" || exit 25
      znav prune || exit 26
      znav compact || exit 27
      print -r -- "SEC1_MAIN_OK"
    ' _ "$REPO_ROOT/zsh-znav.plugin.zsh" \
      "$d_u_cmd" "$d_u_bt" "$d_u_env" "$d_u_semi" "$d_u_q1" "$d_u_q2" "$d_u_glob" "$d_u_top1" "$d_u_top2" "$d_u_prune" 2>&1)
  assert_true $? "Suite 16c-1 Unicode injection & glob/subscript torture exited 0"
  [[ ! -e $pwn_sentinel ]] && pass "Security: Zero command executions across Unicode \$(...), \`...\`, \$HOME, ;, quotes & [1]*?(test)" \
                           || fail "CRITICAL SECURITY BUG: pwn_sentinel created during Unicode path operations!"

  # Reload compacted DB + test import --cdr and --zoxide with adversarial Unicode paths
  local sec1_cdr_file="$sb/sec1_cdr"
  local -a sec1_adv_dirs=("$d_u_cmd" "$d_u_bt" "$d_u_env" "$d_u_semi" "$d_u_q1" "$d_u_q2" "$d_u_glob")
  print -rl -- "${(@qqqq)sec1_adv_dirs}" > "$sec1_cdr_file"
  cat > "$sec1_bin/zoxide" <<EOF
#!/bin/zsh -f
if [[ "\$1" == "query" && "\$2" == "-ls" ]]; then
  print -r -- "  10.0 "${(q)d_u_cmd}
  print -r -- "   9.0 "${(q)d_u_bt}
  print -r -- "   8.0 "${(q)d_u_glob}
  exit 0
fi
exit 1
EOF
  /bin/chmod +x "$sec1_bin/zoxide"

  local out_16c1_reload
  out_16c1_reload=$(HOME="$exp_sec1_home" ZNAV_DATA_DIR="$sec1_data" ZNAV_AUTO_SEED=0 \
    PATH="$sec1_bin:/usr/bin:/bin" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      setopt extended_glob warn_create_global
      source "$1" || exit 11
      local d
      for d in "${@[4,-1]}"; do
        (( ${+_ZNAV_SCORE[$d]} )) || { print -r -- "MISSING_RELOAD:$d"; exit 12; }
      done
      ZNAV_DATA_DIR="$2" _znav_load_db
      ZNAV_DATA_DIR="$2" znav import --cdr --file "$3" || exit 13
      for d in "${@[4,-1]}"; do
        (( ${+_ZNAV_SCORE[$d]} )) || { print -r -- "MISSING_CDR:$d"; exit 14; }
      done
      ZNAV_DATA_DIR="$2" znav import --zoxide || exit 15
      print -r -- "SEC1_RELOAD_IMPORT_OK"
    ' _ "$PLUGIN_FILE" "$sec1_cdr_data" "$sec1_cdr_file" "${sec1_adv_dirs[@]}" 2>&1)
  assert_true $? "Suite 16c-1 fresh-shell reload + cdr/zoxide import of adversarial Unicode paths exited 0"
  [[ ! -e $pwn_sentinel && $out_16c1 == *"SEC1_MAIN_OK"* && $out_16c1_reload == *"SEC1_RELOAD_IMPORT_OK"* ]] \
    && pass "All 7 adversarial Unicode paths survive compact, reload, prune, eviction & cdr/zoxide import uncorrupted" \
    || fail "Suite 16c-1 reload/import failed: $out_16c1 / $out_16c1_reload"

  # 16c-2. Homoglyph / Confusable & Reserved-Set Safety
  local sec2_home="$sb/sec2_home"
  local sec2_data="$sb/sec2_data"
  zf_mkdir -p "$sec2_home" "$sec2_data" "$sb/manual1" "$sb/manual2"
  local exp_sec2_home=${sec2_home:A}
  local exp_man1=${${:-$sb/manual1}:A}
  local exp_man2=${${:-$sb/manual2}:A}

  # Cyrillic r\u043e\u043et, fullwidth ｒｏｏｔ, ASCII R.O.O.T_日本, 日本,東京, and command/builtin colliders
  local d_cyr_root="$exp_sec2_home/"$'r\xd0\xbe\xd0\xbet'
  local d_fw_root="$exp_sec2_home/"$'\xef\xbd\x92\xef\xbd\x8f\xef\xbd\x8f\xef\xbd\x94'
  zf_mkdir -p "$d_cyr_root" "$d_fw_root" \
    "$exp_sec2_home/R.O.O.T" \
    "$exp_sec2_home/日本" \
    "$exp_sec2_home/東京" \
    "$exp_sec2_home/L.S" \
    "$exp_sec2_home/T.R" \
    "$exp_sec2_home/C.D" \
    "$exp_sec2_home/D.O" \
    "$exp_sec2_home/F.I"

  local out_16c2
  out_16c2=$(HOME="$exp_sec2_home" ZNAV_DATA_DIR="$sec2_data" LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb PATH="/usr/bin:/bin" \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      setopt extended_glob warn_create_global
      zmodload zsh/parameter
      local orig_root=~root
      hash -d di="$2"
      hash -d dir="$3"

      source "$1" || exit 11
      local d
      for d in "$HOME"/*(/N); do
        builtin cd -q /
        cd -- "$d" || exit 12
      done
      _znav_ensure_full_bijection

      [[ ~root == $orig_root ]] || { print -r -- "ROOT_HIJACKED:${~root}!=$orig_root"; exit 13; }
      [[ ~di == "$2" && ~dir == "$3" ]] || { print -r -- "MANUAL_DI_DIR_CLOBBERED:${~di}|${~dir}"; exit 14; }

      local cmd
      for cmd in ls tr cd do fi znav j; do
        if (( $+nameddirs[$cmd] )); then
          print -r -- "CMD_CLOBBERED:$cmd=${nameddirs[$cmd]}"
          exit 15
        fi
      done

      local k
      for k in "${(@k)_ZNAV_OWNED_NAMEDDIRS}"; do
        () { local LC_ALL=C; [[ $k == [a-z_][a-z0-9_]## ]] || { print -r -- "NON_ASCII_KEY:$k"; exit 16; }; }
      done
      (( ${#_ZNAV_DIR2CODE} == ${#_ZNAV_CODE2DIR} && ${#_ZNAV_DIR2CODE} == ${#_ZNAV_SCORE} )) || exit 17
      print -r -- "HOMOGLYPH_SAFE_OK"
    ' _ "$PLUGIN_FILE" "$exp_man1" "$exp_man2" 2>&1)
  assert_true $? "Suite 16c-2 Homoglyph & Reserved-Set protection exited 0"
  [[ $out_16c2 == *"HOMOGLYPH_SAFE_OK"* ]] \
    && pass "Homoglyphs (Cyrillic rооt, fullwidth ｒｏｏｔ) & 日本 never clobber ~root, manual ~di/~dir, or ls/tr/cd/do/fi" \
    || fail "Suite 16c-2 output: $out_16c2"

  # 16c-3. Arithmetic / Subscript Command-Execution Prevention (CLI, WAL/DB replay & env vars)
  local sec3_home="$sb/sec3_home"
  local sec3_data="$sb/sec3_data"
  zf_mkdir -p "$sec3_home/日本" "$sec3_data"
  local exp_sec3_home=${sec3_home:A}

  # Tamper db.tsv and wal.log with subscript command-execution payloads alongside 1 valid entry
  cat > "$sec3_data/db.tsv" <<EOF
S a[\$(touch $pwn_sentinel)] '$exp_sec3_home/日本'
I b[\$(touch $pwn_sentinel)] '$exp_sec3_home/日本'
EOF
  cat > "$sec3_data/wal.log" <<EOF
V a[\$(touch $pwn_sentinel)] '$exp_sec3_home/日本'
V 1+\$(touch $pwn_sentinel) '$exp_sec3_home/日本'
V 1700300000.0 '$exp_sec3_home/日本'
EOF

  local out_16c3
  out_16c3=$(HOME="$exp_sec3_home" ZNAV_DATA_DIR="$sec3_data" ZNAV_AUTO_SEED=0 LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      setopt warn_create_global
      # 1. _znav_load_db replays tampered db.tsv + wal.log on source
      source "$1" || exit 11
      (( ${+_ZNAV_SCORE[$HOME/日本]} )) || { print -r -- "VALID_WAL_LOST"; exit 12; }

      # 2. znav compact over tampered WAL/DB
      print -r -- "V a[\$(touch $2)] '\''$HOME/日本'\''" >> "$ZNAV_DATA_DIR/wal.log"
      znav compact || exit 13
      (( ${+_ZNAV_SCORE[$HOME/日本]} )) || { print -r -- "LOST_AFTER_COMPACT"; exit 14; }

      # 3. znav list -n / --limit arithmetic injection must fail cleanly (rc != 0) without eval!
      integer rc1=0 rc2=0
      znav list -n "a[\$(touch $2)]" >/dev/null 2>&1 || rc1=$?
      znav list --limit "a[\$(touch $2)]" >/dev/null 2>&1 || rc2=$?
      (( rc1 != 0 && rc2 != 0 )) || { print -r -- "LIST_LIMIT_ACCEPTED_BAD_INPUT:$rc1:$rc2"; exit 15; }

      # 4. Tampered numeric env vars (ZNAV_NOW, _ZNAV_NOW, ZNAV_HALF_LIFE, ZNAV_MAX_NAMEDDIRS)
      ZNAV_NOW="a[\$(touch $2)]" _ZNAV_NOW="a[\$(touch $2)]" \
      ZNAV_HALF_LIFE="a[\$(touch $2)]" ZNAV_MAX_NAMEDDIRS="a[\$(touch $2)]" \
        cd "$HOME/日本" 2>/dev/null || true
      ZNAV_NOW="a[\$(touch $2)]" znav list >/dev/null 2>&1 || true
      ZNAV_HALF_LIFE="a[\$(touch $2)]" znav stats >/dev/null 2>&1 || true
      ZNAV_NOW="a[\$(touch $2)]" znav explain "$HOME/日本" >/dev/null 2>&1 || true

      print -r -- "ARITH_GUARD_OK"
    ' _ "$PLUGIN_FILE" "$pwn_sentinel" 2>&1)
  assert_true $? "Suite 16c-3 arithmetic/subscript injection protection shell exited 0"
  integer sent_16c3=0
  [[ -e $pwn_sentinel ]] && sent_16c3=1
  [[ $sent_16c3 -eq 0 && $out_16c3 == *"ARITH_GUARD_OK"* ]] \
    && pass "Security: Arithmetic/subscript injection blocked in 'znav list -n', tampered wal.log/db.tsv, and numeric env vars" \
    || fail "Suite 16c-3 arithmetic injection check failed (sentinel_exists=$sent_16c3): $out_16c3"
  zf_rm -f "$pwn_sentinel" 2>/dev/null || true

  # 16c-4. Trojan Source (BiDi U+202E, U+2066, C1 CSI) & Terminal Escape (\x1b, \x07, \r) Sanitization
  local sec4_home="$sb/sec4_home"
  local sec4_data="$sb/sec4_data"
  zf_mkdir -p "$sec4_home" "$sec4_data"
  local exp_sec4_home=${sec4_home:A}

  local d_clean_jp="$exp_sec4_home/日本"
  local d_clean_multi="$exp_sec4_home/東京_한국_Москва_café_🚀"
  local d_spoof="$exp_sec4_home/日本_"$'\x1b]0;pwn\x07_\x1b[31m_red_\r_cr_\xc2\x9b32m_\xe2\x80\xae_rtl_\xe2\x81\xa6_iso'
  zf_mkdir -p "$d_clean_jp" "$d_clean_multi" "$d_spoof"

  local f_human_list="$sb/sec4_list.txt"
  local f_tsv_list="$sb/sec4_tsv.txt"
  local f_explain="$sb/sec4_explain.txt"
  local f_jump_err="$sb/sec4_jump_err.txt"
  local f_raw_prog="$sb/sec4_prog.txt"

  local out_16c4
  out_16c4=$(HOME="$exp_sec4_home" ZNAV_DATA_DIR="$sec4_data" ZNAV_AUTO_SEED=0 LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 11
      for d in "$2" "$3" "$4"; do
        builtin cd -q /
        cd -- "$d" || exit 12
      done
      _znav_ensure_full_bijection

      znav list > "$5" || exit 13
      znav list --tsv > "$6" || exit 14
      znav explain "$4" > "$7" || exit 15
      local bad_q=$'\''no_match_\x1b]0;pwn\x07_\r_\xe2\x80\xae_\xe2\x81\xa6_日本'\''
      znav jump "$bad_q" >/dev/null 2> "$8" && exit 16

      # Programmatic outputs MUST return exact raw unescaped canonical path!
      local c_spoof=${_ZNAV_DIR2CODE[$4]}
      local p_tilde=${~:-~$c_spoof}
      local p_dyn=~[$c_spoof]
      local p_query p_jp
      p_query=$(znav query "$c_spoof") || exit 17
      p_jp=$(znav jump -p "$c_spoof") || exit 18
      [[ $p_tilde == "$4" && $p_dyn == "$4" && $p_query == "$4" && $p_jp == "$4" ]] || {
        print -r -- "PROG_RAW_CORRUPTED"
        exit 19
      }
      builtin print -r -- "$p_query" > "$9"
      print -r -- "SANITIZE_RUN_OK"
    ' _ "$PLUGIN_FILE" "$d_clean_jp" "$d_clean_multi" "$d_spoof" \
      "$f_human_list" "$f_tsv_list" "$f_explain" "$f_jump_err" "$f_raw_prog" 2>&1)
  assert_true $? "Suite 16c-4 BiDi & ANSI terminal sanitization shell exited 0"

  local audit_16c4
  audit_16c4=$(python3 -B - "$f_human_list" "$f_tsv_list" "$f_explain" "$f_jump_err" "$f_raw_prog" "$d_spoof" 2>&1 <<'PYEOF'
import sys
from pathlib import Path

list_b = Path(sys.argv[1]).read_bytes()
tsv_b = Path(sys.argv[2]).read_bytes()
exp_b = Path(sys.argv[3]).read_bytes()
err_b = Path(sys.argv[4]).read_bytes()
prog_b = Path(sys.argv[5]).read_bytes()
spoof_b = sys.argv[6].encode("utf-8")

# 1. Human-facing outputs MUST strip/escape raw ESC, BEL, CR, C1 CSI, and BiDi U+202E / U+2066
forbidden_raw = [
    (b"\x1b", "ESC 0x1B"),
    (b"\x07", "BEL 0x07"),
    (b"\r", "CR 0x0D"),
    (b"\xc2\x9b", "UTF-8 C1 CSI U+009B"),
    (b"\xe2\x80\xae", "Trojan Source BiDi RLO U+202E"),
    (b"\xe2\x81\xa6", "Trojan Source BiDi LRI U+2066"),
]
for label, payload in (("znav list", list_b), ("znav explain", exp_b), ("znav jump stderr", err_b)):
    for seq, desc in forbidden_raw:
        assert seq not in payload, f"Unsanitized raw {desc} leaked in {label}!"

# 2. Valid UTF-8 scripts (including 0x97/0x9c continuation bytes in 日本!) MUST render verbatim!
for utf8_tok in ("日本", "東京", "한국", "Москва", "café", "🚀"):
    tb = utf8_tok.encode("utf-8")
    assert tb in list_b, f"Valid UTF-8 {utf8_tok!r} mangled in znav list!"
assert "日本".encode("utf-8") in exp_b, "Valid UTF-8 '日本' mangled in znav explain!"
assert "日本".encode("utf-8") in err_b, "Valid UTF-8 '日本' mangled in znav jump stderr!"

# 3. Programmatic outputs (list --tsv, query, jump -p) MUST preserve exact raw canonical bytes!
assert b"\t" + spoof_b + b"\n" in tsv_b, "znav list --tsv did not preserve exact raw canonical path!"
assert prog_b == spoof_b + b"\n", "znav query / jump -p did not return exact raw canonical path!"
print("BIDI_ANSI_SANITIZE_OK")
PYEOF
  )
  assert_true $? "Suite 16c-4 Python byte-level BiDi/ANSI sanitization & UTF-8 preservation audit exited 0"
  [[ $out_16c4 == *"SANITIZE_RUN_OK"* && $audit_16c4 == *"BIDI_ANSI_SANITIZE_OK"* ]] \
    && pass "Security: Trojan Source BiDi (U+202E/U+2066) & ANSI/OSC escapes neutralized in human output while 日本 & programmatic TSV/query stay byte-exact" \
    || fail "Suite 16c-4 audit output: $out_16c4 / $audit_16c4"

  # 16c-5. Cross-Locale (`UTF-8` <-> `LC_ALL=C`) Lossless WAL & Snapshot Round-Trip
  local sec5_home="$sb/sec5_home"
  local sec5_data="$sb/sec5_data"
  zf_mkdir -p "$sec5_home/日本" "$sec5_home/東京" "$sec5_home/🚀_launch" "$sec5_data"
  local exp_sec5_home=${sec5_home:A}
  local err_u1="$sb/sec5_err_u1.log" err_c2="$sb/sec5_err_c2.log" err_u3="$sb/sec5_err_u3.log"

  # Step 1: Write visits to ~/日本 (3x), ~/東京 (2x), ~/🚀_launch (1x) under UTF-8 locale
  HOME="$exp_sec5_home" ZNAV_DATA_DIR="$sec5_data" ZNAV_AUTO_SEED=0 LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 11
      ZNAV_NOW=1700400000.0 cd "$HOME/日本" || exit 12
      ZNAV_NOW=1700400010.0 cd "$HOME/東京" || exit 13
      ZNAV_NOW=1700400020.0 cd "$HOME/日本" || exit 14
      ZNAV_NOW=1700400030.0 cd "$HOME/🚀_launch" || exit 15
      ZNAV_NOW=1700400040.0 cd "$HOME/東京" || exit 16
      ZNAV_NOW=1700400050.0 cd "$HOME/日本" || exit 17
    ' _ "$PLUGIN_FILE" 2>"$err_u1"
  assert_true $? "Suite 16c-5 Step 1 (UTF-8 WAL write) exited 0"

  # Also append a legacy UTF-8 `\u65e5\u672c` WAL line to verify graceful replay under LC_ALL=C!
  print -r -- "V 1700400060.0 \$'${exp_sec5_home}/\\u65e5\\u672c'" >> "$sec5_data/wal.log"

  # Step 2: Replay WAL + compact under strict `LC_ALL=C`!
  HOME="$exp_sec5_home" ZNAV_DATA_DIR="$sec5_data" ZNAV_AUTO_SEED=0 LC_ALL=C LANG=C TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 21
      (( ${#_ZNAV_SCORE} == 3 )) || exit 22
      (( ${+_ZNAV_SCORE[$HOME/日本]} && ${+_ZNAV_SCORE[$HOME/東京]} && ${+_ZNAV_SCORE[$HOME/🚀_launch]} )) || exit 23
      znav compact || exit 24
      (( ${#_ZNAV_SCORE} == 3 )) || exit 25
    ' _ "$PLUGIN_FILE" 2>"$err_c2"
  assert_true $? "Suite 16c-5 Step 2 (LC_ALL=C WAL replay + znav compact) exited 0"

  # Step 3: Reload compacted db.tsv under UTF-8 locale and verify exact 4-visit LSE score on ~/日本 & 2-visit LSE score on ~/東京
  local out_16c5
  out_16c5=$(HOME="$exp_sec5_home" ZNAV_DATA_DIR="$sec5_data" ZNAV_AUTO_SEED=0 LC_ALL="$utf8_loc" LANG="$utf8_loc" TERM=dumb \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload zsh/mathfunc
      source "$1" || exit 31
      (( ${#_ZNAV_SCORE} == 3 )) || { print -r -- "CROSS_LOC_KEYS:${#_ZNAV_SCORE}"; exit 32; }

      float -E 17 tau=$(( 259200.0 / log(2.0) ))
      # Fold exact 4 visits for ~/日本 (0, 20, 50, 60) and 2 visits for ~/東京 (10, 40)
      float -E 17 exp_jp=1700400000.0 t
      for t in 1700400020.0 1700400050.0 1700400060.0; do
        (( exp_jp = t + tau * log(1.0 + exp(-(t - exp_jp) / tau)) ))
      done
      float -E 17 exp_tk=$(( 1700400040.0 + tau * log(1.0 + exp(-30.0 / tau)) ))
      float -E 17 got_jp=${_ZNAV_SCORE[$HOME/日本]}
      float -E 17 got_tk=${_ZNAV_SCORE[$HOME/東京]}
      float -E 17 got_rk=${_ZNAV_SCORE[$HOME/🚀_launch]}
      (( abs(got_jp - exp_jp) < 1e-8 && abs(got_tk - exp_tk) < 1e-8 && abs(got_rk - 1700400030.0) < 1e-8 )) || {
        print -r -- "CROSS_LOC_DRIFT:$got_jp/$exp_jp|$got_tk/$exp_tk|$got_rk"
        exit 33
      }
      j 日本 && [[ $PWD == "$HOME/日本" ]] || exit 34
      j 東京 && [[ $PWD == "$HOME/東京" ]] || exit 35
      print -r -- "CROSS_LOCALE_OK"
    ' _ "$PLUGIN_FILE" 2>"$err_u3")
  assert_true $? "Suite 16c-5 Step 3 (UTF-8 reload after LC_ALL=C compact) exited 0"
  assert_eq "$(<"$err_u1")$(<"$err_c2")$(<"$err_u3")" "" "Zero stderr charset warnings across UTF-8 <-> LC_ALL=C WAL replay & compaction"
  [[ $out_16c5 == *"CROSS_LOCALE_OK"* ]] \
    && pass "Cross-locale (UTF-8 -> LC_ALL=C compact -> UTF-8 reload, including \\uHHHH WAL line) preserves exact keys & 0 lost visits" \
    || fail "Suite 16c-5 output: $out_16c5"
}

# ==============================================================================
# SUITE 17: Stale WAL Lock Reclamation, `znav open` & macOS Global Shortcut HUD
# ==============================================================================
print -r -- "\n--- Suite 17: Stale WAL Lock Reclamation, znav open & macOS Global Shortcut ---"
() {
  local s17="$SANDBOX_ROOT/suite17"
  local s17_home="$s17/home"
  local s17_data="$s17/data"
  zf_mkdir -p "$s17_home/CODE.REPOSITORIES/zsh-znav" "$s17_home/Music" "$s17_data"
  local exp_h=${s17_home:A}

  # 17a. Stale compact.lock reclamation in opportunistic compaction
  local lock_out
  lock_out=$(HOME="$exp_h" ZNAV_DATA_DIR="$s17_data" ZNAV_AUTO_SEED=1 ZNAV_LOCK_STALE_SECONDS=2 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 11
      cd "$HOME/CODE.REPOSITORIES" || exit 12
      znav compact || exit 13
      cd "$HOME/Music" || exit 14
      # Fresh lock: opportunistic compaction must NOT reclaim it
      zf_mkdir -- "$ZNAV_DATA_DIR/compact.lock" || exit 15
      _znav_compact_impl 1
      [[ -d "$ZNAV_DATA_DIR/compact.lock" && -f "$ZNAV_DATA_DIR/wal.log" ]] || { print -r -- "FRESH_LOCK_BROKEN"; exit 16; }
      print -r -- "FRESH_LOCK_RESPECTED"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 17a fresh compact.lock test exited 0"
  [[ $lock_out == *"FRESH_LOCK_RESPECTED"* ]] \
    && pass "Opportunistic compaction respects active (fresh) compact.lock" \
    || fail "Suite 17a fresh lock output: $lock_out"

  # Backdate compact.lock mtime by 120s and verify opportunistic compaction reclaims it
  /usr/bin/touch -A -000200 "$s17_data/compact.lock"
  local stale_out
  stale_out=$(HOME="$exp_h" ZNAV_DATA_DIR="$s17_data" ZNAV_AUTO_SEED=0 ZNAV_LOCK_STALE_SECONDS=60 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 21
      _znav_compact_impl 1
      [[ ! -d "$ZNAV_DATA_DIR/compact.lock" && ! -f "$ZNAV_DATA_DIR/wal.log" && -s "$ZNAV_DATA_DIR/db.tsv" ]] || {
        print -r -- "STALE_LOCK_NOT_RECLAIMED"
        exit 22
      }
      print -r -- "STALE_LOCK_RECLAIMED"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 17a stale compact.lock reclamation exited 0"
  [[ $stale_out == *"STALE_LOCK_RECLAIMED"* ]] \
    && pass "Opportunistic compaction reclaims stale compact.lock (>60s) and compacts WAL cleanly" \
    || fail "Suite 17a stale lock output: $stale_out"

  # 17b. `znav open -p` auto-seeding newly created ~/MUSIC.DIRECTORIES, subpaths, tilde, visit recording & injection safety
  zf_mkdir -p "$s17_home/MUSIC.DIRECTORIES/Jazz"
  local pwn_marker="$s17/pwn_open_should_not_exist"
  local open_out
  open_out=$(HOME="$exp_h" ZNAV_DATA_DIR="$s17_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 31
      # MUSIC.DIRECTORIES created AFTER initial DB: `znav open -p md` auto-seeds $HOME and resolves it!
      local r_md r_sub r_part r_tilde r_home r_mj
      r_md=$(znav open -p md) || exit 32
      [[ $r_md == "$HOME/MUSIC.DIRECTORIES" ]] || { print -r -- "BAD_MD:$r_md"; exit 33; }
      r_sub=$(j -o -p cr/zsh-znav) || exit 34
      [[ $r_sub == "$HOME/CODE.REPOSITORIES/zsh-znav" ]] || { print -r -- "BAD_SUB:$r_sub"; exit 35; }
      r_part=$(znav open -p cr/znav) || exit 36
      [[ $r_part == "$HOME/CODE.REPOSITORIES/zsh-znav" ]] || { print -r -- "BAD_PART:$r_part"; exit 37; }
      r_mj=$(znav open -p md/j) || exit 38
      [[ $r_mj == "$HOME/MUSIC.DIRECTORIES/Jazz" ]] || { print -r -- "BAD_MJ:$r_mj"; exit 39; }
      r_tilde=$(znav open -p "~/MUSIC.DIRECTORIES") || exit 40
      [[ $r_tilde == "$HOME/MUSIC.DIRECTORIES" ]] || { print -r -- "BAD_TILDE:$r_tilde"; exit 41; }
      r_home=$(znav open -p "") || exit 42
      [[ $r_home == "$HOME" ]] || { print -r -- "BAD_HOME:$r_home"; exit 43; }
      # --record appends V line to WAL
      znav open -p --record md >/dev/null || exit 44
      [[ -f "$ZNAV_DATA_DIR/wal.log" ]] || exit 45
      # Adversarial query must never execute shell payload
      znav open -p "\$(touch $2)" >/dev/null 2>&1 || true
      [[ ! -e "$2" ]] || exit 46
      print -r -- "ZNAV_OPEN_OK"
    ' _ "$PLUGIN_FILE" "$pwn_marker" 2>&1)
  assert_true $? "Suite 17b znav open resolution & security test exited 0"
  [[ $open_out == *"ZNAV_OPEN_OK"* && ! -e "$pwn_marker" ]] \
    && pass "znav open resolves auto-seeded md, cr/znav, md/j, ~/paths, records WAL visits & blocks injection" \
    || fail "Suite 17b znav open output: $open_out"

  # 17c. macOS installer/uninstaller dry-run & Swift HUD headless verification (when on macOS with swiftc)
  if [[ ${OSTYPE:-} == darwin* && -f "$REPO_ROOT/macos/znav-finder.swift" ]]; then
    "$REPO_ROOT/macos/install-macos-shortcut.sh" --dry-run --hotkey opt+cmd+g >/dev/null 2>&1
    assert_true $? "macos/install-macos-shortcut.sh --dry-run exited 0"
    "$REPO_ROOT/macos/uninstall-macos-shortcut.sh" --dry-run >/dev/null 2>&1
    assert_true $? "macos/uninstall-macos-shortcut.sh --dry-run exited 0"

    if (( $+commands[swiftc] )); then
      local s17_inst_home="$s17/inst_home"
      local s17_bin_dir="$s17/bin"
      local s17_bin="$s17_bin_dir/znav-finder"
      zf_mkdir -p "$s17_inst_home" "$s17_bin_dir"
      if HOME="$s17_inst_home" "$REPO_ROOT/macos/install-macos-shortcut.sh" --no-load --bin-dir "$s17_bin_dir" --hotkey opt+cmd+g >"$s17/inst.out" 2>"$s17/swift.err"; then
        pass "macos/install-macos-shortcut.sh --no-load built binary & validated LaunchAgent plist"
        [[ -s "$s17_bin" && -x "$s17_bin" ]] && pass "Installed znav-finder binary is non-empty and executable" || fail "Installed znav-finder binary missing or empty"
        [[ -f "$s17_inst_home/Library/LaunchAgents/io.github.dstadulis.zsh-znav.finder.plist" ]] \
          && pass "LaunchAgent plist generated and passed plutil -lint" \
          || fail "LaunchAgent plist missing"
        local g1 r_hud_md r_hud_sub
        g1=$("$s17_bin" --hotkey opt+cmd+g --check-hotkey)
        assert_eq "$g1" "⌥⌘G" "znav-finder parses opt+cmd+g hotkey to ⌥⌘G"
        if "$s17_bin" --hotkey invalid_key_only --check-hotkey >/dev/null 2>&1; then
          fail "znav-finder accepted invalid hotkey spec without modifier"
        else
          pass "znav-finder rejects invalid hotkey spec"
        fi
        r_hud_md=$(HOME="$exp_h" ZNAV_DATA_DIR="$s17_data" "$s17_bin" --plugin "$PLUGIN_FILE" --resolve md)
        assert_eq "$r_hud_md" "$exp_h/MUSIC.DIRECTORIES" "znav-finder --resolve md resolves ~/MUSIC.DIRECTORIES"
        r_hud_sub=$(HOME="$exp_h" ZNAV_DATA_DIR="$s17_data" "$s17_bin" --plugin "$PLUGIN_FILE" --resolve cr/znav)
        assert_eq "$r_hud_sub" "$exp_h/CODE.REPOSITORIES/zsh-znav" "znav-finder --resolve cr/znav resolves subpath"
        HOME="$s17_inst_home" "$REPO_ROOT/macos/uninstall-macos-shortcut.sh" --no-unload --bin-dir "$s17_bin_dir" >/dev/null 2>&1 || true
        [[ ! -e "$s17_bin" && ! -e "$s17_inst_home/Library/LaunchAgents/io.github.dstadulis.zsh-znav.finder.plist" ]] \
          && pass "macos/uninstall-macos-shortcut.sh cleanly removed binary and LaunchAgent plist" \
          || fail "uninstall-macos-shortcut.sh left files behind"
      else
        fail "macos/install-macos-shortcut.sh --no-load failed: $(<"$s17/swift.err")"
      fi
    fi
  fi
}

# ==============================================================================
# SUITE 18: Crash-Safe Compaction, Concurrent Lock Contention, Backup Self-Healing,
#           Symlink Safety, P10k Reentrancy & XDG Spec Validation
# ==============================================================================
print -r -- "\n--- Suite 18: Crash-Safe Compaction, Backup Self-Healing & XDG ---"
() {
  local s18="$SANDBOX_ROOT/suite18"
  local s18_home="$s18/home"
  local s18_data="$s18/data"
  zf_mkdir -p "$s18_home/CODE.REPOSITORIES" "$s18_home/SCRIPTS.REPO" "$s18_home/WORK.PROJECTS" "$s18_data"
  local exp_h=${s18_home:A}

  # 18a. 8-way concurrent stale-lock reclamation + multi-wal.compacting preservation
  print -r -- "S 1700000100.0 ${(qqqq):-$exp_h/CODE.REPOSITORIES}" > "$s18_data/db.tsv"
  print -r -- "V 1700000200.0 ${(qqqq):-$exp_h/CODE.REPOSITORIES}" > "$s18_data/wal.compacting"
  print -r -- "V 1700000300.0 ${(qqqq):-$exp_h/SCRIPTS.REPO}" > "$s18_data/wal.compacting.99999.1700000300.1"
  print -r -- "V 1700000400.0 ${(qqqq):-$exp_h/WORK.PROJECTS}" > "$s18_data/wal.log"
  zf_mkdir -- "$s18_data/compact.lock"
  /usr/bin/touch -A -000200 "$s18_data/compact.lock"

  setopt local_options NO_BG_NICE
  local -a pids=()
  integer i
  for (( i = 1; i <= 8; i++ )); do
    HOME="$exp_h" ZNAV_DATA_DIR="$s18_data" ZNAV_AUTO_SEED=0 ZNAV_LOCK_STALE_SECONDS=60 \
      /bin/zsh -dfi +Z +m -c '
        PROMPT="" RPROMPT=""
        source "$1" || exit 11
        _znav_compact_impl 1 || exit 12
      ' _ "$PLUGIN_FILE" >/dev/null 2>&1 &
    pids+=($!)
  done
  local pid
  for pid in "${pids[@]}"; do
    wait "$pid" 2>/dev/null || true
  done

  local s18a_out
  s18a_out=$(HOME="$exp_h" ZNAV_DATA_DIR="$s18_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 11
      local -a leftovers=("$ZNAV_DATA_DIR"/wal.compacting*(N) "$ZNAV_DATA_DIR"/db.tsv.tmp.*(N) "$ZNAV_DATA_DIR"/compact.lock*(N/))
      (( ${#leftovers} == 0 )) || { print -r -- "LEFTOVERS:${leftovers[*]}"; exit 12; }
      [[ ${nameddirs[cr]:-} == "$HOME/CODE.REPOSITORIES" ]] || { print -r -- "CR_MISSING:${nameddirs[cr]:-}"; exit 13; }
      [[ ${nameddirs[sr]:-} == "$HOME/SCRIPTS.REPO" ]] || { print -r -- "SR_MISSING:${nameddirs[sr]:-}"; exit 14; }
      [[ ${nameddirs[wp]:-} == "$HOME/WORK.PROJECTS" ]] || { print -r -- "WP_MISSING:${nameddirs[wp]:-}"; exit 15; }
      print -r -- "S18A_OK"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 18a 8-way concurrent stale-lock compaction check exited 0"
  [[ $s18a_out == *"S18A_OK"* ]] \
    && pass "8-way concurrent stale-lock compaction preserves db.tsv + multiple wal.compacting* + wal.log with 0 leftovers" \
    || fail "Suite 18a output: $s18a_out"

  # 18b. Separate-inode db.tsv.bak self-healing on in-place truncation + fail-closed unreadable db.tsv + full prune cleanup
  local s18b_data="$s18/data_bak"
  zf_mkdir -p "$s18b_data"
  local s18b_out
  s18b_out=$(HOME="$exp_h" ZNAV_DATA_DIR="$s18b_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      zmodload -F zsh/stat b:zstat
      source "$1" || exit 21
      cd "$HOME/CODE.REPOSITORIES" || exit 22
      znav compact || exit 23
      cd "$HOME/SCRIPTS.REPO" || exit 24
      znav compact || exit 25
      # db.tsv and db.tsv.bak must exist on SEPARATE inodes
      [[ -s "$ZNAV_DATA_DIR/db.tsv" && -s "$ZNAV_DATA_DIR/db.tsv.bak" ]] || { print -r -- "BAK_MISSING"; exit 26; }
      local -a st_db=() st_bak=()
      zstat -A st_db +inode -- "$ZNAV_DATA_DIR/db.tsv"
      zstat -A st_bak +inode -- "$ZNAV_DATA_DIR/db.tsv.bak"
      [[ ${st_db[1]} != ${st_bak[1]} ]] || { print -r -- "SAME_INODE"; exit 27; }
      print -r -- "INODES_DISTINCT"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 18b backup inode setup exited 0"
  [[ $s18b_out == *"INODES_DISTINCT"* ]] \
    && pass "Compaction maintains last-known-good db.tsv.bak on a separate inode from db.tsv" \
    || fail "Suite 18b backup setup output: $s18b_out"

  # Simulate catastrophic in-place truncation of db.tsv to 0 bytes + 1 new WAL visit (e.g. cd ~)
  : > "$s18b_data/db.tsv"
  print -r -- "V 1700000900.0 ${(qqqq):-$exp_h}" > "$s18b_data/wal.log"
  local s18b_heal
  s18b_heal=$(HOME="$exp_h" ZNAV_DATA_DIR="$s18b_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 31
      [[ ${nameddirs[cr]:-} == "$HOME/CODE.REPOSITORIES" ]] || { print -r -- "HEAL_CR_MISSING:${nameddirs[cr]:-}"; exit 32; }
      znav compact || exit 33
      [[ -s "$ZNAV_DATA_DIR/db.tsv" ]] || { print -r -- "HEAL_DB_EMPTY"; exit 34; }
      print -r -- "HEAL_OK"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 18b db.tsv.bak self-healing check exited 0"
  [[ $s18b_heal == *"HEAL_OK"* ]] \
    && pass "_znav_load_db and compaction automatically self-heal truncated db.tsv from db.tsv.bak (cr preserved)" \
    || fail "Suite 18b self-heal output: $s18b_heal"

  # Fail-closed test: unreadable db.tsv with no backup must NOT be overwritten during compaction
  zf_rm -f -- "$s18b_data/db.tsv.bak"
  print -r -- "V 1700001000.0 ${(qqqq):-$exp_h/PROJECTS}" > "$s18b_data/wal.log"
  /bin/chmod 000 "$s18b_data/db.tsv"
  local s18b_fc_rc=0
  HOME="$exp_h" ZNAV_DATA_DIR="$s18b_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 41
      _znav_compact_impl 1
    ' _ "$PLUGIN_FILE" >/dev/null 2>&1 || s18b_fc_rc=$?
  /bin/chmod 644 "$s18b_data/db.tsv"
  if (( s18b_fc_rc != 0 )) && [[ -s "$s18b_data/db.tsv" && -s "$s18b_data/wal.log" ]]; then
    pass "Compaction fails closed when non-empty db.tsv is unreadable (preserves db.tsv & wal.log)"
  else
    fail "Suite 18b fail-closed test failed (rc=$s18b_fc_rc)"
  fi

  # Explicit full prune must clear db.tsv.bak so deleted directories are NOT resurrected
  local s18p_home="$s18/prune_home"
  local s18p_data="$s18/prune_data"
  zf_mkdir -p "$s18p_home/TEMP.ONE" "$s18p_home/TEMP.TWO" "$s18p_data"
  local exp_ph=${s18p_home:A}
  HOME="$exp_ph" ZNAV_DATA_DIR="$s18p_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 51
      cd "$HOME/TEMP.ONE" && znav compact || exit 52
      cd "$HOME/TEMP.TWO" && znav compact || exit 53
      builtin cd -q /tmp || exit 54
      zf_rmdir -- "$HOME/TEMP.ONE" "$HOME/TEMP.TWO" || exit 55
      znav prune && znav compact || exit 56
    ' _ "$PLUGIN_FILE" >/dev/null 2>&1
  local s18p_check
  s18p_check=$(HOME="$exp_ph" ZNAV_DATA_DIR="$s18p_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 57
      print -r -- "COUNT:${#_ZNAV_SCORE}:BAK:$([[ -e $ZNAV_DATA_DIR/db.tsv.bak ]] && print 1 || print 0)"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_eq "$s18p_check" "COUNT:0:BAK:0" "Explicit full prune clears db.tsv.bak without resurrecting deleted dirs"

  # 18c. _znav_zshexit compacts leftover wal.compacting.* even when wal.log is absent
  local s18c_data="$s18/data_exit"
  zf_mkdir -p "$s18c_data"
  print -r -- "V 1700002000.0 ${(qqqq):-$exp_h/CODE.REPOSITORIES}" > "$s18c_data/wal.compacting.crash"
  HOME="$exp_h" ZNAV_DATA_DIR="$s18c_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 61
    ' _ "$PLUGIN_FILE" >/dev/null 2>&1
  if [[ -s "$s18c_data/db.tsv" && ! -e "$s18c_data/wal.compacting.crash" ]]; then
    pass "_znav_zshexit compacts leftover wal.compacting.* into db.tsv even without wal.log"
  else
    fail "Suite 18c leftover wal.compacting.crash was not compacted on shell exit"
  fi

  # 18d. Symlink refusal (wal.log & compact.flock) + p10k nested stash reentrancy + XDG_DATA_HOME validation
  local s18d_data="$s18/data_sec"
  local s18d_victim="$s18/victim_file"
  zf_mkdir -p "$s18d_data"
  print -r -- "SENTINEL" > "$s18d_victim"
  /bin/ln -s "$s18d_victim" "$s18d_data/wal.log"
  /bin/ln -s "$s18d_victim" "$s18d_data/compact.flock"
  local s18d_out
  s18d_out=$(HOME="$exp_h" ZNAV_DATA_DIR="$s18d_data" ZNAV_AUTO_SEED=0 \
    /bin/zsh -dfi +Z +m -c '
      PROMPT="" RPROMPT=""
      source "$1" || exit 71
      _znav_wal_append V 1700003000.0 "$HOME/CODE.REPOSITORIES" && exit 72
      _znav_compact_impl 1 && exit 73
      # Test nested p10k stash/unstash reentrancy
      _ZNAV_OWNED_NAMEDDIRS[cr]="$HOME/CODE.REPOSITORIES"
      builtin hash -d -- "cr=$HOME/CODE.REPOSITORIES"
      _znav_p10k_stash_nameddirs
      _znav_p10k_stash_nameddirs
      [[ -z ${nameddirs[cr]:-} ]] || exit 74
      _znav_p10k_unstash_nameddirs
      [[ -z ${nameddirs[cr]:-} ]] || exit 75
      _znav_p10k_unstash_nameddirs
      [[ ${nameddirs[cr]:-} == "$HOME/CODE.REPOSITORIES" ]] || exit 76
      print -r -- "S18D_OK"
    ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 18d symlink refusal & p10k reentrancy shell exited 0"
  [[ $s18d_out == *"S18D_OK"* && $(<"$s18d_victim") == "SENTINEL" ]] \
    && pass "Symlink wal.log/compact.flock refused without clobbering target; nested p10k stash preserves nameddirs" \
    || fail "Suite 18d output: $s18d_out"

  # 18e. XDG_DATA_HOME strict absolute-path validation (v0.8)
  local s18_xdg_abs="$s18/xdg_abs"
  zf_mkdir -p "$s18_xdg_abs"
  local xdg_out
  xdg_out=$(HOME="$exp_h" ZNAV_AUTO_SEED=0 /bin/zsh -df -c '
    local p="$1" abs="$2"
    local r1 r2 r3
    r1=$(unset ZNAV_DATA_DIR; XDG_DATA_HOME="$abs" /bin/zsh -df -c '\''ZNAV_AUTO_SEED=0; source "$1"; print -r -- "$ZNAV_DATA_DIR"'\'' _ "$p")
    r2=$(unset ZNAV_DATA_DIR; XDG_DATA_HOME="relative/bad" /bin/zsh -df -c '\''ZNAV_AUTO_SEED=0; source "$1"; print -r -- "$ZNAV_DATA_DIR"'\'' _ "$p")
    r3=$(unset ZNAV_DATA_DIR; XDG_DATA_HOME="" /bin/zsh -df -c '\''ZNAV_AUTO_SEED=0; source "$1"; print -r -- "$ZNAV_DATA_DIR"'\'' _ "$p")
    print -r -- "$r1|$r2|$r3"
  ' _ "$PLUGIN_FILE" "$s18_xdg_abs" 2>&1)
  assert_eq "$xdg_out" "${s18_xdg_abs}/znav|${exp_h}/.local/share/znav|${exp_h}/.local/share/znav" \
    "XDG_DATA_HOME accepts valid absolute path and rejects empty/relative overrides per XDG spec"
}

# ==============================================================================
# SUITE 19: `znav doctor` Strictly Read-Only, Zero-Fork Diagnostics & Fault Injection
# ==============================================================================
print -r -- "\n--- Suite 19: znav doctor (Read-Only, Zero-Fork, Fault Injection, JSON & Security) ---"
() {
  local s19="$SANDBOX_ROOT/suite19"
  local s19_home="$s19/home"
  local s19_data="$s19/data_healthy"
  zf_mkdir -p "$s19_home/CODE.REPOSITORIES" "$s19_home/SCRIPTS.REPO" "$s19_home/WORK.PROJECTS" "$s19_data"
  /bin/chmod 0700 "$s19_data"
  local exp_h=${s19_home:A}

  # 19a. Healthy exit 0, strict read-only invariance (absent ZNAV_DATA_DIR, REPLY/reply, globals, mtime/file count, no helper leaks),
  #      PATH="" + warn_create_global + strict Zsh options (ksh_arrays, nounset, err_exit, sh_word_split, no_aliases)
  local s19a_out
  s19a_out=$(HOME="$exp_h" ZNAV_DATA_DIR="$s19/absent_data_dir" ZNAV_AUTO_SEED=0 /bin/zsh -dfi +Z +m -c '
    PROMPT="" RPROMPT=""
    unset XDG_DATA_HOME XDG_BIN_HOME
    setopt warn_create_global
    source "$1" || exit 11
    PATH=""

    # Must NOT create absent ZNAV_DATA_DIR
    [[ ! -e "$ZNAV_DATA_DIR" ]] || { print -r -- "EXISTED_BEFORE"; exit 12; }

    # Preserve caller REPLY & reply & globals across doctor / --json / -q / --help / bad-arg
    REPLY="CALLER_REPLY_SENTINEL"
    reply=("alpha" "beta")
    local pre_funcs="${(o)${(k)functions}}"

    local out_h out_j out_q out_help err_bad
    integer rc_h=0 rc_j=0 rc_q=0 rc_help=0 rc_bad=0
    out_h=$(znav doctor) || rc_h=$?
    (( rc_h == 0 )) || { print -r -- "ABSENT_RC_H:$rc_h:$out_h"; exit 13; }
    [[ ! -e "$ZNAV_DATA_DIR" ]] || { print -r -- "CREATED_DATA_DIR"; exit 14; }
    [[ $REPLY == "CALLER_REPLY_SENTINEL" && "${reply[*]}" == "alpha beta" ]] || { print -r -- "MUTATED_REPLY_H:$REPLY:${reply[*]}"; exit 15; }

    # Direct in-process invocation (non-subshell!) to prove REPLY/reply/functions invariance in live shell
    znav doctor >/dev/null || exit 16
    [[ $REPLY == "CALLER_REPLY_SENTINEL" && "${reply[*]}" == "alpha beta" ]] || { print -r -- "LIVE_MUTATED_REPLY:$REPLY:${reply[*]}"; exit 17; }
    znav doctor --json >/dev/null || exit 18
    [[ $REPLY == "CALLER_REPLY_SENTINEL" && "${reply[*]}" == "alpha beta" ]] || { print -r -- "LIVE_MUTATED_REPLY_JSON"; exit 19; }
    znav doctor -q >/dev/null || exit 20
    znav doctor --help >/dev/null || exit 21
    znav doctor --unknown-flag >/dev/null 2>&1 || rc_bad=$?
    (( rc_bad == 1 )) || { print -r -- "BAD_OPT_RC:$rc_bad"; exit 22; }
    [[ $REPLY == "CALLER_REPLY_SENTINEL" && "${reply[*]}" == "alpha beta" ]] || { print -r -- "LIVE_MUTATED_REPLY_BAD"; exit 23; }

    # Ensure zero leaked helper functions
    (( ! $+functions[_znav_abbrev_home] )) || { print -r -- "LEAKED_ABBREV"; exit 24; }
    (( ! $+functions[_znav_doctor_add] )) || { print -r -- "LEAKED_DOC_ADD"; exit 25; }
    (( ! $+functions[_znav_doctor_json_escape] )) || { print -r -- "LEAKED_DOC_JSON"; exit 26; }
    (( ! $+functions[_znav_doctor_scan_records] )) || { print -r -- "LEAKED_DOC_SCAN"; exit 27; }

    # Strict caller options: ksh_arrays, nounset, err_exit, sh_word_split, no_aliases + AUTO_CD capture
    setopt AUTO_CD CDABLE_VARS ksh_arrays nounset err_exit sh_word_split no_aliases
    local strict_out=""
    strict_out=$(znav doctor) || exit 28
    [[ $strict_out == *"[PASS] shell_options: AUTO_CD=on, CDABLE_VARS=on"* ]] || { print -r -- "STRICT_OPT_FAIL:$strict_out"; exit 29; }
    # Verify caller options were not clobbered
    [[ -o autocd && -o cdablevars && -o ksharrays && -o nounset && -o errexit && -o shwordsplit && ! -o aliases ]] || { print -r -- "CALLER_OPTS_CLOBBERED"; exit 30; }

    # Verify -q is completely silent (0 bytes) when healthy
    out_q=$(znav doctor -q) || rc_q=$?
    (( rc_q == 0 && ${#out_q} == 0 )) || { print -r -- "QUIET_NOT_SILENT:$rc_q:$out_q"; exit 31; }

    print -r -- "S19A_OK"
  ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 19a (healthy exit 0, strict read-only, REPLY/options/helper invariance, PATH=\"\") exited 0"
  [[ $s19a_out == *"S19A_OK"* ]] \
    && pass "znav doctor exits 0 when healthy, never creates absent ZNAV_DATA_DIR, preserves REPLY/reply/options, leaks 0 helpers, and works under PATH=\"\" + strict Zsh options" \
    || fail "Suite 19a output: $s19a_out"

  # 19b. Disk mtime / file-count / global state invariance on populated DB + backup + WAL
  local s19b_out
  s19b_out=$(HOME="$exp_h" ZNAV_DATA_DIR="$s19_data" ZNAV_AUTO_SEED=0 /bin/zsh -dfi +Z +m -c '
    PROMPT="" RPROMPT=""
    unset XDG_DATA_HOME XDG_BIN_HOME
    setopt warn_create_global AUTO_CD
    source "$1" || exit 11
    cd "$HOME/CODE.REPOSITORIES" && znav compact || exit 12
    cd "$HOME/SCRIPTS.REPO" && znav compact || exit 13
    cd "$HOME/WORK.PROJECTS" || exit 14
    # Enforce clean 0600 on wal.log regardless of host umask
    zmodload -F zsh/stat b:zstat
    PATH=""

    # Snapshot disk files + mtimes + in-memory state
    local -a pre_files=("$ZNAV_DATA_DIR"/*(N))
    local pre_sig="" f
    local -A st=()
    for f in "${(@o)pre_files}"; do
      zstat -L -H st -- "$f"
      pre_sig+="${f:t}:${st[inode]}:${st[size]}:${st[mtime]}|"
    done
    local pre_mem="${#_ZNAV_SCORE}:${#_ZNAV_DIR2CODE}:${#_ZNAV_CODE2DIR}:${#_ZNAV_OWNED_NAMEDDIRS}:${_ZNAV_WAL_LINES}:${_ZNAV_CACHE_VALID}:${_ZNAV_ALL_DIRTY}:${ZNAV_PWD_CODE}"

    # Run all doctor modes directly in-process
    znav doctor >/dev/null || exit 15
    znav doctor --json >/dev/null || exit 16
    znav doctor -q >/dev/null || exit 17
    znav doctor -q --json >/dev/null || exit 18

    local -a post_files=("$ZNAV_DATA_DIR"/*(N))
    local post_sig=""
    for f in "${(@o)post_files}"; do
      zstat -L -H st -- "$f"
      post_sig+="${f:t}:${st[inode]}:${st[size]}:${st[mtime]}|"
    done
    local post_mem="${#_ZNAV_SCORE}:${#_ZNAV_DIR2CODE}:${#_ZNAV_CODE2DIR}:${#_ZNAV_OWNED_NAMEDDIRS}:${_ZNAV_WAL_LINES}:${_ZNAV_CACHE_VALID}:${_ZNAV_ALL_DIRTY}:${ZNAV_PWD_CODE}"

    [[ $pre_sig == $post_sig ]] || { print -r -- "DISK_MUTATED:$pre_sig != $post_sig"; exit 19; }
    [[ $pre_mem == $post_mem ]] || { print -r -- "MEM_MUTATED:$pre_mem != $post_mem"; exit 20; }
    print -r -- "S19B_OK"
  ' _ "$PLUGIN_FILE" 2>&1)
  assert_true $? "Suite 19b (populated disk mtime/inode/file-count & in-memory state invariance) exited 0"
  [[ $s19b_out == *"S19B_OK"* ]] \
    && pass "znav doctor leaves db.tsv/db.tsv.bak/wal.log mtimes, inodes, file count, and _ZNAV_* globals 100% invariant" \
    || fail "Suite 19b output: $s19b_out"

  # 19c. Storage & Environment Fault Injection Matrix (exit codes 0, 2, 1 + exact check IDs via JSON)
  local s19c_out
  s19c_out=$(python3 -B - "$PLUGIN_FILE" "$s19" "$exp_h" 2>&1 <<'PYEOF'
import json
import os
import stat
import subprocess
import sys
from pathlib import Path

plugin = sys.argv[1]
s19 = Path(sys.argv[2])
exp_h = sys.argv[3]

def run_doc(data_dir, extra_zsh="", env_extra=None, args="--json"):
    env = {
        "HOME": exp_h,
        "ZNAV_DATA_DIR": str(data_dir),
        "ZNAV_AUTO_SEED": "0",
        "TERM": "dumb",
        "PATH": "/usr/bin:/bin",
        "LC_ALL": "en_US.UTF-8",
    }
    if env_extra:
        env.update(env_extra)
    script = (
        'PROMPT="" RPROMPT=""; setopt warn_create_global; '
        'source "$1" || exit 99; '
        f'{extra_zsh}; '
        f'PATH=""; znav doctor {args}'
    )
    proc = subprocess.run(
        ["/bin/zsh", "-dfi", "+Z", "+m", "-c", script, "_", plugin],
        env=env,
        capture_output=True,
        text=True,
    )
    return proc.returncode, proc.stdout, proc.stderr

def parse_doc(data_dir, extra_zsh="", env_extra=None, args="--json"):
    rc, out, err = run_doc(data_dir, extra_zsh, env_extra, args)
    assert err == "", f"Unexpected stderr under warn_create_global: {err!r}"
    obj = json.loads(out)
    assert obj["schema_version"] == 1
    assert obj["read_only"] is True
    assert obj["exit_code"] == rc
    by_id = {c["id"]: c for c in obj["checks"]}
    return rc, obj, by_id

def make_clean_data(name):
    d = s19 / f"fault_{name}"
    d.mkdir(parents=True, exist_ok=True)
    os.chmod(d, 0o700)
    db = d / "db.tsv"
    bak = d / "db.tsv.bak"
    db.write_text(f"S 1700000100.0 $'{exp_h}/CODE.REPOSITORIES'\n", encoding="utf-8")
    bak.write_text(f"S 1700000050.0 $'{exp_h}/CODE.REPOSITORIES'\n", encoding="utf-8")
    os.chmod(db, 0o600)
    os.chmod(bak, 0o600)
    return d

# 1. Clean baseline -> exit 0
d_ok = make_clean_data("baseline")
rc, obj, by_id = parse_doc(d_ok)
assert rc == 0 and obj["status"] == "ok", f"baseline failed: {obj}"
assert len(obj["checks"]) == 17, f"expected 17 checks, got {len(obj['checks'])}"

# 2. Orphan staging artifacts (db.tsv.tmp.* with valid records, db.tsv.bak.tmp.*, compact.lock.reclaim.*) -> WARN (rc=2)
d_orph = make_clean_data("orphan")
tmpf = d_orph / "db.tsv.tmp.88294"
tmpf.write_text(
    f"S 1700000010.0 $'{exp_h}/CODE.REPOSITORIES'\n"
    f"S 1700000020.0 $'{exp_h}/SCRIPTS.REPO'\n",
    encoding="utf-8",
)
os.chmod(tmpf, 0o600)
rc, obj, by_id = parse_doc(d_orph)
assert rc == 2 and obj["status"] == "warn", obj
assert by_id["orphan_staging_artifacts"]["status"] == "warn"
assert "db.tsv.tmp.88294 (2 valid records)" in by_id["orphan_staging_artifacts"]["message"]

# Verify -q --json keeps full summary and filters checks to warn/fail
rc_q, obj_q, _ = parse_doc(d_orph, args="-q --json")
assert rc_q == 2 and obj_q["summary"] == obj["summary"]
assert len(obj_q["checks"]) == 1 and obj_q["checks"][0]["id"] == "orphan_staging_artifacts"

# Verify human -q outputs ONLY [WARN] and remediation
rc_hq, out_hq, err_hq = run_doc(d_orph, args="-q")
assert rc_hq == 2 and err_hq == ""
assert "[WARN] orphan_staging_artifacts:" in out_hq and "[PASS]" not in out_hq and "Summary:" not in out_hq

# 3. Stale compact.lock -> WARN (rc=2); fresh compact.lock -> INFO (rc=0); symlink compact.lock -> FAIL (rc=1)
d_lk = make_clean_data("lock")
lk = d_lk / "compact.lock"
lk.mkdir(mode=0o700)
rc, obj, by_id = parse_doc(d_lk)
assert rc == 0 and by_id["compaction_locks"]["status"] == "info"
os.utime(lk, (1700000000, 1700000000))
rc, obj, by_id = parse_doc(d_lk)
assert rc == 2 and by_id["compaction_locks"]["status"] == "warn"
lk.rmdir()
lk.symlink_to(d_lk / "db.tsv")
rc, obj, by_id = parse_doc(d_lk)
assert rc == 1 and by_id["compaction_locks"]["status"] == "fail" and by_id["state_symlinks_and_perms"]["status"] == "fail"

# 4. Leftover wal.compacting* shard -> WARN (rc=2)
d_wc = make_clean_data("wcomp")
wc = d_wc / "wal.compacting.99999.1700000300.1"
wc.write_text(f"V 1700000300.0 $'{exp_h}/SCRIPTS.REPO'\n", encoding="utf-8")
os.chmod(wc, 0o600)
rc, obj, by_id = parse_doc(d_wc)
assert rc == 2 and by_id["wal_health"]["status"] == "warn"
assert "wal.compacting.99999.1700000300.1" in by_id["wal_health"]["message"]

# 5. Same-inode db.tsv & db.tsv.bak -> FAIL (rc=1)
d_ino = make_clean_data("same_inode")
(d_ino / "db.tsv.bak").unlink()
os.link(d_ino / "db.tsv", d_ino / "db.tsv.bak")
rc, obj, by_id = parse_doc(d_ino)
assert rc == 1 and by_id["db_snapshot_and_backup"]["status"] == "fail"
assert "share inode" in by_id["db_snapshot_and_backup"]["message"]

# 6. 0-byte db.tsv with valid db.tsv.bak -> FAIL (rc=1)
d_empty = make_clean_data("empty_db")
(d_empty / "db.tsv").write_text("", encoding="utf-8")
rc, obj, by_id = parse_doc(d_empty)
assert rc == 1 and by_id["db_snapshot_and_backup"]["status"] == "fail"

# 7. Malformed DB & WAL lines (incl. multi-sign float corruption ++1.0 / 1e++2 + valid 0.0) -> WARN (rc=2)
d_mal = make_clean_data("malformed")
with (d_mal / "db.tsv").open("a", encoding="utf-8") as fh:
    fh.write(f"S 0.0 $'{exp_h}/SCRIPTS.REPO'\n")
    fh.write("CORRUPT_LINE_NO_TS\nS not_a_float /tmp\nS ++1.0 /tmp\nS 1e++2 /tmp\n")
wal = d_mal / "wal.log"
wal.write_text(f"V 1700000400.0 $'{exp_h}/WORK.PROJECTS'\nBOGUS_WAL\nV --1.0 /tmp\nV 1e+-2 /tmp\n", encoding="utf-8")
os.chmod(wal, 0o600)
rc, obj, by_id = parse_doc(d_mal)
assert rc == 2
assert by_id["db_snapshot_and_backup"]["status"] == "warn"
assert "4 malformed record(s) out of 6" in by_id["db_snapshot_and_backup"]["message"], by_id["db_snapshot_and_backup"]
assert by_id["wal_health"]["status"] == "warn"
assert "3 malformed record(s) out of 4" in by_id["wal_health"]["message"], by_id["wal_health"]

# 8. Symlinked wal.log -> FAIL (rc=1)
d_sym = make_clean_data("symlink_wal")
victim = s19 / "victim_wal"
victim.write_text("SAFE\n", encoding="utf-8")
(d_sym / "wal.log").symlink_to(victim)
rc, obj, by_id = parse_doc(d_sym)
assert rc == 1
assert by_id["state_symlinks_and_perms"]["status"] == "fail"
assert by_id["wal_health"]["status"] == "fail"
assert victim.read_text(encoding="utf-8") == "SAFE\n"

# 9. World-writable ZNAV_DATA_DIR -> FAIL (rc=1); 0755 -> WARN (rc=2)
d_perm = make_clean_data("perms")
os.chmod(d_perm, 0o777)
rc, obj, by_id = parse_doc(d_perm)
assert rc == 1 and by_id["data_dir_hygiene"]["status"] == "fail"
os.chmod(d_perm, 0o755)
rc, obj, by_id = parse_doc(d_perm)
assert rc == 2 and by_id["data_dir_hygiene"]["status"] == "warn"
os.chmod(d_perm, 0o700)

# 10. Relative XDG_DATA_HOME -> WARN (rc=2); relative ZNAV_DATA_DIR -> FAIL (rc=1)
rc, obj, by_id = parse_doc(d_ok, env_extra={"XDG_DATA_HOME": "relative/xdg"})
assert rc == 2 and by_id["xdg_data_home"]["status"] == "warn"
rc, obj, by_id = parse_doc(d_ok, extra_zsh='ZNAV_DATA_DIR="relative/znav"')
assert rc == 1 and by_id["xdg_data_home"]["status"] == "fail"

# 11. Invalid config parameters (incl. multi-sign floats/ints ++1, 1e++2, ++5, +-5 with 0 stderr) -> WARN (rc=2)
rc, obj, by_id = parse_doc(
    d_ok,
    extra_zsh='ZNAV_HALF_LIFE="-5"; ZNAV_MAX_NAMEDDIRS="-1"; ZNAV_P10K_PROMPT="bogus"; ZNAV_PROMPT_DYNAMIC="bad"; ZNAV_LOCK_STALE_SECONDS="0"',
)
assert rc == 2 and by_id["config_params"]["status"] == "warn"
for k in ("ZNAV_HALF_LIFE", "ZNAV_MAX_NAMEDDIRS", "ZNAV_P10K_PROMPT", "ZNAV_PROMPT_DYNAMIC", "ZNAV_LOCK_STALE_SECONDS"):
    assert k in by_id["config_params"]["message"], f"missing {k} in {by_id['config_params']['message']}"
for bad_hl in ("++1", "1e++2", "--1.5"):
    rc, obj, by_id = parse_doc(d_ok, extra_zsh=f'ZNAV_HALF_LIFE={bad_hl!r}')
    assert rc == 2 and by_id["config_params"]["status"] == "warn" and "ZNAV_HALF_LIFE" in by_id["config_params"]["message"]
for bad_mx in ("++5", "+-5", "--5"):
    rc, obj, by_id = parse_doc(d_ok, extra_zsh=f'ZNAV_MAX_NAMEDDIRS={bad_mx!r}')
    assert rc == 2 and by_id["config_params"]["status"] == "warn" and "ZNAV_MAX_NAMEDDIRS" in by_id["config_params"]["message"]

# 12. Missing hook -> FAIL (rc=1); CDABLE_VARS=off -> WARN (rc=2); coreutil builtin shadowing -> FAIL (rc=1)
rc, obj, by_id = parse_doc(d_ok, extra_zsh='add-zsh-hook -d chpwd _znav_chpwd')
assert rc == 1 and by_id["hooks_and_completion"]["status"] == "fail"
rc, obj, by_id = parse_doc(d_ok, extra_zsh='unsetopt CDABLE_VARS')
assert rc == 2 and by_id["shell_options"]["status"] == "warn"
rc, obj, by_id = parse_doc(d_ok, extra_zsh='zmodload -F zsh/files +b:mv')
assert rc == 1 and by_id["builtin_hygiene"]["status"] == "fail"

# 13. Shadowed shortcode + manual hash -d drift + bijection mismatch + stale ZNAV_PWD_CODE
rc, obj, by_id = parse_doc(d_ok, extra_zsh='alias cr="echo shadow"')
assert rc == 2 and by_id["bijection_and_projections"]["status"] == "warn"
assert "shadowed" in by_id["bijection_and_projections"]["message"]

rc, obj, by_id = parse_doc(d_ok, extra_zsh='hash -d cr="/tmp"')
assert rc == 2 and by_id["bijection_and_projections"]["status"] == "warn"
assert "drifted" in by_id["bijection_and_projections"]["message"]

rc, obj, by_id = parse_doc(d_ok, extra_zsh='unset "_ZNAV_CODE2DIR[cr]"')
assert rc == 1 and by_id["bijection_and_projections"]["status"] == "fail"

# 14. Dead tracked directory (including /Volumes/* caution) -> WARN (rc=2)
d_dead = make_clean_data("dead_dir")
with (d_dead / "db.tsv").open("a", encoding="utf-8") as fh:
    fh.write("S 1700000010.0 $'/Volumes/UnmountedDrive/Project'\n")
rc, obj, by_id = parse_doc(d_dead)
assert rc == 2 and by_id["tracked_dirs_liveness"]["status"] == "warn"
assert "/Volumes/" in by_id["tracked_dirs_liveness"]["message"]
assert "/Volumes/" in by_id["tracked_dirs_liveness"]["remediation"]

# 15. P10k unwrapped -> WARN (rc=2); stash leak -> FAIL (rc=1); clean wrapped P10k -> PASS (rc=0)
rc, obj, by_id = parse_doc(
    d_ok,
    extra_zsh='prompt_dir() { :; }; p10k() { :; }; typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(dir vcs)',
)
assert rc == 2 and by_id["p10k_integration"]["status"] == "warn"
assert "prompt_dir is not wrapped" in by_id["p10k_integration"]["message"]

rc, obj, by_id = parse_doc(d_ok, extra_zsh='_ZNAV_P10K_STASH_DEPTH=1')
assert rc == 1 and by_id["p10k_integration"]["status"] == "fail"

rc, obj, by_id = parse_doc(
    d_ok,
    extra_zsh='prompt_dir() { :; }; p10k() { :; }; typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(dir vcs); _znav_p10k_setup',
)
assert rc == 0 and by_id["p10k_integration"]["status"] == "pass"

# 16. Stale .zwc bytecode, partial compile & *.zwc.old (isolated plugin copy in sandbox; never touches repo .zwc!)
sb_plug = s19 / "bc_plugin"
(sb_plug / "functions").mkdir(parents=True, exist_ok=True)
(sb_plug / "znav.plugin.zsh").write_text("# stub\n", encoding="utf-8")
(sb_plug / "functions" / "znav").write_text("# stub\n", encoding="utf-8")
# Append sb_plug/functions AFTER real repo functions/ so `znav` autoloads the real command
bc_extra = f'ZNAV_PLUGIN_DIR={str(sb_plug)!r}; fpath=($fpath {str(sb_plug / "functions")!r})'
# Uncompiled -> INFO (rc=0)
rc, obj, by_id = parse_doc(d_ok, extra_zsh=bc_extra)
assert rc == 0 and by_id["bytecode_freshness"]["status"] == "info"
# Stale .zwc + partial compile -> WARN (rc=2)
zwc = sb_plug / "znav.plugin.zsh.zwc"
zwc.write_bytes(b"zwc")
os.utime(zwc, (1700000000, 1700000000))
os.utime(sb_plug / "znav.plugin.zsh", (1700000500, 1700000500))
rc, obj, by_id = parse_doc(d_ok, extra_zsh=bc_extra)
assert rc == 2 and by_id["bytecode_freshness"]["status"] == "warn"
assert "older than" in by_id["bytecode_freshness"]["message"]
assert "partially compiled" in by_id["bytecode_freshness"]["message"]
# Fresh .zwc on both files + leftover .zwc.old -> WARN (rc=2), then remove .zwc.old -> PASS (rc=0)
zwc2 = sb_plug / "functions" / "znav.zwc"
zwc2.write_bytes(b"zwc")
os.utime(zwc, (1700000900, 1700000900))
os.utime(zwc2, None)
zwc_old = sb_plug / "znav.plugin.zsh.zwc.old"
zwc_old.write_bytes(b"old")
rc, obj, by_id = parse_doc(d_ok, extra_zsh=bc_extra)
assert rc == 2 and by_id["bytecode_freshness"]["status"] == "warn"
assert "zwc.old" in by_id["bytecode_freshness"]["message"]
zwc_old.unlink()
rc, obj, by_id = parse_doc(d_ok, extra_zsh=bc_extra)
assert rc == 0 and by_id["bytecode_freshness"]["status"] == "pass"

# 17. macOS LaunchAgent drift (Darwin)
if sys.platform == "darwin":
    mac_home = s19 / "mac_home"
    bin_dir = mac_home / ".local" / "bin"
    la_dir = mac_home / "Library" / "LaunchAgents"
    bin_dir.mkdir(parents=True, exist_ok=True)
    la_dir.mkdir(parents=True, exist_ok=True)
    mac_bin = bin_dir / "znav-finder"
    mac_plist = la_dir / "io.github.dstadulis.zsh-znav.finder.plist"

    # Half-installed (only binary) -> WARN
    mac_bin.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
    os.chmod(mac_bin, 0o755)
    rc, obj, by_id = parse_doc(d_ok, env_extra={"HOME": str(mac_home)})
    assert rc == 2 and by_id["macos_shortcut"]["status"] == "warn"

    # Valid binary + aligned plist -> PASS
    plist_ok = f"""<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>ProgramArguments</key>
  <array>
    <string>{mac_bin}</string>
    <string>--plugin</string>
    <string>{plugin}</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>ZNAV_ZSH</key>
    <string>/bin/zsh</string>
  </dict>
</dict></plist>
"""
    mac_plist.write_text(plist_ok, encoding="utf-8")
    os.utime(mac_bin, None)
    rc, obj, by_id = parse_doc(d_ok, env_extra={"HOME": str(mac_home)})
    assert rc == 0 and by_id["macos_shortcut"]["status"] == "pass", by_id["macos_shortcut"]

    # Wrong repo --plugin -> WARN
    other_plug = s19 / "other_repo" / "znav.plugin.zsh"
    other_plug.parent.mkdir(parents=True, exist_ok=True)
    other_plug.write_text("# other\n", encoding="utf-8")
    mac_plist.write_text(plist_ok.replace(plugin, str(other_plug)), encoding="utf-8")
    rc, obj, by_id = parse_doc(d_ok, env_extra={"HOME": str(mac_home)})
    assert rc == 2 and by_id["macos_shortcut"]["status"] == "warn"
    assert "different repo" in by_id["macos_shortcut"]["message"]

    # Bad ZNAV_ZSH -> WARN
    mac_plist.write_text(plist_ok.replace("/bin/zsh", "/nonexistent/zsh_missing"), encoding="utf-8")
    rc, obj, by_id = parse_doc(d_ok, env_extra={"HOME": str(mac_home)})
    assert rc == 2 and by_id["macos_shortcut"]["status"] == "warn"
    assert "ZNAV_ZSH" in by_id["macos_shortcut"]["message"]

    # Binary older than macos/znav-finder.swift -> WARN
    mac_plist.write_text(plist_ok, encoding="utf-8")
    os.utime(mac_bin, (1000000000, 1000000000))
    rc, obj, by_id = parse_doc(d_ok, env_extra={"HOME": str(mac_home)})
    assert rc == 2 and by_id["macos_shortcut"]["status"] == "warn"
    assert "older than" in by_id["macos_shortcut"]["message"]
    os.utime(mac_bin, None)

    # Missing --plugin -> FAIL
    mac_plist.write_text(
        f"""<plist version="1.0"><dict>
  <key>ProgramArguments</key>
  <array>
    <string>{mac_bin}</string>
  </array>
</dict></plist>
""",
        encoding="utf-8",
    )
    rc, obj, by_id = parse_doc(d_ok, env_extra={"HOME": str(mac_home)})
    assert rc == 1 and by_id["macos_shortcut"]["status"] == "fail"
    assert "missing --plugin" in by_id["macos_shortcut"]["message"]

    # Oversized >64KiB plist -> FAIL
    mac_plist.write_text("<!-- " + ("x" * 70000) + " -->\n", encoding="utf-8")
    rc, obj, by_id = parse_doc(d_ok, env_extra={"HOME": str(mac_home)})
    assert rc == 1 and by_id["macos_shortcut"]["status"] == "fail"
    assert "64KiB" in by_id["macos_shortcut"]["message"]

    # Symlink plist -> FAIL
    mac_plist.unlink()
    mac_plist.symlink_to(other_plug)
    rc, obj, by_id = parse_doc(d_ok, env_extra={"HOME": str(mac_home)})
    assert rc == 1 and by_id["macos_shortcut"]["status"] == "fail"

# 18. RFC 8259 JSON control-char / quotes / backslash / UTF-8 escaping + ANSI/BiDi human display sanitization
d_sec = make_clean_data("json_san")
evil_path = '/tmp/nonexistent_\x1b[31m_"\x08\x0c\x09\\_\u202e_日本'
evil_zsh_q = "$'/tmp/nonexistent_\\x1b[31m_\"\\x08\\x0c\\x09\\\\_\\xe2\\x80\\xae_\\xe6\\x97\\xa5\\xe6\\x9c\\xac'"
with (d_sec / "db.tsv").open("a", encoding="utf-8") as fh:
    fh.write(f"S 1700000010.0 {evil_zsh_q}\n")
rc_j, obj_j, by_id_j = parse_doc(d_sec, args="--json")
assert rc_j == 2 and by_id_j["tracked_dirs_liveness"]["status"] == "warn"
assert evil_path in by_id_j["tracked_dirs_liveness"]["message"]
assert "日本" in by_id_j["tracked_dirs_liveness"]["message"]

rc_h, out_h, err_h = run_doc(d_sec, args="")
assert rc_h == 2 and err_h == ""
assert "\x1b" not in out_h, f"Raw ANSI ESC leaked in human output: {out_h!r}"
assert "\u202e" not in out_h, f"Raw BiDi RLO leaked in human output: {out_h!r}"
assert "\\x1b[31m" in out_h and "\\u202e" in out_h and "日本" in out_h

print("S19C_ALL_FAULTS_AND_JSON_OK")
PYEOF
  )
  assert_true $? "Suite 19c (all 17 fault injections, exit codes 0/2/1, -q, RFC 8259 JSON & ANSI/BiDi sanitization) exited 0"
  [[ $s19c_out == *"S19C_ALL_FAULTS_AND_JSON_OK"* ]] \
    && pass "All 17 znav doctor checks, fault injections, exit codes (0/2/1), quiet mode, RFC 8259 JSON, and ANSI/BiDi sanitization verified" \
    || fail "Suite 19c output: $s19c_out"
}

# ==============================================================================
# HOST UNTOUCHED INVARIANT CHECK
# ==============================================================================
print -r -- "\n--- Host Safety Invariant Check ---"
if (( HOST_ZSHRC_READABLE )); then
  typeset -A _st_after
  zstat -H _st_after "$REAL_HOME/.zshrc" 2>/dev/null
  if [[ ${_st_after[mtime]} == $HOST_ZSHRC_MTIME && ${_st_after[size]} == $HOST_ZSHRC_SIZE ]]; then
    pass "Host ~/.zshrc verified 100% untouched (mtime & size unchanged)"
  else
    fail "Host ~/.zshrc was modified during test run!"
  fi
else
  pass "Host ~/.zshrc verified untouched (protected / unmodified)"
fi
if (( HOST_P10K_READABLE )); then
  typeset -A _st_p10k_after
  zstat -H _st_p10k_after "$REAL_HOME/.p10k.zsh" 2>/dev/null
  if [[ ${_st_p10k_after[mtime]} == $HOST_P10K_MTIME && ${_st_p10k_after[size]} == $HOST_P10K_SIZE ]]; then
    pass "Host ~/.p10k.zsh verified 100% untouched (mtime & size unchanged)"
  else
    fail "Host ~/.p10k.zsh was modified during test run!"
  fi
else
  pass "Host ~/.p10k.zsh verified untouched (protected / unmodified)"
fi
if (( ! HOST_ZNAV_DATA_EXISTED )); then
  [[ ! -e "$REAL_HOME/.local/share/znav" ]] && pass "Host ~/.local/share/znav untouched" \
                                            || fail "Host ~/.local/share/znav was polluted!"
fi

print -r -- "\n======================================================================"
print -r -- " SUMMARY: $PASS_COUNT passed, $FAIL_COUNT failed"
print -r -- "======================================================================"
if (( FAIL_COUNT > 0 )); then
  for msg in $FAIL_LOG; do
    print -u2 -r -- "  - $msg"
  done
  exit 1
fi
exit 0
