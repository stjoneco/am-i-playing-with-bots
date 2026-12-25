#!/usr/bin/env python3
"""
Lua 5.1 Test Runner for Am I Playing With Bots?
Explicitly binds lupa.lua51 (NEVER Lua 5.4) and asserts _VERSION == "Lua 5.1".
"""

import glob
import os
import sys

try:
    from lupa import lua51
except ImportError as exc:
    sys.stderr.write(
        "ERROR: Python package 'lupa' (with lupa.lua51) is required to run Lua 5.1 tests.\n"
        f"Details: {exc}\n"
    )
    sys.exit(2)


ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON_DIR = os.path.join(ROOT_DIR, "AmIPlayingWithBots")
TOC_PATH = os.path.join(ADDON_DIR, "AmIPlayingWithBots.toc")


def parse_toc_files(toc_path):
    files = []
    with open(toc_path, "r", encoding="utf-8") as fh:
        for raw in fh:
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            rel = line.replace("\\", os.sep)
            files.append(os.path.join(ADDON_DIR, rel))
    return files


def create_lua51_runtime():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    # Hard assertion: refuse to run under anything other than Lua 5.1
    lua.execute('assert(_VERSION == "Lua 5.1", "Expected Lua 5.1, got " .. tostring(_VERSION))')
    # Emulate WoW 5.4.8 32-bit client strict signed-int32 check in string.format (%d/%i/%u/%x/%X/%o)
    lua.execute(
        """
        do
            local orig_format = string.format
            local function wow548_format(fmt, ...)
                if type(fmt) == "string" then
                    local args = { ... }
                    local argIdx = 0
                    local i = 1
                    local len = #fmt
                    while i <= len do
                        local ch = fmt:sub(i, i)
                        if ch == "%" then
                            local nextCh = fmt:sub(i + 1, i + 1)
                            if nextCh == "%" then
                                i = i + 2
                            else
                                local _, specEnd, spec = fmt:find("^%%[-+ #0]*%d*%.?%d*([cdiouxXeEfgGqs])", i)
                                if spec then
                                    argIdx = argIdx + 1
                                    if spec == "d" or spec == "i" or spec == "u" or spec == "x" or spec == "X" or spec == "o" then
                                        local v = tonumber(args[argIdx])
                                        if v and (v > 2147483647 or v < -2147483648) then
                                            error("integer overflow attempting to store " .. tostring(v), 2)
                                        end
                                    end
                                    i = specEnd + 1
                                else
                                    i = i + 1
                                end
                            end
                        else
                            i = i + 1
                        end
                    end
                end
                return orig_format(fmt, ...)
            end
            string.format = wow548_format
        end
        """
    )
    return lua


def run_test_file(test_path, toc_files):
    lua = create_lua51_runtime()

    # Expose helpers for loading the addon in exact .toc order into a fresh namespace
    def load_addon_into_env(mock_global=None):
        ns = lua.table()
        for path in toc_files:
            with open(path, "r", encoding="utf-8") as fh:
                code = fh.read()
            chunk_name = "@" + os.path.relpath(path, ROOT_DIR).replace("\\", "/")
            fn = lua.eval(
                "function(code, name) local f, err = loadstring(code, name); "
                "assert(f, 'Lua 5.1 syntax error in ' .. name .. ': ' .. tostring(err)); return f end"
            )(code, chunk_name)
            fn("AmIPlayingWithBots", ns)
        return ns

    def load_lua_file(rel_path):
        full_path = os.path.join(ROOT_DIR, rel_path.replace("/", os.sep))
        with open(full_path, "r", encoding="utf-8") as fh:
            code = fh.read()
        chunk_name = "@" + rel_path
        fn = lua.eval(
            "function(code, name) local f, err = loadstring(code, name); "
            "assert(f, 'Lua 5.1 syntax error in ' .. name .. ': ' .. tostring(err)); return f end"
        )(code, chunk_name)
        return fn()

    g = lua.globals()
    g.AIPWB_LOAD_ADDON = load_addon_into_env
    g.AIPWB_LOAD_FILE = load_lua_file

    with open(test_path, "r", encoding="utf-8") as fh:
        test_code = fh.read()

    rel_test = os.path.relpath(test_path, ROOT_DIR).replace("\\", "/")
    runner = lua.eval(
        "function(code, name) local f, err = loadstring(code, name); "
        "assert(f, 'Syntax error in ' .. name .. ': ' .. tostring(err)); return f() end"
    )
    results = runner(test_code, "@" + rel_test)
    return int(results["passed"]), int(results["failed"]), list(results["errors"].values()) if results["errors"] else []


def main():
    toc_files = parse_toc_files(TOC_PATH)
    if not toc_files:
        sys.stderr.write("ERROR: No Lua files found in AmIPlayingWithBots.toc\n")
        sys.exit(1)

    # First verify every addon file compiles cleanly under Lua 5.1
    lua_check = create_lua51_runtime()
    version = lua_check.eval("_VERSION")
    print(f"Runtime verified: {version}")
    for path in toc_files:
        with open(path, "r", encoding="utf-8") as fh:
            code = fh.read()
        rel = os.path.relpath(path, ROOT_DIR).replace("\\", "/")
        lua_check.eval(
            "function(code, name) local f, err = loadstring(code, name); "
            "assert(f, 'Lua 5.1 compile error in ' .. name .. ': ' .. tostring(err)) end"
        )(code, "@" + rel)
    print(f"Lua 5.1 syntax check passed for {len(toc_files)} addon files.")

    test_files = sorted(
        glob.glob(os.path.join(ROOT_DIR, "tests", "unit", "test_*.lua"))
        + glob.glob(os.path.join(ROOT_DIR, "tests", "integration", "test_*.lua"))
    )

    total_passed = 0
    total_failed = 0
    for tf in test_files:
        rel = os.path.relpath(tf, ROOT_DIR).replace("\\", "/")
        passed, failed, errors = run_test_file(tf, toc_files)
        total_passed += passed
        total_failed += failed
        status = "PASS" if failed == 0 else "FAIL"
        print(f"[{status}] {rel}: {passed} passed, {failed} failed")
        for err in errors:
            print(f"   FAIL: {err}")

    print(f"\nTotal: {total_passed} passed, {total_failed} failed across {len(test_files)} suites.")
    print("Note: Passing mocked tests outside WoW does NOT prove in-game 5.4.8 compatibility.")
    sys.exit(0 if total_failed == 0 else 1)


if __name__ == "__main__":
    main()
