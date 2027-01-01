# shellcheck shell=bash
# shellcheck disable=SC2016  # the awk program is text bash must not expand
# shellcheck disable=SC2034  # KW_WHY is read by the guard that sources this
# The shell guard's word reader and its two rules (core-0-10-0-change): commits (R8-R13) and changes of a hook file
# (R17-R19, which also needs lib/kit-hookfile.sh). It reads command text, so it is a tripwire and not a boundary: a
# script, a git alias, a variable or a second level of quoting isn't seen, and neither is a command substitution inside
# double quotes.
#
# The hook rule reads R17's list and nothing more. Known limits (D-2): a path holding $, a backtick, a glob or a brace;
# a relative path after a cd that can't be resolved; pushd and a wrapper's own change of directory (env -C); removing a
# parent (rm -rf .git); another repo's hook from this one.
#
# One awk pass cuts the command into simple commands as the shell does, and reads the script of `bash -c` or `eval` once
# more. Its records, one a line, in KW_REC:
#   O, E         a ( ) group, $( ), backticks or a bash -c script opens and ends: a cd inside ends with it. The ) of
#                a case arm closes none of them, and the script of eval opens none.
#   C <h>        a simple command; its <h>th word is the command word, behind assignments, keywords and wrappers
#                (one past the last word when there is none). Its words and redirections follow.
#   W <word>     a word, unquoted and unexpanded: $(...) and ${...} are a $, a newline is \002, and a word over 4096
#                bytes, too long for a path, is a $
#   R <op> <to>  a redirection: its operator (without the fd number) and its target
#   .            the end of the command
#   Z <lines> <hit> <cut>  last, so that a reading that stopped early shows: hit 1 a skipped hook, 2 the hooks path;
#                cut 1 when the text ends inside a quote, a $( or a heredoc
# Commands in a substitution inside double quotes give no records. An inner command comes before the one that holds it.

