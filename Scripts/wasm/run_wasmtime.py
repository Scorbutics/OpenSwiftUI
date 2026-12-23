"""Runs a wasm32-wasi command module with wasmtime through its Python bindings (`pip install
wasmtime`), as `wasmtime run --dir / <absolute module path> args` with the environment passed on:
argv[0] absolute (Foundation's Bundle.main traps on WASI with a relative one), / preopened.

Usage: python3 Scripts/wasm/run_wasmtime.py <module.wasm> [arguments...]
"""
import os
import sys

from wasmtime import Engine, Linker, Module, Store, WasiConfig, ExitTrap

path = os.path.abspath(sys.argv[1])
config = WasiConfig()
config.argv = [path] + sys.argv[2:]
config.env = list(os.environ.items())
config.inherit_stdout()
config.inherit_stderr()
config.preopen_dir("/", "/")

engine = Engine()
store = Store(engine)
store.set_wasi(config)
linker = Linker(engine)
linker.define_wasi()
module = Module.from_file(engine, path)
instance = linker.instantiate(store, module)
try:
    instance.exports(store)["_start"](store)
    code = 0
except ExitTrap as trap:
    code = trap.code
sys.exit(code)
