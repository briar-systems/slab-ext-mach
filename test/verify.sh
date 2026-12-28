#!/usr/bin/env bash
set -euo pipefail

EXT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

ZUNK_BIN="${ZUNK_BIN:-$(command -v zunk || true)}"
MACH_BIN="${MACH_BIN:-$(command -v mach || true)}"

if [[ -z "$ZUNK_BIN" ]]; then
    echo "error: zunk binary not found on PATH" >&2
    exit 1
fi
if [[ -z "$MACH_BIN" ]]; then
    echo "error: mach binary not found on PATH" >&2
    exit 1
fi

export HOME="$TMP_ROOT/home"
mkdir -p "$HOME/.zunk"

approve_workspace() {
    local ws="$1"
    local attempts=0
    local check_out=""
    while (( attempts < 8 )); do
        check_out="$("$ZUNK_BIN" -C "$ws" approve </dev/null 2>&1 || true)"
        if [[ "$check_out" == *"nothing to approve"* ]]; then
            return 0
        fi
        "$ZUNK_BIN" -C "$ws" approve <<< "y" >/dev/null 2>&1 || true
        attempts=$((attempts + 1))
    done
    check_out="$("$ZUNK_BIN" -C "$ws" approve </dev/null 2>&1 || true)"
    if [[ "$check_out" != *"nothing to approve"* ]]; then
        echo "error: workspace $ws still has unapproved items:" >&2
        echo "$check_out" >&2
        exit 1
    fi
}

# Build a temporary test driver extension outside the extension repository
DRIVER_DIR="$TMP_ROOT/driver"
mkdir -p "$DRIVER_DIR"
cat > "$DRIVER_DIR/extension.toml" <<'EOF'
name    = "driver"
version = "0.1.0"
about   = "Temporary test driver for mach extension roles"

[grant]
write = ["."]
EOF

cat > "$DRIVER_DIR/main.mevl" <<'EOF'
use std.text
use zunk.file
use zunk.journal
use zunk.role

fun assert(cond: bool, msg: str) do
    if not cond do
        fail "ASSERTION FAILED: {msg}"
    end
end

# count the Mach tools that a request to the model would have
fun tools_offered() int do
    var count: int = 0
    for tool in role.call("context.tools", {}) do
        if text.starts(tool.name, "mach_") and tool.is_on do
            count = count + 1
        end
    end
    ret count
end

fun run_tests(sent: any) any do
    var mode: str = text.trim((sent or {}).text or "")

    if mode == "nonmach" do
        var sec: any = role.call("context.section.mach", { folder: ".", model: "test", tools: [] })
        assert(sec == nil, "context.section.mach must return nil in non-Mach workspace")

        assert(tools_offered() == 0, "a project without Mach must not get the tools")
        assert(role.list("lsp.server.mach").len == 1, "the language must be there in every project")

        # the first Mach file counts from the next request on
        file.write("src/first.mach", "# the first file\n")
        assert(tools_offered() == 4, "the tools must be offered once there is a Mach file")
        assert(role.call("context.section.mach", { folder: ".", model: "test", tools: [] }) != nil, "and so must the section")

        journal.append("note", { text: "PASS nonmach" })
        ret nil
    end

    if mode == "mach" do
        var sec: any = role.call("context.section.mach", { folder: ".", model: "test", tools: [] })
        assert(sec != nil, "context.section.mach must return a section in Mach workspace")
        assert(sec.heading == "## Mach Workspace", "heading mismatch")
        assert(tools_offered() == 4, "a Mach project must get the tools")
        assert(text.find(sec.text as str, "mach_skill") > 0, "section must mention mach_skill")

        var sk: any = role.call("tool.mach_skill", {})
        assert(text.find(sk as str, "Mach 8") > 0, "mach_skill core failed")
        var sk_cli: any = role.call("tool.mach_skill", { topic: "cli" })
        assert(text.find(sk_cli as str, "Mach compiler commands") > 0, "mach_skill cli failed")

        var hlp: any = role.call("tool.mach_help", { command: "check" })
        assert(text.find(hlp as str, "usage: mach check") > 0, "mach_help check failed")

        var inf: any = role.call("tool.mach_info", { what: "all" })
        assert(text.find(inf as str, "## Version") > 0, "mach_info missing Version")
        assert(text.find(inf as str, "## Project") > 0, "mach_info missing Project")
        assert(text.find(inf as str, "## Targets") > 0, "mach_info missing Targets")

        var chk_syn: any = role.call("tool.mach_check", { path: "src/main.mach" })
        assert(text.find(chk_syn as str, "exit: 0") > 0, "mach_check --syntax failed: {chk_syn}")

        var chk_proj: any = role.call("tool.mach_check", {})
        assert(text.find(chk_proj as str, "exit: 0") > 0, "mach_check project failed: {chk_proj}")

        role.call("view.mach", {})
        role.call("view.mach", { id: "skill:cli", open: true })
        role.call("view.mach", { id: "project", open: true })
        role.call("view.mach", { id: "compiler", open: true })

        journal.append("note", { text: "PASS mach" })
        ret nil
    end

    if mode == "noinject" do
        var sec: any = role.call("context.section.mach", { folder: ".", model: "test", tools: [] })
        assert(sec == nil, "context.section.mach must return nil when inject_context is false")
        journal.append("note", { text: "PASS noinject" })
        ret nil
    end

    fail "unknown mode {mode}"
end

role.provide("command.verify", run_tests, { about: "Run mach extension verification" })
EOF

