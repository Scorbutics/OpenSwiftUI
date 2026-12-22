// Runs a wasm32-wasi command module with Node's WASI (Node 24 or later; Node 22 crashes on large
// modules), giving it the whole file system and the environment, as `wasmtime run --dir / --env`.
//
// Usage: node Scripts/wasm/run_wasi.mjs <module.wasm> [arguments...]
//
// argv[0] is the module's absolute path: Foundation's Bundle.main traps on WASI with a relative one.
import { WASI } from 'node:wasi';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const [file, ...args] = process.argv.slice(2);
const path = resolve(file);
const wasi = new WASI({
    version: 'preview1',
    args: [path, ...args],
    env: process.env,
    preopens: { '/': '/' },
    returnOnExit: true,
});
const module = await WebAssembly.compile(readFileSync(path));
const instance = await WebAssembly.instantiate(module, wasi.getImportObject());
process.exitCode = wasi.start(instance);