KW_AWK='
function join(A, lo, hi,    mid) {
  if (hi <= lo) return hi < lo ? "" : A[lo]
  mid = int((lo + hi) / 2)
  return join(A, lo, mid) join(A, mid + 1, hi)
}
# Text for the word of frame k, which is its code frame or, inside ${ }, nowhere.
function add(k, s,    o) { o = own[k]; if (o) { pc[o, ++np[o]] = s; has[o] = 1 } }
function mark(k,    o) { o = own[k]; if (o) { has[o] = 1; qd[o] = 1 } }
function push(k, type, bare) {
  ft[k + 1] = type
  qt[k + 1] = qt[k] || type == "d"
  dqp[k + 1] = ft[k] == "d" || (ft[k] == "p" && dqp[k])
  if (type == "c" || type == "s" || type == "b") {
    own[k + 1] = k + 1
    np[k + 1] = has[k + 1] = qd[k + 1] = nw[k + 1] = nr[k + 1] = gd[k + 1] = ag[k + 1] = ar[k + 1] = 0
    redir[k + 1] = ""
    cs[k + 1] = 0; ks[k + 1] = 1
    if (!qt[k + 1] && !bare) print "O"
  } else own[k + 1] = type == "p" ? 0 : own[k]
}
# Where frame c stands in its innermost case: 1 before the subject, 2 before "in", 3 where a pattern or esac may
# stand, 4 in a pattern, 5 in the commands of an arm. 0 with no case open.
function arm(c) { return cs[c] ? st[c, cs[c]] : 0 }
# A ) ends a pattern, and not a group or a substitution, only while one is being read.
function in_pattern(c) { return (arm(c) == 3 || arm(c) == 4) && gd[c] == cg[c, cs[c]] }
# case and esac are reserved only where a command may start (ks): an argument, or a quoted word, is neither.
function reserved(c, w, quoted,    s) {
  s = arm(c)
  if (s == 1) st[c, cs[c]] = 2
  else if (s == 2) {
    if (w == "in" && !quoted) st[c, cs[c]] = 3
    else { cs[c]--; ks[c] = 0 }
  } else if (s == 3 && w == "esac" && !quoted) { cs[c]--; ks[c] = 1 }
  else if (s == 3) st[c, cs[c]] = 4
  else if (s != 4 && ks[c]) {
    if (ks[c] == 2) ks[c] = 1
    else if (quoted) ks[c] = 0
    else if (w == "function") ks[c] = 2
    else if (w == "case" && !ag[c]) { st[c, ++cs[c]] = 1; cg[c, cs[c]] = gd[c]; ks[c] = 0 }
    else if (w == "esac" && s) cs[c]--
    else if (!(w in keyword) && w != "fi" && w != "done" && w != "time") ks[c] = 0
  }
}
function word_end(c, base,    w, A, i, n) {
  if (!has[c]) return
  n = np[c]
  for (i = 1; i <= n; i++) A[i] = pc[c, i]
  w = join(A, 1, n)
  if (redir[c] == "<<" || redir[c] == "<<-") {
    i = ++hn[base]
    hdel[base, i] = w; hstrip[base, i] = redir[c] == "<<-"; hq[base, i] = qd[c]
  }
  if (redir[c] != "") { ro[c, ++nr[c]] = redir[c]; rw[c, nr[c]] = w; redir[c] = ""; ks[c] = 0 }
  else { cw[c, ++nw[c]] = w; reserved(c, w, qd[c]) }
  np[c] = has[c] = qd[c] = 0
}
function cmd_end(c, base, level) {
  word_end(c, base)
  redir[c] = ""
  if ((nw[c] || nr[c]) && !qt[c]) command(c, level)
  nw[c] = nr[c] = 0
  ks[c] = 1
}
function out(w) {
  if (length(w) > 4096) return "$"
  gsub(/\n/, "\002", w)
  return w
}
function found(code) { if (!hit) hit = code }
function is_key(kv) { sub(/=.*/, "", kv); return tolower(kv) == "core.hookspath" }
function assignment(w,    name, val) {
  if (w !~ /^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?[+]?=/) return 0
  name = val = w
  sub(/[[+=].*/, "", name)
  sub(/^[^=]*=/, "", val)
  val = tolower(val)
  if (name ~ /^GIT_CONFIG_KEY_[0-9]+$/ && val == "core.hookspath") found(2)
  if (name == "GIT_CONFIG_PARAMETERS" && index(val, "core.hookspath")) found(2)
  return 1
}
# git takes any unambiguous start of a long option.
function takes_value(w,    i) {
  if (length(w) < 4) return 0
  for (i = 1; i <= nlong; i++) if (index(longs[i], w) == 1) return 1
  return 0
}
function commit(W, i, n,    w, k, l, ch) {
  for (; i <= n; i++) {
    w = W[i]
    if (w == "--") return
    if (w ~ /^--/) {
      l = w
      sub(/=.*/, "", l)
      if (length(l) >= 9 && index("--no-verify", l) == 1) found(1)
      else if (l == w && takes_value(w)) i++
    } else if (w ~ /^-./) {
      l = length(w)
      for (k = 2; k <= l; k++) {
        ch = substr(w, k, 1)
        if (ch == "n") { found(1); break }
        if (index("mFCctU", ch)) { if (k == l) i++; break }
        if (index("uS", ch)) break
      }
    }
  }
}
function is_sub(s) { return s == "set" || s == "unset" || s == "get" || s == "list" || s == "edit" || s == "remove-section" || s == "rename-section" }
# Whether git config takes the next word for this option: -f or -t at the end of a group of short ones, or a start of a
# long one that takes a value. git refuses --f, --fi and --b as ambiguous, so they take nothing.
function config_value(w,    k, len) {
  if (w ~ /^--/) return length(w) > 2 && w != "--f" && w != "--fi" && w != "--b" && index(" --file --blob --type --default --comment --value ", " " w) > 0
  len = length(w)
  for (k = 2; k <= len; k++) if (index("ft", substr(w, k, 1))) return k == len
  return 0
}
function config(W, i, n,    w, l, P, m, s, first, rd, wr, sec, dd) {
  for (; i <= n; i++) {
    w = W[i]
    if (!dd && w == "--") dd = 1
    else if (!dd && w ~ /^-./) {
      l = w
      sub(/=.*/, "", l)
      if (index(l, "--get") == 1 || l == "--list" || l == "-l") rd = 1
      else if (l == "--add" || l == "--replace-all" || (length(l) >= 4 && index("--unset-all", l) == 1)) wr = 1
      else if (length(l) >= 5 && (index("--remove-section", l) == 1 || index("--rename-section", l) == 1)) sec = 1
      else if (l == w && (w == "-f" || w == "--file" || w == "--blob" || w == "--type" || w == "--default" || w == "--comment" || w == "--value")) i++
      # Behind the key, git reads an option as a value, so there these forms take nothing from the words to check.
      else if ((!m || (m == 1 && is_sub(P[1]))) && config_value(w)) i++
    } else P[++m] = w
  }
  first = 1
  s = P[1]
  if (is_sub(s)) first = 2
  else s = ""
  if (sec || s == "remove-section" || s == "rename-section") {
    for (i = first; i <= m; i++) if (tolower(P[i]) == "core") found(2)
  } else if (!rd && s != "get" && s != "list" && m >= first && tolower(P[first]) == "core.hookspath") {
    if (wr || s == "set" || s == "unset" || m > first) found(2)
  }
}
function git(W, i, n,    w) {
  for (; i <= n; i++) {
    w = W[i]
    if (w == "-c" || w == "--config-env") { if (is_key(W[++i])) found(2) }
    else if (index(w, "--config-env=") == 1) { if (is_key(substr(w, 14))) found(2) }
    else if (w == "-C" || w == "--git-dir" || w == "--work-tree" || w == "--namespace" || w == "--attr-source" || w == "--super-prefix" || w == "--shallow-file") i++
    else if (w !~ /^-/) break
  }
  if (W[i] == "commit") commit(W, i + 1, n)
  else if (W[i] == "config") config(W, i + 1, n)
}
# The index of the command word.
function head(W, n,    i, w, b, l, k, len) {
  for (i = 1; i <= n; i++) {
    w = W[i]
    if (assignment(w) || w in keyword) continue
    if (w == "function") { i++; continue }
    b = w
    sub(/.*\//, "", b)
    if (!(b in shorts)) break
    while (i < n && W[i + 1] ~ /^-/) {
      w = W[++i]
      if (w == "--") break
      # These tools take any unambiguous start of a long option. sudo refuses the four that are left out.
      if (w ~ /^--/) { if (index(longv[b], " " w) && !(b == "sudo" && w ~ /^--(p|pr|r|h)$/)) i++; continue }
      len = length(w)
      for (k = 2; k <= len; k++) if (index(shorts[b], substr(w, k, 1))) { if (k == len) i++; break }
    }
    if (b == "timeout") i++
  }
  return i > n ? n + 1 : i
}
function command(c, level,    W, n, i, h, b, w, k, len, has_c, skip, A, m) {
  n = nw[c]
  for (i = 1; i <= n; i++) W[i] = cw[c, i]
  h = head(W, n)
  print "C " h
  for (i = 1; i <= n; i++) print "W " out(W[i])
  for (i = 1; i <= nr[c]; i++) print "R " ro[c, i] " " out(rw[c, i])
  print "."
  if (h > n) return
  b = W[h]
  sub(/.*\//, "", b)
  if (b == "git") git(W, h + 1, n)
  else if (b == "export" || b == "declare" || b == "typeset" || b == "readonly" || b == "local") {
    for (i = h + 1; i <= n; i++) assignment(W[i])
  } else if (level == 0 && b == "eval") {
    for (i = h + (W[h + 1] == "--" ? 2 : 1); i <= n; i++) { if (m) A[++m] = " "; A[++m] = W[i] }
    # eval runs in this shell, so a cd in it lasts: no O and E around it.
    nested(join(A, 1, m), 1)
  } else if (level == 0 && (b == "bash" || b == "sh" || b == "dash" || b == "zsh" || b == "ksh")) {
    for (i = h + 1; i <= n && W[i] ~ /^[-+]./; i++) {
      w = W[i]
      if (w == "--") { i++; break }
      if (w ~ /^--/) { if (w == "--rcfile" || w == "--init-file") i++; continue }
      len = length(w)
      for (k = 2; k <= len; k++) {
        if (substr(w, k, 1) == "c") has_c = 1
        if (index("oO", substr(w, k, 1))) skip++
      }
      i += skip
      skip = 0
    }
    if (has_c && i <= n) {
      print "O"
      nested(W[i])
      print "E"
    }
  }
}
function nested(text, bare,    A, i, n) {
  n = split(text, A, "\n")
  for (i = 1; i <= n; i++) src[1000000, i] = A[i]
  lines[1000000] = n
  reading(1000000, 1, bare)
}
function reading(base, level, bare,    li, line, R, T, m, n, i, t, u, c, f, d, x, body, cont, joined, h, op) {
  hn[base] = 0
  h = 1
  d = base + 1
  ft[base] = ""; qt[base] = 0; dqp[base] = 0
  push(base, "c", bare)
  for (li = 1; li <= lines[base]; li++) {
    line = src[base, li]
    if (body) {
      x = line
      if (hstrip[base, h]) sub(/^\t+/, "", x)
      u = hdel[base, h]
      if (!cont && x == u) line = ""
      else if (!cont && ft[d] == "s" && index(x, u ")") == 1) line = substr(x, length(u) + 1)
      else {
        cont = !hq[base, h] && match(x, /\\+$/) && RLENGTH % 2 == 1
        continue
      }
      if (++h > hn[base]) { body = 0; hn[base] = 0; h = 1 }
      if (line == "") continue
    }
    gsub(/\001/, "", line)
    gsub(/[\\\047"`$(){}<>;&|# \t]/, "\001&\001", line)
    m = split(line, R, "\001")
    n = 0
    for (i = 1; i <= m; i++) if (R[i] != "") T[++n] = R[i]
    T[n + 1] = T[n + 2] = T[n + 3] = ""
    joined = 0
    for (i = 1; i <= n; i++) {
      t = T[i]
      f = ft[d]
      if (f == "q") { if (t == "\047") d--; else add(d, t); continue }
      if (f == "a") {
        if (t == "\047") d--
        else if (t == "\\" && (T[i + 1] == "\047" || T[i + 1] == "\\")) add(d, T[++i])
        else add(d, t)
        continue
      }
      if (t == "\\") {
        u = T[i + 1]
        if (i == n) joined = 1
        else if (f != "d") { mark(d); add(d, u); i++ }
        else if (u == "$" || u == "`" || u == "\"" || u == "\\") { add(d, u); i++ }
        else add(d, t)
        continue
      }
      if (t == "$") {
        u = T[i + 1]
        if (u == "(") { add(d, "$"); push(d, "s"); d++; ar[d] = T[i + 2] == "("; i++ }
        else if (u == "{") { add(d, "$"); push(d, "p"); d++; i++ }
        else if (u == "\047" && f != "d") { mark(d); push(d, "a"); d++; i++ }
        else if (u == "$" || u == "#") { add(d, t u); i++ }
        else if (u != "\"" || f == "d") add(d, t)
        continue
      }
      if (t == "`") {
        if (f == "b") { cmd_end(d, base, level); if (!qt[d]) print "E"; d-- }
        else { add(d, "$"); push(d, "b"); d++ }
        continue
      }
      if (f == "d") { if (t == "\"") d--; else add(d, t); continue }
      if (t == "\"") { mark(d); push(d, "d"); d++; continue }
      if (t == "\047") {
        if (f == "p" && dqp[d]) continue
        mark(d); push(d, "q"); d++
        continue
      }
      if (f == "p") { if (t == "}") d--; continue }

      c = d
      if (t == " " || t == "\t") word_end(c, base)
      else if (t == "#" && !has[c]) {
        if (f != "b") break
        while (i < n && T[i + 1] != "`") i++
      }
      else if (t == ";" || t == "|") {
        cmd_end(c, base, level)
        # ;; ;& and ;;& end an arm. The ;; of for ((;;)) does not.
        if (t == ";" && arm(c) == 5 && !ag[c] && (T[i + 1] == ";" || T[i + 1] == "&")) {
          st[c, cs[c]] = 3
          if (T[++i] == ";" && T[i + 1] == "&") i++
        }
      }
      else if (t == "&") {
        if (T[i + 1] != ">") { cmd_end(c, base, level); continue }
        word_end(c, base)
        op = "&>"; i++
        if (T[i + 1] == ">") { op = "&>>"; i++ }
        redir[c] = op
      }
      else if (t == "<" || t == ">") {
        # A number before the operator is its descriptor, not a word.
        x = ""
        if (has[c] && !qd[c] && np[c] == 1) x = pc[c, 1]
        if (x ~ /^[0-9]+$/) np[c] = has[c] = 0
        else word_end(c, base)
        u = T[i + 1]
        if (u == "(") { add(c, "$"); push(c, "s"); d++; i++ }
        else if (t == "<" && u == "<") {
          i++
          if (T[i + 1] == "<") { redir[c] = "<<<"; i++ }
          else if (!ar[c] && !ag[c]) {
            redir[c] = "<<"
            if (substr(T[i + 1], 1, 1) == "-") {
              redir[c] = "<<-"
              T[i + 1] = substr(T[i + 1], 2)
              if (T[i + 1] == "") i++
            }
          }
        }
        else if (u == ">" || u == "&" || (t == ">" && u == "|")) { redir[c] = t u; i++ }
        else redir[c] = t
      }
      else if (t == "(") {
        cmd_end(c, base, level)
        # The ( that may open a pattern opens no group.
        if (arm(c) == 3) { st[c, cs[c]] = 4; continue }
        if (!ag[c] && T[i + 1] == "(") ag[c] = gd[c] + 1
        gd[c]++
        if (!qt[c]) print "O"
      }
      else if (t == ")") {
        cmd_end(c, base, level)
        if (in_pattern(c)) st[c, cs[c]] = 5
        else if (gd[c] > 0) {
          if (--gd[c] < ag[c]) ag[c] = 0
          if (!qt[c]) print "E"
        } else if (f == "s") { if (!qt[c]) print "E"; d-- }
      }
      else add(c, t)
    }
    if (joined) continue
    f = ft[d]
    if (f == "c" || f == "s" || f == "b") {
      cmd_end(d, base, level)
      if (hn[base]) body = 1
    } else add(d, "\n")
  }
  if (d > base + 1 || hn[base]) cut = 1
  # bash runs a command whose heredoc never ends, so what was read before the cut is still checked.
  for (; d > base; d--) {
    f = ft[d]
    if (f == "c" || f == "s" || f == "b") { cmd_end(d, base, level); if (!qt[d] && !(bare && d == base + 1)) print "E" }
  }
}
BEGIN {
  split("if then elif else do while until ! { } coproc", A, " ")
  for (i in A) keyword[A[i]] = 1
  # The wrappers, with the letters of their options that take a value.
  shorts["env"] = "uCSa"; longv["env"] = " --unset --chdir --split-string --argv0 "
  shorts["sudo"] = "ugCDhpRrTtUac"; longv["sudo"] = " --user --group --prompt --close-from --chdir --host --role --type --other-user --command-timeout --chroot "
  shorts["timeout"] = "sk"; longv["timeout"] = " --signal --kill-after "
  shorts["nice"] = "n"; longv["nice"] = " --adjustment "
  shorts["time"] = "of"; longv["time"] = " --output --format "
  shorts["stdbuf"] = "ioe"; longv["stdbuf"] = " --input --output --error "
  shorts["ionice"] = "cnpPu"; longv["ionice"] = " --class --classdata --pid --pgid --uid "
  shorts["exec"] = "a"
  shorts["command"] = shorts["builtin"] = shorts["nohup"] = shorts["setsid"] = ""
  nlong = split("--message --file --reuse-message --reedit-message --fixup --squash --author --date --template --cleanup --pathspec-from-file --trailer --unified --inter-hunk-context", longs, " ")
}
{ src[0, NR] = $0 }
END {
  lines[0] = NR
  reading(0, 0)
  print "Z " NR " " hit + 0 " " cut + 0
}
'

KW_READ=""
# kw_read <command> <its line count>: fills KW_REC, KW_HIT and KW_CUT. 1 when the reading can't be trusted.
# One process reads one command, so the second rule to ask gets the first one's reading.
kw_read() {
  local kw_out kw_last
  [[ -z "$KW_READ" ]] || return 0
  KW_REC=() KW_HIT=0 KW_CUT=0
  kw_out=$(LC_ALL=C awk "$KW_AWK" <<<"$1") || return 1
  mapfile -t KW_REC <<<"$kw_out"
  kw_last=${KW_REC[${#KW_REC[@]} - 1]}
  [[ "$kw_last" =~ ^Z\ ([0-9]+)\ ([012])\ ([01])$ && "${BASH_REMATCH[1]}" == "$2" ]] || return 1
  KW_HIT=${BASH_REMATCH[2]} KW_CUT=${BASH_REMATCH[3]} KW_READ=1
}

# kw_names <command> <word>...: the command holds each word, in any letter case and however it is split by quotes,
# backslashes and line ends. A regex, since taking those out of a long command with ${//} costs seconds.
kw_names() {
  local LC_ALL=C kw_q=$'[\'"\\\n]*' kw_word kw_re kw_i kw_rc=0 kw_cmd=$1
  shift
  shopt -s nocasematch
  for kw_word in "$@"; do
    kw_re=""
    for (( kw_i = 0; kw_i < ${#kw_word}; kw_i++ )); do kw_re+="${kw_re:+$kw_q}${kw_word:kw_i:1}"; done
    [[ "$kw_cmd" =~ $kw_re ]] || { kw_rc=1; break; }
  done
  shopt -u nocasematch
  return "$kw_rc"
}

# kw_may_commit <command>: whether the commit rule has to read it. "core" covers the key and the section that holds it,
# "hook" the cut-off commands that name one.
kw_may_commit() {
  kw_names "$1" hook || { kw_names "$1" git && { kw_names "$1" commit || kw_names "$1" core; }; }
}

# kw_commit_rule <command> <its line count>: 1, with KW_WHY, when the command is refused.
kw_commit_rule() {
  KW_WHY=""
  if ! kw_read "$1" "$2"; then
    KW_WHY="the guard can't read this command for its commit check (awk failed, or its closing record is missing). Nothing that names a commit or a hook passes until it can: kit-info health, or give the user the command."
    return 1
  fi
  case "$KW_HIT" in
    1) KW_WHY="this commit skips the repo's git hooks. Fix what the hook found, or leave the commit to the user. (Text that only mentions the flag goes in a message file: -F <file>.)" ;;
    2) KW_WHY="this changes git's hooks path, which decides whether the repo's hooks run. Leave that to the user and give them the command." ;;
    *)
      (( KW_CUT )) || return 0
      kw_names "$1" hook || { kw_names "$1" git && { kw_names "$1" commit || kw_names "$1" core.hookspath; }; } || return 0
      KW_WHY="this command can't be read to its end: a quote, a \$( or a heredoc is never closed. Close it, write a long message to a file and use -F <file>, or give the user the command." ;;
  esac
  return 1
}

# kw_may_change <command>: whether the hook rule has to read it: a > or a word of R17's list, however it is split by
# quotes, backslashes and line ends. Not the names of hooks: a link to one needn't hold them.
kw_may_change() {
  local LC_ALL=C kw_q=$'[\'"\\\n]*' kw_word kw_one kw_re="" kw_i
  [[ "$1" != *'>'* ]] || return 0
  for kw_word in rm unlink mv truncate chmod touch tee cp ln install sed dd; do
    kw_one=""
    for (( kw_i = 0; kw_i < ${#kw_word}; kw_i++ )); do kw_one+="${kw_one:+$kw_q}${kw_word:kw_i:1}"; done
    kw_re+="${kw_re:+|}$kw_one"
  done
  kw_re="(^|[^A-Za-z0-9_])($kw_re)([^A-Za-z0-9_]|\$)"
  [[ "$1" =~ $kw_re ]]
}

# kw_path <word>: adds the file it names, seen from KW_DIR, to KW_PATHS, and the word as written to KW_NAMED. A word
# that can't be resolved is left out: refusing it would stop ordinary scripts.
kw_path() {
  local kw_p=${1//$'\002'/$'\n'}
  case "$kw_p" in
    "" | *'$'* | *'`'* | *'*'* | *'?'* | *'['* | *'{'*) return 0 ;;
    \~ | \~/*) kw_p=$HOME${kw_p:1} ;;
    "~"*) return 0 ;;
  esac
  if [[ "$kw_p" != /* ]]; then
    [[ -n "$KW_DIR" ]] || return 0
    kw_p=$KW_DIR/$kw_p
  fi
  case "$kw_p" in /dev/null | /dev/stdout | /dev/stderr | /dev/tty) return 0 ;; esac
  KW_PATHS+=("$kw_p") KW_NAMED+=("$1")
}

# kw_changed <command name> <index of its first argument>: kw_path for each word of KW_W that the command writes, moves
# or deletes, by that command's own options. GNU programs take options anywhere, and any start of a long one.
kw_changed() {
  local kw_cmd=$1 kw_i kw_k kw_w kw_c kw_long kw_val kw_end=0 kw_script=0 kw_inplace=0 kw_mode=0 kw_dirs=0 kw_short="" kw_longs=""
  local -a kw_ops=() kw_to=()
  case "$kw_cmd" in
    rm | unlink | tee) ;;
    touch) kw_short=drt kw_longs="--date --reference --time" ;;
    truncate) kw_short=sr kw_longs="--size --reference" ;;
    chmod) kw_longs="--reference" ;;
    mv | ln) kw_short=tS kw_longs="--target-directory --suffix" ;;
    cp) kw_short=tS kw_longs="--target-directory --suffix --no-preserve --sparse" ;;
    install) kw_short=tSmog kw_longs="--target-directory --suffix --mode --owner --group --strip-program" ;;
    sed) kw_short=efl kw_longs="--expression --file --line-length" ;;
    dd)
      for (( kw_i = $2; kw_i < ${#KW_W[@]}; kw_i++ )); do
        [[ "${KW_W[kw_i]}" != of=* ]] || kw_path "${KW_W[kw_i]#of=}"
      done
      return 0 ;;
    *) return 0 ;;
  esac
  for (( kw_i = $2; kw_i < ${#KW_W[@]}; kw_i++ )); do
    kw_w=${KW_W[kw_i]}
    if (( kw_end )) || [[ "$kw_w" != -?* ]]; then kw_ops+=("$kw_w"); continue; fi
    if [[ "$kw_w" == -- ]]; then kw_end=1; continue; fi
    # chmod -x is a mode and not an option, so no operand is left to stand for the mode.
    if [[ "$kw_cmd" == chmod && "$kw_w" == -[rwxXstugo0-7,+=]* ]]; then kw_mode=1; continue; fi
    kw_c="" kw_val=""
    if [[ "$kw_w" == --* ]]; then
      kw_long=${kw_w%%=*}
      [[ "$kw_cmd" != sed || "--in-place" != "$kw_long"* ]] || kw_inplace=1
      [[ "$kw_cmd" != install || "--directory" != "$kw_long"* ]] || kw_dirs=1
      [[ "$kw_cmd" != install || "$kw_long" != --strip ]] || continue
      for kw_val in $kw_longs; do
        [[ "$kw_val" == "$kw_long"* ]] || continue
        kw_c=$kw_val; break
      done
      [[ -n "$kw_c" ]] || continue
      if [[ "$kw_w" == *=* ]]; then kw_val=${kw_w#*=}; else kw_i=$(( kw_i + 1 )); kw_val=${KW_W[kw_i]-}; fi
    else
      for (( kw_k = 1; kw_k < ${#kw_w}; kw_k++ )); do
        kw_c=${kw_w:kw_k:1}
        [[ "$kw_cmd" != sed || "$kw_c" != i ]] || { kw_inplace=1; kw_c=""; break; }
        [[ "$kw_cmd" != install || "$kw_c" != d ]] || kw_dirs=1
        if [[ "$kw_short" == *"$kw_c"* ]]; then
          kw_val=${kw_w:kw_k+1}
          [[ -n "$kw_val" ]] || { kw_i=$(( kw_i + 1 )); kw_val=${KW_W[kw_i]-}; }
          break
        fi
        kw_c=""
      done
    fi
    case "$kw_cmd $kw_c" in
      "mv t" | "cp t" | "ln t" | "install t" | *" --target-directory") kw_to+=("$kw_val") ;;
      "sed e" | "sed f" | "sed --expression" | "sed --file") kw_script=1 ;;
      "chmod --reference") kw_mode=1 ;;
    esac
  done
  case "$kw_cmd" in
    chmod) (( kw_mode )) || kw_ops=("${kw_ops[@]:1}") ;;
    sed)
      (( kw_inplace )) || return 0
      (( kw_script )) || kw_ops=("${kw_ops[@]:1}") ;;
    mv) kw_ops+=(${kw_to[@]+"${kw_to[@]}"}) ;;
    cp | ln | install)
      if (( ${#kw_to[@]} )); then kw_ops=("${kw_to[@]}")
      elif (( kw_dirs )); then :
      elif (( ${#kw_ops[@]} > 1 )); then kw_ops=("${kw_ops[-1]}")
      elif [[ "$kw_cmd" == ln ]] && (( ${#kw_ops[@]} )); then
        # With one operand, ln makes the link here, under the target's last name.
        kw_w=${kw_ops[0]%/}; kw_ops=("${kw_w##*/}")
      else return 0
      fi ;;
  esac
  for kw_w in ${kw_ops[@]+"${kw_ops[@]}"}; do kw_path "$kw_w"; done
}

# kw_targets <cwd>: KW_PATHS and KW_NAMED, from the reading in KW_REC: what the redirections write and what R17's
# commands change, each seen from the directory its command is in.
kw_targets() {
  local LC_ALL=C kw_r kw_h=0 kw_op kw_to kw_name kw_i kw_phys=0
  local -a kw_red=() kw_dirs=()
  KW_DIR=$1 KW_PATHS=() KW_NAMED=() KW_W=()
  for kw_r in "${KW_REC[@]}"; do
    case "$kw_r" in
      O) kw_dirs+=("$KW_DIR") ;;
      E) if (( ${#kw_dirs[@]} )); then KW_DIR=${kw_dirs[-1]}; unset 'kw_dirs[-1]'; fi ;;
      "C "*) kw_h=${kw_r#C } KW_W=() kw_red=() ;;
      "W "*) KW_W+=("${kw_r#W }") ;;
      "R "*) kw_red+=("${kw_r#R }") ;;
      .)
        for kw_to in ${kw_red[@]+"${kw_red[@]}"}; do
          kw_op=${kw_to%% *} kw_to=${kw_to#* }
          case "$kw_op" in
            '>' | '>>' | '>|' | '&>' | '&>>') kw_path "$kw_to" ;;
            '>&') [[ "$kw_to" == - || "$kw_to" =~ ^[0-9]+-?$ ]] || kw_path "$kw_to" ;;
          esac
        done
        if [[ ! "$kw_h" =~ ^[0-9]+$ ]] || (( kw_h < 1 || kw_h > ${#KW_W[@]} )); then continue; fi
        kw_name=${KW_W[kw_h - 1]##*/}
        if [[ "$kw_name" == set ]]; then
          for kw_to in "${KW_W[@]:kw_h}"; do [[ "$kw_to" != -*P* && "$kw_to" != physical ]] || kw_phys=1; done
          continue
        fi
        if [[ "$kw_name" != cd ]]; then kw_changed "$kw_name" "$kw_h"; continue; fi
        for (( kw_i = kw_h; kw_i < ${#KW_W[@]}; kw_i++ )); do
          [[ "${KW_W[kw_i]}" == -?* ]] || break
          [[ "${KW_W[kw_i]}" != *P* ]] || kw_phys=1
        done
        kw_to=${KW_W[kw_i]-"~"}
        case "$kw_to" in
          - | *'$'* | *'`'* | *'*'* | *'?'* | *'['* | *'{'*) KW_DIR="" ;;
          \~ | \~/*) KW_DIR=$HOME${kw_to:1} ;;
          "~"*) KW_DIR="" ;;
          /*) KW_DIR=$kw_to ;;
          *) [[ -z "$KW_DIR" ]] || KW_DIR+=/$kw_to ;;
        esac
        # Kept short, or many cds cost more than their number. cd takes .. out as text, except when it is physical:
        # from there on the links have to stay in, for realpath to follow.
        if [[ -n "$KW_DIR" ]] && (( ! kw_phys )); then khf_lex "$KW_DIR"; KW_DIR=$KHF_LEX; fi ;;
    esac
  done
}

# kw_hook_rule <command> <its line count> <cwd>: 1, with KW_WHY, when the command is refused.
kw_hook_rule() {
  local kw_p kw_co kw_i kw_unread="" kw_rc=0
  local -a kw_cos=() kw_blind=() kw_real=()
  local -A kw_seen=()
  local kw_cant="the guard can't tell whether this command changes the repo's git hook (realpath failed). Check with kit-info health, or give the user the command."
  KW_WHY=""
  if ! kw_read "$1" "$2"; then
    KW_WHY="the guard can't read this command for its check of the repo's hooks (awk failed, or its closing record is missing). Nothing that may change a file passes until it can: kit-info health, or give the user the command."
    return 1
  fi
  kw_targets "$3"
  (( ${#KW_PATHS[@]} )) || return 0
  # One repo: the one the command starts in. Only a command from no repo (a workspace's root) goes by its paths.
  if khf_checkout "$3"; then
    kw_cos=("$KHF_CO")
  else
    # By the resolved paths too: a link beside the repos can lead into one.
    while IFS= read -r -d '' kw_p; do kw_real+=("$kw_p"); done < <(realpath -m -z -- "${KW_PATHS[@]}" 2>/dev/null; printf 'realpath-exit=%s\0' "$?")
    if (( ${#kw_real[@]} != ${#KW_PATHS[@]} + 1 )) || [[ "${kw_real[-1]}" != realpath-exit=0 ]]; then
      KW_WHY=$kw_cant
      return 1
    fi
    unset 'kw_real[-1]'
    for kw_p in "${KW_PATHS[@]}" "${kw_real[@]}"; do
      [[ -z "${kw_seen["${kw_p%/*}/"]-}" ]] || continue
      kw_seen["${kw_p%/*}/"]=1
      khf_checkout "$kw_p" || continue
      [[ -n "${kw_seen["$KHF_CO"]-}" ]] || kw_cos+=("$KHF_CO")
      kw_seen["$KHF_CO"]=1
    done
  fi
  for kw_co in ${kw_cos[@]+"${kw_cos[@]}"}; do
    khf_load "$kw_co" || { kw_unread=$KHF_WHY; kw_blind+=("$kw_co"); }
  done
  for kw_co in ${kw_blind[@]+"${kw_blind[@]}"}; do
    for (( kw_i = 0; kw_i < ${#KW_PATHS[@]}; kw_i++ )); do
      kw_p=${kw_real[kw_i]-}
      [[ "${KW_PATHS[kw_i]#"$kw_co"/}" == *hooks* || "${KW_NAMED[kw_i]#"$kw_co"/}" == *hooks* || "${kw_p#"$kw_co"/}" == *hooks* ]] || continue
      KW_WHY="$kw_unread. Until it can, a change of a path that holds \"hooks\" isn't an agent's to make: give the user the command."
      return 1
    done
  done
  khf_match "${KW_PATHS[@]}" || kw_rc=$?
  case "$kw_rc" in
    1) return 0 ;;
    0) KW_WHY="this command changes the repo's git hook or its hooks directory, which runs on every commit. Leave that to the user: give them the command and say why it's needed." ;;
    *) KW_WHY=$kw_cant ;;
  esac
  return 1
}
# kw_hook_rule stays the last function: hooks/kit-guard-bash.sh takes it as the sign that the whole file loaded.