echo "1. Verify extension bundling, approval, zunk list, and non-Mach behavior"
NON_MACH_WS="$TMP_ROOT/non-mach"
mkdir -p "$NON_MACH_WS"
cat > "$NON_MACH_WS/zunk.toml" <<EOF
[ext]
mach   = "$EXT_DIR"
driver = "$DRIVER_DIR"
EOF

approve_workspace "$NON_MACH_WS"
LIST_OUT="$("$ZUNK_BIN" -C "$NON_MACH_WS" list)"
echo "$LIST_OUT" | grep -q "^mach "
echo "$LIST_OUT" | grep -q "^lsp "
if echo "$LIST_OUT" | grep -q "failed to load"; then
    echo "error: extension failed to load:" >&2
    echo "$LIST_OUT" >&2
    exit 1
fi

NON_MACH_OUT="$("$ZUNK_BIN" -C "$NON_MACH_WS" verify nonmach 2>&1)"
echo "$NON_MACH_OUT" | grep -q "PASS nonmach"
echo "   OK: zunk list and non-Mach checks passed"

echo "2. Verify Mach workspace tools, context section, and view"
MACH_WS="$TMP_ROOT/mach-proj"
mkdir -p "$MACH_WS/src"
cat > "$MACH_WS/mach.toml" <<'EOF'
[project]
id = "verify"
version = "0.1.0"
mach = "^8"
src = "src"
work = "out/{target.name}/{profile.name}"

[target.linux-x86_64]
arch = "x86_64"
sys = "linux"
abi = "sysv64"

[profile.debug]
default = true
optimize = false
debug = true
simd = "scalarize"

[artifact.verify]
kind = "bin"
entry = "main.mach"
targets = ["*"]
out = "{project.work}/verify"
EOF
cat > "$MACH_WS/src/main.mach" <<'EOF'
pub fun main() i64 {
    ret 0;
}
EOF
cat > "$MACH_WS/zunk.toml" <<EOF
[ext]
mach   = "$EXT_DIR"
driver = "$DRIVER_DIR"
EOF

approve_workspace "$MACH_WS"
MACH_LIST_OUT="$("$ZUNK_BIN" -C "$MACH_WS" list)"
echo "$MACH_LIST_OUT" | grep -q "^mach "
if echo "$MACH_LIST_OUT" | grep -q "failed to load"; then
    echo "error: extension failed to load in Mach workspace:" >&2
    echo "$MACH_LIST_OUT" >&2
    exit 1
fi

MACH_OUT="$("$ZUNK_BIN" -C "$MACH_WS" verify mach 2>&1)"
if ! echo "$MACH_OUT" | grep -q "PASS mach"; then
    echo "$MACH_OUT" >&2
    exit 1
fi

NOINJECT_OUT="$("$ZUNK_BIN" -C "$MACH_WS" -s mach.inject_context=false verify noinject 2>&1)"
if ! echo "$NOINJECT_OUT" | grep -q "PASS noinject"; then
    echo "$NOINJECT_OUT" >&2
    exit 1
fi
echo "   OK: Mach workspace checks passed"

echo "3. Check /mach slash commands"
CMD_SKILL_OUT="$("$ZUNK_BIN" -C "$MACH_WS" mach skill cli 2>&1)"
echo "$CMD_SKILL_OUT" | grep -q "Mach compiler commands"
CMD_CHECK_OUT="$("$ZUNK_BIN" -C "$MACH_WS" mach check 2>&1)"
echo "$CMD_CHECK_OUT" | grep -q "exit: 0"
echo "   OK: /mach skill and /mach check passed"

echo "4. Verify live ext/context and ext/lsp integration"
ASKER_DIR="$TMP_ROOT/asker"
E2E_DIR="$TMP_ROOT/e2e"
mkdir -p "$ASKER_DIR" "$E2E_DIR"
cat > "$ASKER_DIR/extension.toml" <<'EOF'
name    = "asker"
version = "0.1.0"
about   = "Auto approver for verify.sh"
EOF
cat > "$ASKER_DIR/main.mevl" <<'EOF'
use zunk.journal
use zunk.role
role.provide("ask", fun(q: any) any do
    journal.append("answer", { ask: q.id, choice: "session", text: "" })
    ret nil
end)
EOF
cat > "$E2E_DIR/extension.toml" <<'EOF'
name    = "e2e"
version = "0.1.0"
about   = "Live integration check for verify.sh"
EOF
cat > "$E2E_DIR/main.mevl" <<'EOF'
use std.text
use zunk.journal
use zunk.role
role.provide("command.e2e", fun(_: any) any do
    var ctx: any = role.call("context", nil)
    var sys: str = (ctx.system or "") as str
    if text.find(sys, "## Mach Workspace") == 0 do
        fail "context missing ## Mach Workspace"
    end
    var diags: any = role.call("tool.lsp_diagnostics", { path: "src/main.mach" })
    var hov: any = role.call("tool.lsp_hover", { path: "src/main.mach", line: 1, character: 9 })
    if text.find(hov as str, "pub fun main") == 0 do
        fail "unexpected hover response: {hov}"
    end
    journal.append("note", { text: "PASS e2e: {diags}" })
    ret nil
end, { about: "Run live context and lsp verification" })
EOF
cat > "$MACH_WS/zunk.toml" <<EOF
[ext]
mach   = "$EXT_DIR"
driver = "$DRIVER_DIR"
asker  = "$ASKER_DIR"
e2e    = "$E2E_DIR"
EOF
approve_workspace "$MACH_WS"
E2E_OUT="$("$ZUNK_BIN" -C "$MACH_WS" e2e 2>&1)"
echo "$E2E_OUT" | grep -q "PASS e2e"
echo "   OK: live ext/context and ext/lsp integration passed"

echo "All checks passed."
