#!/usr/bin/env bash

set -euo pipefail

export LC_ALL=C

program_name="test-linux-distribution"
consumer_image="ubuntu:24.04@sha256:561618e2c15bf2397621dd04f96926663a3b5616c189cf7e38db7e82f5c538ea"

usage() {
  cat <<'USAGE'
Usage:
  tooling/test-linux-distribution.sh OUTPUT_DIRECTORY

Transfer the final Linux release archive and its checksum into
a locked-down Ubuntu 24.04 container with no Racket installation, then run the
guide, runtime-input, terminal, and relocation acceptance checks.
USAGE
}

die() {
  printf '%s: %s\n' "$program_name" "$1" >&2
  exit 2
}

dotenv_component() {
  local lower_path="${1,,}"
  [[ "/$lower_path/" =~ /([^/]*\.)?env(\.[^/]*)?/ ]]
}

dotenv_name_expression=(
  -iname '.env' -o
  -iname '*.env' -o
  -iname '.env.*' -o
  -iname '*.env.*'
)

run_inside_consumer() {
  [[ "$#" -eq 3 ]] || die "internal consumer arguments are invalid"
  local archive_name="$1"
  local artifact_root_name="$2"
  local product_version="$3"
  local transfer_directory="/transfer"
  local archive_path="$transfer_directory/$archive_name"
  local checksum_path="$transfer_directory/SHA256SUMS"
  local scratch_root="/tmp/attalambda-consumer"
  local first_parent="$scratch_root/first path with spaces"
  local first_root="$first_parent/$artifact_root_name"
  local second_parent="$scratch_root/second relocated path"
  local second_root="$second_parent/$artifact_root_name"
  local server_pid=""

  cleanup_consumer() {
    if [[ -n "${server_pid:-}" ]] && kill -0 "$server_pid" 2>/dev/null; then
      kill "$server_pid" 2>/dev/null || true
      wait "$server_pid" 2>/dev/null || true
    fi
  }
  trap cleanup_consumer EXIT

  command -v racket >/dev/null 2>&1 && die "consumer unexpectedly has a racket command"
  command -v raco >/dev/null 2>&1 && die "consumer unexpectedly has a raco command"
  command -v python3 >/dev/null 2>&1 || die "test-only Python3 is unavailable"
  python3 -c 'import fcntl, os, pty, select, signal, struct, subprocess, termios, unittest; assert hasattr(os, "pidfd_open")'
  [[ -f "$archive_path" && ! -L "$archive_path" ]] || die "transferred archive is unavailable"
  [[ -f "$checksum_path" && ! -L "$checksum_path" ]] || die "transferred checksum manifest is unavailable"

  local expected_checksum_line
  expected_checksum_line="$(<"$checksum_path")"
  [[ "$expected_checksum_line" =~ ^[0-9a-f]{64}[[:space:]][[:space:]]${archive_name//./\.}$ ]] ||
    die "checksum manifest does not contain exactly the transferred archive"
  (cd "$transfer_directory" && sha256sum -c SHA256SUMS >/dev/null)

  while IFS= read -r archive_entry; do
    [[ "$archive_entry" == "$artifact_root_name" ||
       "$archive_entry" == "$artifact_root_name/"* ]] ||
      die "archive contains an entry outside its one root directory"
    [[ "$archive_entry" != /* &&
       "/$archive_entry/" != *'/../'* ]] ||
      die "archive contains an unsafe path"
    dotenv_component "$archive_entry" && die "archive contains a dotenv path"
  done < <(tar -tzf "$archive_path")

  mkdir -p -- "$first_parent"
  cp -- "$archive_path" "$first_parent/$archive_name"
  cp -- "$checksum_path" "$first_parent/SHA256SUMS"
  (
    cd "$first_parent"
    awk '$2 == "'"$archive_name"'" { print }' SHA256SUMS | sha256sum -c -
    tar -xzf "$archive_name"
  )
  [[ -d "$first_root" && ! -L "$first_root" ]] || die "archive root is unavailable"

  while IFS= read -r -d '' linked_path; do
    die "extracted artifact contains a symlink"
  done < <(
    find "$first_root" \
      \( "${dotenv_name_expression[@]}" \) -prune -o \
      -type l -print0
  )

  for required_path in \
    bin/attalambda \
    examples/hello.attl \
    examples/stdout.attl \
    examples/file-round-trip.attl \
    examples/http-server.attl \
    examples/foundations.attl \
    GETTING_STARTED.md \
    BUILD-MANIFEST.txt \
    LICENSE \
    THIRD_PARTY_NOTICES.md; do
    [[ -f "$first_root/$required_path" && ! -L "$first_root/$required_path" ]] ||
      die "artifact is missing required file: $required_path"
  done
  [[ -d "$first_root/lib" && ! -L "$first_root/lib" ]] || die "artifact is missing lib/"
  [[ -x "$first_root/bin/attalambda" ]] || die "bin/attalambda is not executable"
  [[ ! -e "$first_root/UNPUBLISHED-DEVELOPMENT-ARTIFACT.txt" &&
     ! -L "$first_root/UNPUBLISHED-DEVELOPMENT-ARTIFACT.txt" ]] ||
    die "release archive contains the retired development warning"

  local actual_top_level="$scratch_root/actual-top-level.txt"
  local expected_top_level="$scratch_root/expected-top-level.txt"
  find "$first_root" -mindepth 1 -maxdepth 1 \
    \( "${dotenv_name_expression[@]}" \) -prune -o \
    -printf '%f\n' |
    sort > "$actual_top_level"
  printf '%s\n' \
    BUILD-MANIFEST.txt \
    GETTING_STARTED.md \
    LICENSE \
    THIRD_PARTY_NOTICES.md \
    bin \
    examples \
    lib |
    sort > "$expected_top_level"
  cmp -s "$actual_top_level" "$expected_top_level" ||
    die "artifact top-level layout differs from the contract"

  local actual_bin="$scratch_root/actual-bin.txt"
  local actual_examples="$scratch_root/actual-examples.txt"
  find "$first_root/bin" -mindepth 1 -maxdepth 1 \
    \( "${dotenv_name_expression[@]}" \) -prune -o \
    -printf '%f\n' |
    sort > "$actual_bin"
  printf '%s\n' attalambda > "$scratch_root/expected-bin.txt"
  cmp -s "$actual_bin" "$scratch_root/expected-bin.txt" ||
    die "artifact bin/ inventory differs from the contract"
  find "$first_root/examples" -mindepth 1 -maxdepth 1 \
    \( "${dotenv_name_expression[@]}" \) -prune -o \
    -printf '%f\n' |
    sort > "$actual_examples"
  printf '%s\n' file-round-trip.attl foundations.attl hello.attl http-server.attl stdout.attl \
    > "$scratch_root/expected-examples.txt"
  cmp -s "$actual_examples" "$scratch_root/expected-examples.txt" ||
    die "artifact examples/ inventory differs from the contract"

  local actual_inventory="$scratch_root/actual-inventory.txt"
  local manifest_inventory="$scratch_root/manifest-inventory.txt"
  find "$first_root" \
    \( "${dotenv_name_expression[@]}" \) -prune -o \
    -type f -printf '%P\n' |
    sort > "$actual_inventory"
  local artifact_file_count
  local unpacked_regular_file_bytes
  local runtime_file_count
  artifact_file_count="$(wc -l < "$actual_inventory")"
  unpacked_regular_file_bytes="$(
    find "$first_root" \
      \( "${dotenv_name_expression[@]}" \) -prune -o \
      -type f -printf '%s\n' |
      awk '{ total += $1 } END { print total }'
  )"
  runtime_file_count="$(
    find "$first_root/bin" "$first_root/lib" \
      \( "${dotenv_name_expression[@]}" \) -prune -o \
      -type f -printf '.\n' |
      wc -l
  )"
  awk '
    /^Artifact file inventory:$/ { inventory=1; next }
    /^Observed dynamic system-library assumptions:$/ { inventory=0 }
    inventory && /^  / { sub(/^  /, ""); print }
  ' "$first_root/BUILD-MANIFEST.txt" > "$manifest_inventory"
  cmp -s "$actual_inventory" "$manifest_inventory" ||
    die "BUILD-MANIFEST.txt file inventory differs from the artifact"

  grep -Fxq "Product version: $product_version" "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest version mismatch"
  grep -Fxq 'Target identifier: linux-x86_64' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest target mismatch"
  grep -Fxq 'Racket version: 9.3' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest Racket version mismatch"
  grep -Fxq 'Racket variant: CS' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest Racket variant mismatch"
  grep -Fxq 'Racket promise patch SHA-256: 179be1bbde34542758c87b364ae7717c7355cba58cb880875faf137c521ab1a9' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest promise patch mismatch"
  grep -Fxq 'Racket promise source SHA-256: bca5b526943be123c8f3fbad24d30556fe3ffea1dc60b6d9c28ec8875e27c7eb' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest corrected promise source mismatch"
  grep -Fxq 'Expeditor patch SHA-256: 954cdc83b8ee684512a5c3c131d4bc48dd30c40a6a6e8c5a884b3f46dc98b755' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest corrected editor mismatch"
  grep -Fxq 'Expeditor main.rkt SHA-256: 5bc2e1e1ac8b08b40f52d8b4ef259612330fc63799ee932a6b3947eda70188ff' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest corrected editor mismatch"
  grep -Fxq 'Expeditor private/ee.rkt SHA-256: 5e3f9f407745db422ad53e21d1de855b0ff619af9c1079802e94f80efe3449f6' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest corrected editor mismatch"
  grep -Fxq 'Expeditor private/screen.rkt SHA-256: 58da8a119d445728f684d1eebb70e4d1196a8fa699925c62731870ba1bf6e262' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest corrected editor mismatch"
  grep -Fxq 'Expeditor private/terminal.rkt SHA-256: 657c809503ba85b590c21ceeb0260d1253dc0440527eeba2be72d47db3c52f3e' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest corrected editor mismatch"
  grep -Fxq 'Expeditor private/wstring.rkt SHA-256: 26ff7df942f7acd4332a5a6b4fd9e74abd7d5b2b14cb9a2f54ce862c2ffb07c2' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest corrected editor mismatch"
  grep -Eq '^Source commit: [0-9a-f]{40}$' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest source commit is invalid"
  grep -Fxq 'Archive checksum: external sibling SHA256SUMS' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest checksum contract mismatch"
  grep -Fxq 'Artifact status: final release artifact' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest release status mismatch"
  grep -Fxq 'Repository license SHA-256: cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest repository-license hash mismatch"
  grep -Fxq 'Third-party notices SHA-256: d480dcda59df5e54a4185fa2293a04f6ff40ebf1e79712d29e51d8490b87b024' "$first_root/BUILD-MANIFEST.txt" ||
    die "build manifest notice hash mismatch"
  [[ "$(sha256sum "$first_root/LICENSE" | awk '{print $1}')" == \
      "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30" ]] ||
    die "repository license bytes differ from the approved license"
  [[ "$(sha256sum "$first_root/THIRD_PARTY_NOTICES.md" | awk '{print $1}')" == \
      "d480dcda59df5e54a4185fa2293a04f6ff40ebf1e79712d29e51d8490b87b024" ]] ||
    die "third-party notices differ from the recorded notice digest"
  grep -Fxq "awk '\$2 == \"$archive_name\" { print }' SHA256SUMS | sha256sum -c -" "$first_root/GETTING_STARTED.md" ||
    die "guide checksum command mismatch"
  grep -Fxq "tar -xzf $archive_name" "$first_root/GETTING_STARTED.md" ||
    die "guide extraction command mismatch"
  grep -Fxq "cd $artifact_root_name" "$first_root/GETTING_STARTED.md" ||
    die "guide directory command mismatch"
  grep -Fxq './bin/attalambda --version' "$first_root/GETTING_STARTED.md" ||
    die "guide version command mismatch"
  grep -Fxq './bin/attalambda examples/hello.attl' "$first_root/GETTING_STARTED.md" ||
    die "guide hello command mismatch"
  grep -Fxq './bin/attalambda my-program.attl' "$first_root/GETTING_STARTED.md" ||
    die "guide custom-program command mismatch"

  local attalambda="$first_root/bin/attalambda"
  local stdout_file="$scratch_root/stdout.txt"
  local stderr_file="$scratch_root/stderr.txt"
  local expected_file="$scratch_root/expected-output.txt"

  check_captured_output() {
    local expected_output="$1"
    local failure_label="$2"
    printf '%s' "$expected_output" > "$expected_file"
    cmp -s "$stdout_file" "$expected_file" || die "$failure_label output mismatch"
    [[ ! -s "$stderr_file" ]] || die "$failure_label wrote stderr"
  }

  local first_startup_begin
  local first_startup_end
  local first_startup_milliseconds
  first_startup_begin="$(date +%s%N)"
  (
    cd "$first_parent"
    cd "$artifact_root_name"
    ./bin/attalambda --version >"$stdout_file" 2>"$stderr_file"
  )
  first_startup_end="$(date +%s%N)"
  first_startup_milliseconds=$(( (first_startup_end - first_startup_begin + 999999) / 1000000 ))
  check_captured_output "AttaLambda $product_version"$'\n' "packaged version"

  "$attalambda" --help >"$stdout_file" 2>"$stderr_file"
  check_captured_output \
    $'Usage:\n  attalambda [--no-history]\n  attalambda --repl [--no-history]\n  attalambda FILE.attl\n  attalambda --check FILE.attl\n  attalambda --check=SYSTEM FILE.attl\n  attalambda --program ENTRY.attl [LIB.attl ...]\n  attalambda --check[=SYSTEM] --program ENTRY.attl [LIB.attl ...]\n  attalambda --help\n  attalambda --version\n\nSYSTEM is simple, hm (default), system-f, system-f-omega, or occurrence.\n' \
    "packaged help"

  (cd "$first_root" && ./bin/attalambda examples/hello.attl \
    >"$stdout_file" 2>"$stderr_file")
  check_captured_output $'Hello from AttaLambda.\n' "guide hello"

  printf '%s\n' \
    '#lang attalambda' \
    '' \
    '(stdout "My first AttaLambda program.\n")' \
    > "$first_root/my-program.attl"
  (cd "$first_root" && ./bin/attalambda my-program.attl \
    >"$stdout_file" 2>"$stderr_file")
  check_captured_output $'My first AttaLambda program.\n' "guide custom program"

  local generated_source="$scratch_root/generated-after-packaging.attl"
  printf '%s\n' \
    '#lang attalambda' \
    '' \
    '(stdout "Generated after packaging.\n")' \
    > "$generated_source"
  "$attalambda" "$generated_source" >"$stdout_file" 2>"$stderr_file"
  check_captured_output $'Generated after packaging.\n' "generated source"

  local public_api_source="$scratch_root/public-api.attl"
  cat > "$public_api_source" <<'PROGRAM'
#lang attalambda

(def check condition = (stdout (if condition "." "!")))
(def values = (cons 1 (cons 2 (cons 3 NIL))))
(def nested = (cons (cons 1 (cons (cons 2 NIL) NIL)) (cons (cons 3 NIL) NIL)))
(rec loop value = (loop value))
(rec countdown count answer =
  (if (eq count 0) answer (countdown (sub count 1) answer)))
(def a = 1)
(def x = 2)
(def n = 3)
(def m = 4)

(check (eq (head values) 1))
(check (eq (head (tail values)) 2))
(check (eq (len values) 3))
(check (eq (len (take 2 values)) 2))
(check (is-nil (drop 3 values)))
(check (option-case (nth 1 values) (eq 2) FALSE))
(check (eq (len (take-while (lt 1) values)) 0))
(check (eq (head (drop-while (eq 1) values)) 2))
(check (eq (len (append values (cons 4 NIL))) 4))
(check (eq (head (reverse values)) 3))
(check (eq (head (tail (head (zip values (reverse values))))) 3))
(check (eq (len (concat nested)) 3))
(check (eq (head (head (tail (concat nested)))) 2))
(check (eq (reduce add 0 (flatten nested)) 6))
(check (eq (reduce add 0 (map succ values)) 9))
(check (eq (head (filter (lambda (value) (gt value 1)) values)) 2))
(check (eq (reduce sub 10 values) 4))
(check (any? (eq 2) values))
(check (all? (lambda (value) (lt value 4)) values))
(check (option-case (find (eq 2) values) (eq 2) FALSE))
(check (option-case (find-index (eq 2) values) (eq 1) FALSE))
(check (contains? eq 2 values))
(check (and (eq (reduce add 0 (range -2 3)) 0) (eq (len (range -2 3)) 5)))
(check (string-eq (make-string (repeat 3 #\x)) "xxx"))
(check (is-nil (repeat 0 (loop NIL))))
(check (and (eq a 1) (and (eq x 2) (and (eq n 3) (eq m 4)))))
(check (option-case (map-lookup (map-set (make-map eq) 1 7) 1) (eq 7) FALSE))
(check (and (char-eq #\a (make-char 97)) (char-eq #\A (string-head "A"))))
(check (string-eq (make-string (cons #\( (cons #\) (cons #\space (cons #\tab (cons #\newline (cons #\return NIL))))))) "() \t\n\r"))
(check (any? (lambda (value) (if (eq value 1) TRUE (loop value))) values))
(check (eq ((countdown 3) 7) 7))
PROGRAM
  timeout 20 "$attalambda" "$public_api_source" >"$stdout_file" 2>"$stderr_file"
  check_captured_output '...............................' "packaged public API"
  printf 'packaged_public_api=passed\n'

  local printing_source="$scratch_root/printing-api.attl"
  cat > "$printing_source" <<'PROGRAM'
#lang attalambda

(def check condition = (stdout (if condition "." "!")))
(def nested = (some (make-ok (cons 1 (cons TRUE (cons "hello" NIL))))))
(check (string-eq (rat-to-string -7/3) "-7/3"))
(check (string-eq (bool-to-string TRUE) "TRUE"))
(check (string-eq (unit-to-string UNIT) "UNIT"))
(check (string-eq (byte-to-string (make-byte 255)) "BYTE(255)"))
(check (string-eq (char-to-string #\newline) "#\\newline"))
(check (string-eq (string-to-string "é\n") "\"\\xC3\\xA9\\n\""))
(check (string-eq (list-to-string (cons 1 (cons TRUE NIL))) "[1, TRUE]"))
(check (string-eq (option-to-string (some 5)) "SOME(5)"))
(check (string-eq (result-to-string (div 1 0)) "ERR(ERROR(DIVIDE-BY-ZERO))"))
(check (string-eq (map-to-string (map-set (make-map string-eq) "answer" 42)) "{\"answer\": 42}"))
(check (string-eq (error-to-string (head NIL)) "ERROR(EMPTY-LIST\n  -> head(result))"))
(check (string-eq (value-to-string nested) "SOME(OK([1, TRUE, \"hello\"]))"))
(check (is-ok (print nested)))
(if FALSE (print "unused") UNIT)
(stdout "hello")
(print "hello")
PROGRAM
  timeout 20 "$attalambda" "$printing_source" >"$stdout_file" 2>"$stderr_file"
  check_captured_output '............SOME(OK([1, TRUE, "hello"])).hello"hello"' "packaged printing API"
  printf 'packaged_printing_api=passed\n'

  local sugar_source="$scratch_root/small-lisp-sugar.attl"
  cat > "$sugar_source" <<'PROGRAM'
#lang attalambda
(rec loop x = (loop x))
(def sum = (lambda (x y z) (add x (add y z))))
(def plus-two = (sum 2))
(print (list))
(print (list (list 1 2) (list 3 4)))
(print (list (plus-two 3 4)
             (let ((x 2) (y (add x 3))) y)
             (let x = 6 x)
             ((lambda (x) x) 7)))
(stdout (cond (FALSE (loop NIL)) (TRUE "lazy") (else (loop NIL))))
(print (cond (FALSE 0) (else 8)))
PROGRAM
  timeout 20 "$attalambda" "$sugar_source" >"$stdout_file" 2>"$stderr_file"
  check_captured_output '[][[1, 2], [3, 4]][9, 5, 6, 7]lazy8' "packaged small Lisp sugar"
  printf 'packaged_small_lisp_sugar=passed\n'

  local completion_work="$scratch_root/completion-work"
  mkdir -p -- "$completion_work"
  check_program_status() {
    local label="$1"
    local expected_status="$2"
    local source_body="$3"
    local program="$completion_work/$label.attl"
    local actual_status
    printf '%s\n' '#lang attalambda' "$source_body" > "$program"
    if (cd "$completion_work" && timeout 20 "$attalambda" "$program" \
        >"$stdout_file" 2>"$stderr_file"); then
      actual_status=0
    else
      actual_status=$?
    fi
    [[ "$actual_status" -eq "$expected_status" ]] ||
      die "$label status mismatch: expected $expected_status, got $actual_status"
    check_captured_output '' "$label"
    printf '%s=%s\n' "$label" "$actual_status"
  }

  check_program_status packaged_exit_zero_status 0 '(exit 0)'
  check_program_status packaged_exit_one_status 1 '(exit 1)'
  check_program_status packaged_default_status 0 \
    $'(add TRUE 1)\n(div 1 0)\n(read-file "absent-exit-input.txt")'
  check_program_status packaged_missing_file_fatal_status 1 \
    $'(def outcome = (read-file "absent-exit-input.txt"))\n(if (is-err outcome) (exit 1) (exit 0))'
  check_program_status packaged_missing_file_recoverable_status 0 \
    $'(def outcome = (read-file "absent-exit-input.txt"))\n(if (is-err outcome) (exit 0) (exit 1))'

  local decoy_root="$scratch_root/decoy-collections"
  mkdir -p -- "$decoy_root/attalambda/lang"
  printf '%s\n' 'this external reader must never be loaded' \
    > "$decoy_root/attalambda/lang/reader.rkt"
  PLTCOLLECTS="$decoy_root" "$attalambda" "$generated_source" \
    >"$stdout_file" 2>"$stderr_file"
  check_captured_output $'Generated after packaging.\n' "embedded-language precedence run"

  local stdout_work="$scratch_root/stdout-work"
  mkdir -p -- "$stdout_work"
  (cd "$stdout_work" && "$attalambda" "$first_root/examples/stdout.attl" \
    >"$stdout_file" 2>"$stderr_file")
  check_captured_output $'Hello from AttaLambda.\n' "stdout example"

  local file_work="$scratch_root/file-work"
  mkdir -p -- "$file_work"
  (cd "$file_work" && "$attalambda" "$first_root/examples/file-round-trip.attl" \
    >"$stdout_file" 2>"$stderr_file")
  check_captured_output $'AttaLambda file round trip.\n' "file round trip"
  printf '%s' $'AttaLambda file round trip.\n' > "$expected_file"
  cmp -s "$file_work/attalambda-round-trip.txt" "$expected_file" ||
    die "packaged file round trip wrote the wrong bytes"

  local http_work="$scratch_root/http-work"
  local announcement_file="$scratch_root/http-announcement.txt"
  local http_error_file="$scratch_root/http-stderr.txt"
  local response_file="$scratch_root/http-response.txt"
  mkdir -p -- "$http_work"
  (cd "$http_work" && timeout 20 "$attalambda" "$first_root/examples/http-server.attl" \
    > "$announcement_file" 2> "$http_error_file") &
  server_pid="$!"
  for _attempt in $(seq 1 200); do
    [[ -s "$announcement_file" ]] && break
    kill -0 "$server_pid" 2>/dev/null || break
    sleep 0.05
  done
  local announcement
  announcement="$(<"$announcement_file")"
  [[ "$announcement" =~ ^Listening[[:space:]]on[[:space:]]http://127\.0\.0\.1:([0-9]+)/lambda$ ]] ||
    die "packaged HTTP example did not announce an ephemeral loopback URL"
  local bound_port="${BASH_REMATCH[1]}"
  exec 3<>"/dev/tcp/127.0.0.1/$bound_port"
  printf 'GET /lambda HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n' >&3
  cat <&3 > "$response_file"
  exec 3<&-
  exec 3>&-
  wait "$server_pid"
  server_pid=""
  [[ ! -s "$http_error_file" ]] || die "HTTP example wrote stderr"
  grep -Fq $'HTTP/1.1 200 OK\r' "$response_file" || die "HTTP response status mismatch"
  sed -n '/^\r$/,$p' "$response_file" | sed '1d' > "$scratch_root/http-body.txt"
  printf '%s' $'Hello from AttaLambda.\n' > "$expected_file"
  cmp -s "$scratch_root/http-body.txt" "$expected_file" ||
    die "HTTP response body mismatch"

  local input_source="$scratch_root/runtime-input.attl"
  cat > "$input_source" <<'PROGRAM'
#lang attalambda
(def saved = (read-line UNIT))
(print saved)
(stdout "\n")
(print saved)
(stdout "\n")
(print (read-line UNIT))
(stdout "\n")
(print (read-line UNIT))
(stdout "\n")
(print (read-line UNIT))
(stdout "\n")
PROGRAM
  check_interactive_and_input() {
    printf 'first\r\n\n\377\000\n' > "$scratch_root/runtime-input.bin"
    timeout 20 "$attalambda" "$input_source" < "$scratch_root/runtime-input.bin" \
      > "$stdout_file" 2> "$stderr_file"
    check_captured_output \
      $'OK(SOME("first"))\nOK(SOME("first"))\nOK(SOME(""))\nOK(SOME("\\xFF\\x00"))\nOK(NONE)\n' \
      "saved input, byte preservation and EOF"
    timeout 20 "$attalambda" --repl --no-history > "$stdout_file" 2> "$stderr_file" <<'SOURCE'
(def x = 1)
(def plus-x n = (add x n))
(def x = 10)
(plus-x 1)
(add x 1)
TRUE
:quit
SOURCE
    check_captured_output $'=> 2\n=> 11\n=> TRUE\n' "documented snapshot transcript"
  }
  check_interactive_and_input

  check_static_typing() {
    # Only the delivered command, guide and synthetic source enter these checks.
    # The same acceptance runs again after the entire artifact is relocated.
    python3 -I -B - "$attalambda" "$scratch_root" <<'STATIC_CHECK_ACCEPTANCE'
import json
import os
from pathlib import Path
import select
import signal
import socket
import subprocess
import sys
import tempfile

executable = sys.argv[1]
with tempfile.TemporaryDirectory(prefix="static-checks-", dir=sys.argv[2]) as temporary:
    work = Path(temporary)
    profile = work / "unused-personal-state"
    environment = dict(os.environ, XDG_CONFIG_HOME=str(profile), XDG_STATE_HOME=str(profile))
    sequence = 0

    def source(body):
        global sequence
        sequence += 1
        path = work / f"source {sequence}.attl"
        path.write_text("#lang attalambda\n" + body + "\n", encoding="utf-8")
        return path

    def invoke(arguments, status, **options):
        result = subprocess.run([executable, *map(str, arguments)], cwd=work, env=environment,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=45, **options)
        assert result.returncode == status, (arguments, result.returncode, result.stdout, result.stderr)
        return result

    def check_report(arguments, status, reason=None, *, flag="--check", **options):
        result = invoke([flag, *arguments], status, **options)
        system = flag.partition("=")[2] or "hm"
        assert f"System: {system}".encode() in result.stdout.splitlines(), result.stdout
        header = {0: b"FULL PASS", 1: b"FAIL", 2: b"PARTIAL"}[status]
        assert result.stdout.startswith(b"Static type check: " + header + b"\n"), result.stdout
        assert result.stderr == b"", result.stderr
        if reason:
            assert reason in result.stdout, result.stdout
        return result

    def check_file(path, status, reason=None, **options):
        return check_report([path], status, reason, **options)

    def check(body, status, reason=None, **options):
        return check_file(source(body), status, reason, **options)

    # Reuse one path so the Scope line also participates in byte comparison.
    identity = source('(def identity x = x)\n(identity 1)\n(identity "s")')
    complete = check_file(identity, 0)
    assert complete.stdout.splitlines()[2] == b"System: hm", complete.stdout
    assert b"identity : forall a. a -> a" in complete.stdout
    assert b"Expressions: 7/7 fully checked (100.0%)" in complete.stdout
    assert check_file(identity, 0, flag="--check=hm").stdout == complete.stdout
    simple = check_file(identity, 1, b"TYPE_CONFLICT", flag="--check=simple")
    assert simple.stdout.splitlines()[2] == b"System: simple", simple.stdout
    assert b"identity : Rat -> Rat" in simple.stdout, simple.stdout
    assert invoke(["--check=unknown", identity], 64).stdout == b""

    # The two explicit checkers agree on the shared System F fragment.
    f = "--check=system-f"
    omega = "--check=system-f-omega"
    occurrence = "--check=occurrence"
    inference = ("--check=simple", "--check=hm", occurrence)
    systems = ("--check=simple", "--check=hm", f, omega, occurrence)
    poly = '(def identity = (type-lambda (a) (lambda ((: x a)) x)))\n'
    both = ('(def use-both (: f (forall (a) (-> a a))) = '
            '(if ((type-apply f Bool) TRUE) ((type-apply f Rat) 1) 0))\n')
    higher = source(poly + both + '(print (use-both identity))')
    explicit = check_file(higher, 0, b"use-both : (-> (forall (a) (-> a a)) Rat)", flag=f)
    assert explicit.stdout.splitlines()[2] == b"System: system-f", explicit.stdout
    extended = check_file(higher, 0, flag=omega)
    assert extended.stdout.replace(b"System: system-f-omega\n", b"System: system-f\n") == explicit.stdout
    assert b"Expressions: 19/19 fully checked" in explicit.stdout, explicit.stdout
    for flag in inference:
        older = check_file(higher, 1, b"Input: erased", flag=flag)
        assert b"Expressions: 11/16 fully checked" in older.stdout, older.stdout
    assert invoke([higher], 0).stdout == b"1"
    for flag in (f, omega):
        check(both + '(def inc (: n Rat) = (add n 1)) (use-both inc)', 1, b"TYPE_CONFLICT", flag=flag)
        check_file(identity, 2, b"MISSING_ANNOTATION", flag=flag)
        check(poly + '((type-apply identity (forall (b) (-> b b))) identity)', 0, flag=flag)
        check('(type-lambda (a) (stdout "unexecuted"))', 0, flag=flag)
        assert invoke([flag, source('(lambda ((: x (-> Rat))) x)')], 65).stdout == b""

    # Exercise the delivered examples at both installation paths.
    guide = (Path(executable).parent.parent / "GETTING_STARTED.md").read_text(encoding="utf-8")
    def guide_section(heading):
        return guide.split("## " + heading + "\n", 1)[1].split("\n## ", 1)[0]

    def write_examples(section, filenames):
        blocks = [x.split("```", 1)[0] for x in section.split("```lisp\n")[1:]]
        assert len(blocks) == len(filenames)
        for name, block in zip(filenames, blocks):
            (work / name).write_text(block, encoding="utf-8")
        return blocks

    def verdicts(section):
        rows = [[cell.strip() for cell in line.strip("|").split("|")]
                for line in section.splitlines() if line.startswith("| ")]
        assert rows[0] == ["Program", *["`" + flag.split("=")[1] + "`" for flag in systems]]
        codes = {"Pass": 0, "Fail": 1, "Partial": 2}
        return [tuple(codes[cell] for cell in row[1:]) for row in rows[2:]]

    # Check the three guarded programs and their edits from this guide.
    guard_files = ["sum.attl", "ratio.attl", "process.attl"]
    guards = guide_section("Occurrence typing")
    total, ratio, process = write_examples(guards, guard_files)
    sum_ok, sum_gap, ratio_ok, ratio_bad, process_ok, process_bad = verdicts(guards)

    def guarded(path, text, statuses, output, evidence):
        (work / path).write_text(text, encoding="utf-8")
        reports = {flag: check_file(path, status, flag=flag).stdout
                   for flag, status in zip(systems, statuses, strict=True)}
        assert check_file(path, statuses[1]).stdout == reports["--check=hm"]
        assert evidence in reports[occurrence], reports[occurrence]
        assert b"\nEvidence:\n" not in reports["--check=hm"]
        result = invoke([path], 0)
        assert (result.stdout, result.stderr) == (output, b""), result

    guarded("sum.attl", total, sum_ok, b"6",
            b"head uses nonempty xs from is-nil false at sum.attl:3:7")
    guarded("sum.attl", total.replace("(head xs)", "(head (tail xs))"), sum_gap,
            b"ERROR(EMPTY-LIST\n  -> head(result)\n  -> add(arg1 expected RAT)"
            b"\n  -> add(arg2 expected RAT)\n  -> add(arg2 expected RAT))",
            b"sum.attl:5:12 [UNREPRESENTED_ERROR_ALTERNATIVE]")
    zero = ratio.replace("(div 6 2)", "(div 6 0)")
    for text, output in ((ratio, b"3"), (zero, b"0")):
        guarded("ratio.attl", text, ratio_ok, output, b"unwrap-ok uses Ok r from is-ok true")
    guarded("ratio.attl", zero.replace("is-ok", "is-err"), ratio_bad,
            b"ERROR(WRONG-RESULT-VARIANT\n  -> unwrap-ok(result))", b"unwrap-ok uses Err r from is-err true")
    guarded("process.attl", process, process_ok, b"103",
            b"process accepts (List a) or Rat and returns Rat for every data type a.")
    guarded("process.attl", process.split("(print", 1)[0] + "(print (process TRUE))\n",
            process_bad, b"ERROR(mult(arg1 expected RAT got BOOL))",
            b"process.attl:6:16 [TYPE_CONFLICT]")
    print("packaged_occurrence=passed")

    # Check each row of the guide's comparison table, then run without a checker.
    def compare(arguments, statuses, output):
        reports = {}
        for flag, status in zip(systems, statuses, strict=True):
            report = check_report(arguments, status, flag=flag).stdout
            assert (b"Input: erased\n" in report) == (flag in inference), report
            reports[flag] = report
        assert check_report(arguments, 0).stdout == reports["--check=hm"]
        run = invoke(arguments, 0)
        assert (run.stdout, run.stderr) == (output, b""), run
        return reports[omega]

    lesson = guide_section("System F and System Fω")
    at_seven, higher_kind, wrong_kind, original, edited = verdicts(lesson)
    files = ["at-seven.attl", "seven.attl", "transform.attl", "client.attl"]
    _, seven, _, client = write_examples(lesson, files)
    assert b"Expressions: 22/22" in compare(["at-seven.attl"], at_seven, b"[7]SOME(7)")
    assert b"Expressions: 6/6" in compare(["seven.attl"], higher_kind, b"7")
    (work / "seven.attl").write_text(seven.replace("seven List", "seven (List Rat)"))
    kind = compare(["seven.attl"], wrong_kind, b"7")
    assert b"seven.attl:3:25 [TYPE_CONFLICT]" in kind, kind
    assert b"Expected kind (-> * *), got *." in kind, kind

    linked = ["--program", "client.attl", "transform.attl"]
    good = compare(linked, original, b"[FALSE]")
    assert b"Expressions: 18/18" in good and b"client.attl:answer : (List Bool)" in good, good
    caller = work / "client.attl"
    caller.write_text(client.replace("(list (is-nil xs))", "(some (is-nil xs))"))
    bad = compare(linked, edited, b"SOME(FALSE)")
    assert b"client.attl:4:45 [TYPE_CONFLICT]" in bad and b"Expressions: 15/19" in bad, bad
    assert b"expects (-> (List Rat) (List Bool))" in bad, bad
    assert b"has type (-> (List Rat) (Option Bool))" in bad, bad
    caller.write_text(client)
    repl = ["--repl", "--no-history"]
    transcript = lesson.split("```text\n", 1)[1].split("```", 1)[0].encode()
    loaded = invoke(repl, 0, input=transcript)
    assert loaded.stdout == b"[FALSE]\n=> [FALSE]\n", loaded
    assert loaded.stderr == b"Loaded program.\nSession reset.\nNo user definitions.\n", loaded
    print("packaged_system_f_omega=passed")

    section = guide_section("Symbols and quotation")
    walker, flat = [source(block.split("\n```", 1)[0])
                    for block in section.split("```lisp\n#lang attalambda\n")[1:]]
    assert invoke([walker], 0).stdout == (
        b'[SYMBOL("add"), SYMBOL("y"), [SYMBOL("mult"), SYMBOL("y"), 2], "x", []]')
    assert invoke([flat], 0).stdout == b'[SYMBOL("y"), SYMBOL("z")]'
    inert = source("(print '(type-apply id Missing))")
    live = source("(print `(,(type-apply (type-lambda (a) 1) Rat) ,@(list 2)))")
    assert invoke([inert], 0).stdout == b'[SYMBOL("type-apply"), SYMBOL("id"), SYMBOL("Missing")]'
    assert invoke([live], 0).stdout == b"[1, 2]"
    collision = source("(def out = '4) (def quote (: n Rat) = (add n 1)) (print out)")
    assert invoke([collision], 0).stdout == b"5"
    invalid = source('(stdout "unreachable") `,@(list 1)')
    assert invoke([invalid], 65).stdout == b""
    for flag in systems:
        check_file(walker, 1, b":8:32 [TYPE_CONFLICT]", flag=flag)
        check_file(flat, 0, flag=flag)
        check_file(collision, 0, flag=flag)
        assert b"Input: erased" not in check_file(inert, 0, flag=flag).stdout
        assert (b"Input: erased" in check_file(live, 0, flag=flag).stdout) == (flag in inference)
        assert invoke([flag, invalid], 65).stdout == b""
    transcript = invoke(["--repl", "--no-history"], 0, input=b"``,x\n`(1 ,@(list 2))\n:quit\n")
    assert transcript.stdout == (
        b'=> [SYMBOL("quasiquote"), [SYMBOL("unquote"), SYMBOL("x")]]\n=> [1, 2]\n')
    assert not transcript.stderr
    print("packaged_lisp_data=passed")

    # Read the actual guide examples, including the shell snapshot transcript.
    macros = guide_section("Hygienic macros")
    worked, binder, guard = [source(block.split("\n```", 1)[0])
                             for block in macros.split("```lisp\n#lang attalambda\n")[1:]]
    shell = macros.split("```text\n", 1)[1].split("```", 1)[0].encode()
    snapshot = invoke(repl, 0, input=shell)
    assert snapshot.stdout == b"=> 5\n=> 5\n=> 6\n" and not snapshot.stderr, snapshot
    retry = shell.removesuffix(b":quit\n") + (
        b'(stdout "skip") (define-syntax bump (syntax-rules () ((_ x x) 1)))\n'
        b'(bump 4)\n:quit\n')
    rejected = invoke(repl, 1, input=retry)
    assert rejected.stdout == snapshot.stdout + b"=> 6\n", rejected
    assert b"duplicate pattern variable" in rejected.stderr, rejected
    loaded = invoke(repl, 0, input=(
        f':load "{worked.name}"\n:load "{binder.name}"\n'
        '(def zero? n = FALSE)\n(let ((tmp 7)) (if-zero 0 tmp 9))\n'
        '(let ((x 20)) (bind-one (x (add x 1)) (add x 2)))\n:names\n:reset\n:names\n:quit\n'
    ).encode())
    assert loaded.stdout == b"723\n=> 7\n=> 23\n", loaded
    assert b"  bind-one\n  client\n  if-zero\n  zero?\n" in loaded.stderr, loaded
    assert loaded.stderr.endswith(b"Session reset.\nNo user definitions.\n"), loaded

    # The two different type-variable scopes have the same erased result.
    wrap = source('(define-syntax wrap (syntax-rules () ((_ body) (type-lambda (a) body))))\n'
                  '(def choose = (type-lambda (a) (wrap (lambda ((: x a)) x))))\n'
                  '(print ((type-apply (type-apply choose Rat) Bool) 7))')
    captured = source('(def choose = (type-lambda (a) (type-lambda (a) (lambda ((: x a)) x))))\n'
                      '(print ((type-apply (type-apply choose Rat) Bool) 7))')
    broken = source('(define-syntax broken\n  (syntax-rules () ((_ x) (if TRUE x (add TRUE 1)))))\n'
                    '(print (broken 7))')
    kept = source('(define-syntax keep (syntax-rules () ((_ x _) x))) (print (keep 7 (add TRUE 1)))')
    for path in (worked, binder, guard, broken, kept, wrap, captured):
        result = invoke([path], 0)
        assert result.stdout == (b"23" if path == binder else b"7") and not result.stderr, result
    for flag in (*systems, "--check"):
        for path in (worked, binder, wrap):
            check_file(path, 0, b"Expansions: 1", flag=flag)
        check_file(captured, 1 if flag in (f, omega) else 0, flag=flag)
        check_file(kept, 0, b"Expressions: 4/4", flag=flag)
        for path, point in ((guard, b":4:21"), (broken, b":3:42")):
            report = check_file(path, 1, point + b" [TYPE_CONFLICT]", flag=flag)
            assert b"rule 1 at " in report.stdout and b":3:19" in report.stdout, report

    # Invalid expansion prevents earlier output in every file mode.
    for code, reason in (
        ("(define-syntax m (syntax-rules () ((_ x) x))) (m)", b"no matching macro rule"),
        ("(define-syntax m (syntax-rules () ((_) (m)))) (m)", b"depth limit (64)"),
        ("(define-syntax tree (syntax-rules () ((_) 7) "
         "((_ x xs ...) (list (tree xs ...) (tree xs ...))))) (tree " + "1 " * 13 + ")",
         b"output limit (65536)"),
        ("(define-syntax m (syntax-rules () " + "((_ 0) 7) " * 512 + ")) (m " + "1 " * 2046 + ")",
         b"work limit (1048576)"),
    ):
        invalid = source('(stdout "skip")\n' + code)
        for flags in ([], *([flag] for flag in systems), ["--check"]):
            failed = invoke([*flags, invalid], 65)
            assert not failed.stdout and reason in failed.stderr, failed
    print("packaged_hygienic_macros=passed")

    # Run the four files from the installed guide together and separately.
    modules = guide_section("Share a macro across files")
    blocks = write_examples(modules, ["numbers.attl", "left.attl", "right.attl", "main.attl"])
    inspect, load = [x.split("```", 1)[0].encode() for x in modules.split("```text\n")[1:]]
    assert invoke(repl, 0, input=inspect).stdout == b'=> [SYMBOL("if-zero"), 0, 7, 9]\n'
    program = ["--program", "main.attl", "left.attl", "right.attl", "numbers.attl"]
    assert invoke(program, 0).stdout == b"[7, 8]"
    default = invoke(["--check", *program], 0)
    assert not default.stderr and b"main (main.attl) -> left, right" in default.stdout
    assert invoke(["--check=hm", *program], 0).stdout == default.stdout
    for flag in ("--check=simple", f, omega, occurrence):
        report = check_report(program, 0, flag=flag)
        assert b"Definitions: 5/5" in report.stdout and b"Expansions: 2" in report.stdout
    for client, name, value in (("left", "first", b"7"), ("right", "second", b"8")):
        entry = source(f"(module use (import ({client} {name})) (export) (print {name}))")
        assert invoke(["--program", entry, client + ".attl", "numbers.attl"], 0).stdout == value
    saved = invoke(repl, 0, input=load)
    assert saved.stdout == b"[7, 8]\n=> [7, 8]\n", saved
    assert saved.stderr == (b"Loaded program.\nUser definitions:\n  answers\n"
                            b"Session reset.\nNo user definitions.\n"), saved
    missing = invoke(["--program", "main.attl"], 65)
    assert not missing.stdout and b"missing module" in missing.stderr
    (work / "numbers.attl").write_text(blocks[0].replace("(eq n 0)", "(eq n TRUE)"))
    for flag in ("--check", *systems):
        conflict = check_report(program, 1, flag=flag)
        assert b"numbers.attl:" in conflict.stdout and b"[TYPE_CONFLICT]" in conflict.stdout
    print("packaged_modules=passed")

    # Reconstruct both programs from this installation's guide alone.
    practical = guide_section("Explore a lambda calculus")
    write_examples(practical, ["lambda-terms.attl", "lambda-interpreter.attl", "lambda-demo.attl",
                               "lambda-line.attl", "lambda-check.attl"])
    answers, lines, replies, transcript, results = [
        x.split("```", 1)[0].encode() for x in practical.split("```text\n")[1:]]
    demo = ["--program", "lambda-demo.attl", "lambda-interpreter.attl", "lambda-terms.attl"]
    utility = ["--program", "lambda-check.attl", "lambda-line.attl", "lambda-terms.attl"]
    for args, data, expected, statuses in [
            (demo, b"", answers, (1, 1, 1, 1, 1)),
            (utility, lines, replies, (1, 1, 2, 2, 1))]:
        run = invoke(args, 0, input=data)
        assert (run.stdout, run.stderr) == (expected, b""), run
        with tempfile.TemporaryFile(dir=work) as pending:
            pending.write(lines)
            pending.seek(0)
            reports = {flag: check_report(args, status, flag=flag, stdin=pending).stdout
                       for flag, status in zip(systems, statuses, strict=True)}
            assert check_report(args, 1, stdin=pending).stdout == reports["--check=hm"]
            assert pending.tell() == 0
    session = invoke(repl, 0, input=transcript)
    assert session.stdout == results, session
    assert session.stderr == b"Loaded program.\nUser definitions:\n  run-term\n", session
    print("packaged_practical_lisp=passed")

    # Recursion selects both list-case branches. Only ordinary execution prints.
    summation = source('(rec sum xs = (list-case xs (lambda (h t) (add h (sum t))) 0))\n'
                       '(print (sum (list 1 2 3)))')
    for flag in inference:
        check_file(summation, 0, b"sum : List(Rat) -> Rat", flag=flag)
    rendered = invoke([summation], 0)
    assert (rendered.stdout, rendered.stderr) == (b"6", b""), rendered

    conflict = check('(add 1 "bad")', 1, b"TYPE_CONFLICT")
    assert b"Expressions: 3/4 fully checked (75.0%)" in conflict.stdout
    assert b"add argument 2 expects Rat" in conflict.stdout
    partial = check('(def extract = unwrap-ok)', 2, b"UNREPRESENTED_ERROR_ALTERNATIVE")
    assert b"extract :" not in partial.stdout
    check('(lambda (x) (x x))', 2, b"RECURSIVE_TYPE_REQUIRED")
    check('(add (head NIL) "bad")', 1, b"UNREPRESENTED_ERROR_ALTERNATIVE")
    check('(rec bad n = (if (is-zero n) (head NIL) (bad TRUE)))', 1, b"TYPE_CONFLICT")
    check('(map head (list 1))', 1, b"TYPE_CONFLICT")
    check('(filter head (list NIL))', 2, b"UNREPRESENTED_ERROR_ALTERNATIVE")
    check('(#%app . (add (#%datum . 1) 2))', 0)
    check('(#%app add 1 "bad")', 1, b"TYPE_CONFLICT")
    check('(rec loop = loop) loop', 0)
    check('(div 1 0)', 0)
    empty = check('', 0)
    assert b"0/0 fully checked (n/a)" in empty.stdout and b"pass is vacuous" in empty.stdout
    for body in ('(stdout "PROGRAM-MUST-NOT-RUN") missing', '(stdout "PROGRAM-MUST-NOT-RUN") (',
                 '(def x = (def y = 1))', '(lambda (x) (def y = 1))'):
        result = invoke(["--check", source(body)], 65)
        assert result.stdout == b"" and b"PROGRAM-MUST-NOT-RUN" not in result.stderr
    for arguments in (["--check"], ["--check", "--check"], ["--check", "one.attl", "two.attl"]):
        assert invoke(arguments, 64).stdout == b""
    for name in ("absent.attl", "service.env.attl"):
        # Dotenv-spelled paths are never created or opened.
        assert invoke(["--check", work / name], 66).stdout == b""

    marker = work / "program-write.bin"
    answers = work / "answers.txt"
    answers.write_bytes(b"answer must remain unread\n")
    body = ('(stdout "PROGRAM-MUST-NOT-RUN") (read-line UNIT) '
            f'(write-file {json.dumps(str(marker))} (string-to-bytes "changed"))')
    with answers.open("rb", buffering=0) as input_stream:
        result = check(body, 0, stdin=input_stream)
        assert input_stream.tell() == 0
    assert b"PROGRAM-MUST-NOT-RUN" not in result.stdout and not marker.exists()
    # A demanded read would block on this synthetic FIFO: no writer exists.
    data_fifo = work / "program-data.fifo"
    os.mkfifo(data_fifo)
    check(f'(read-file {json.dumps(str(data_fifo))})', 0)
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        listener.listen(2)
        address = listener.getsockname()
        with socket.create_connection(address) as positive:
            accepted, _ = listener.accept()
            accepted.close()
        check(f'(tcp-connect "127.0.0.1" {address[1]})', 2)
        listener.settimeout(0.1)
        try:
            connection, _ = listener.accept()
        except TimeoutError:
            pass
        else:
            connection.close()
            raise AssertionError("checking opened a program connection")
    check('(exit 0)', 2)
    assert not profile.exists(), "checking created personal/history state"

    # The delivered executable must classify an actual failing output device.
    with open("/dev/full", "wb", buffering=0) as failed_output:
        result = subprocess.run([executable, "--check", str(source('1'))], cwd=work,
                                env=environment, stdout=failed_output, stderr=subprocess.PIPE, timeout=45)
    assert result.returncode == 70, (result.returncode, result.stderr)
    assert b"report-delivery failure" in result.stderr

    # A known-small pipe and a large inferred name hold report delivery open.
    # The first byte is readiness evidence after analysis, not a timing guess.
    large = source('(def ' + 'x' * 65536 + ' = 1)')
    process = subprocess.Popen([executable, "--check", str(large)], cwd=work, env=environment,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE, pipesize=4096)
    try:
        assert select.select([process.stdout], [], [], 45)[0], "report did not begin"
        first = os.read(process.stdout.fileno(), 1)
        assert first == b"S", first
        process.send_signal(signal.SIGINT)
        rest, diagnostic = process.communicate(timeout=15)
        assert process.returncode == 130, (process.returncode, diagnostic)
        assert (first + rest).count(b"Static type check:") <= 1
        assert b"static checking interrupted" in diagnostic
    finally:
        if process.poll() is None:
            process.kill()
            process.communicate()
    print("packaged_static_checking=passed")
STATIC_CHECK_ACCEPTANCE
  }
  check_static_typing

  # These classes exercise only the absolute executable and temporary fixtures.
  # Source-only probe classes are deliberately excluded from this consumer.
  # Their UTF-8 terminal input needs a matching native console locale; retain C
  # for the surrounding archive inventory and byte comparisons.
  LC_ALL=C.UTF-8 ATTALAMBDA_TEST_EXECUTABLE="$attalambda" \
    timeout --kill-after=5s 600s python3 -I -B /transfer/interactive_pty.py -v CLIProbe TranscriptProbe

  mkdir -p -- "$second_parent"
  mv -- "$first_root" "$second_root"
  attalambda="$second_root/bin/attalambda"
  local relocated_startup_begin
  local relocated_startup_end
  local relocated_startup_milliseconds
  relocated_startup_begin="$(date +%s%N)"
  "$attalambda" --version >"$stdout_file" 2>"$stderr_file"
  relocated_startup_end="$(date +%s%N)"
  relocated_startup_milliseconds=$(( (relocated_startup_end - relocated_startup_begin + 999999) / 1000000 ))
  check_captured_output "AttaLambda $product_version"$'\n' "relocated version"
  "$attalambda" "$generated_source" >"$stdout_file" 2>"$stderr_file"
  check_captured_output $'Generated after packaging.\n' "relocated source"

  check_interactive_and_input
  check_static_typing
  LC_ALL=C.UTF-8 ATTALAMBDA_TEST_EXECUTABLE="$attalambda" \
    timeout --kill-after=5s 600s python3 -I -B /transfer/interactive_pty.py -v CLIProbe TranscriptProbe

  printf 'consumer_image=%s\n' "$consumer_image"
  printf 'consumer_racket_command=absent\n'
  printf 'consumer_raco_command=absent\n'
  printf 'terminal_harness_sha256=%s\n' "$(sha256sum /transfer/interactive_pty.py | awk '{print $1}')"
  printf 'terminal_classes=CLIProbe TranscriptProbe\n'
  printf 'terminal_locale=C.UTF-8\n'
  printf 'consumer_python_version=%s\n' "$(python3 --version)"
  dpkg-query -W -f='consumer_package=${Package} ${Version}\n' python3 python3-minimal libpython3-stdlib
  printf 'consumer_network=none-with-loopback-only\n'
  printf 'archive_sha256=%s\n' "${expected_checksum_line%% *}"
  printf 'compressed_bytes=%s\n' "$(stat -c '%s' "$archive_path")"
  printf 'unpacked_regular_file_bytes=%s\n' "$unpacked_regular_file_bytes"
  printf 'artifact_files=%s\n' "$artifact_file_count"
  printf 'runtime_files=%s\n' "$runtime_file_count"
  printf 'guide_workflow=passed\n'
  printf 'relocation=passed\n'
  printf 'interactive_terminal_acceptance=passed-at-both-paths\n'
  printf 'runtime_input_and_snapshot_transcript=passed-at-both-paths\n'
  printf 'static_checking_acceptance=passed-at-both-paths\n'
  printf 'first_startup_milliseconds=%s\n' "$first_startup_milliseconds"
  printf 'relocated_startup_milliseconds=%s\n' "$relocated_startup_milliseconds"
  printf 'consumer_acceptance=passed\n'
}

if [[ "${1:-}" == "--inside-consumer" ]]; then
  shift
  run_inside_consumer "$@"
  exit 0
fi

if [[ "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi
[[ "$#" -eq 1 ]] || {
  usage >&2
  exit 2
}

for command_name in chmod docker install mktemp realpath sha256sum stat; do
  command -v "$command_name" >/dev/null 2>&1 || die "required command is unavailable: $command_name"
done

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
output_directory="$(realpath -- "$1")"
version_file="$project_root/VERSION"
[[ -f "$version_file" && ! -L "$version_file" ]] || die "VERSION is unavailable or symlinked"
product_version="$(<"$version_file")"
artifact_root_name="attalambda-$product_version-linux-x86_64"
archive_name="$artifact_root_name.tar.gz"
archive_path="$output_directory/$archive_name"
checksum_path="$output_directory/SHA256SUMS"
[[ -f "$archive_path" && ! -L "$archive_path" ]] || die "archive is unavailable: $archive_path"
[[ -f "$checksum_path" && ! -L "$checksum_path" ]] || die "checksum manifest is unavailable: $checksum_path"
[[ "$(stat -c '%a' "$archive_path")" == "644" ]] || die "archive mode must be 0644"
[[ "$(stat -c '%a' "$checksum_path")" == "644" ]] || die "checksum manifest mode must be 0644"

expected_checksum_line="$(<"$checksum_path")"
[[ "$expected_checksum_line" =~ ^[0-9a-f]{64}[[:space:]][[:space:]]${archive_name//./\.}$ ]] ||
  die "SHA256SUMS must contain exactly the versioned Linux archive"
(cd "$output_directory" && sha256sum -c SHA256SUMS >/dev/null)

consumer_transfer_root="$(mktemp -d /tmp/attalambda-linux-transfer-XXXXXX)"
cleanup_host() {
  if [[ -n "${consumer_transfer_root:-}" &&
        "$consumer_transfer_root" == /tmp/attalambda-linux-transfer-* &&
        -d "$consumer_transfer_root" ]]; then
    rm -rf -- "$consumer_transfer_root"
  fi
}
trap cleanup_host EXIT

chmod 0755 -- "$consumer_transfer_root"
install -m 0644 -- "$archive_path" "$consumer_transfer_root/$archive_name"
install -m 0644 -- "$checksum_path" "$consumer_transfer_root/SHA256SUMS"
install -m 0555 -- "${BASH_SOURCE[0]}" "$consumer_transfer_root/consumer.sh"
install -m 0444 -- "$project_root/tests/interactive_pty.py" "$consumer_transfer_root/interactive_pty.py"

# Build with an empty context: no checkout contents enter the consumer image.
# Network access belongs only to this test-dependency preparation step.
docker build --platform linux/amd64 \
  --build-arg "BASE_IMAGE=$consumer_image" \
  --iidfile "$consumer_transfer_root/consumer-image-id" \
  - < "$project_root/tooling/linux-consumer.Dockerfile"
prepared_consumer_image="$(<"$consumer_transfer_root/consumer-image-id")"
[[ "$prepared_consumer_image" =~ ^sha256:[0-9a-f]{64}$ ]] || die "consumer image ID is invalid"
printf 'prepared_consumer_image=%s\n' "$prepared_consumer_image"

docker run \
  --rm \
  --pull=missing \
  --platform linux/amd64 \
  --network none \
  --read-only \
  --tmpfs /tmp:rw,exec,nosuid,nodev,mode=1777 \
  --user 65534:65534 \
  --cap-drop ALL \
  --security-opt no-new-privileges:true \
  --pids-limit 256 \
  --memory 2g \
  --mount "type=bind,src=$consumer_transfer_root,dst=/transfer,readonly" \
  --entrypoint /bin/bash \
  "$prepared_consumer_image" \
  /transfer/consumer.sh \
  --inside-consumer \
  "$archive_name" \
  "$artifact_root_name" \
  "$product_version"
