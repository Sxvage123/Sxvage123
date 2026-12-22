//! Compiles every .luau file in src/ with the real Luau compiler, then runs tests/harness against src/.
//!
//!     cargo run --manifest-path tests/runner/Cargo.toml -- [--check-only] [--filter TEXT] [--seed N] [--fuzz SECONDS]
//!
//! Compiling catches syntax errors only. Type errors show up in Studio's script analysis.

use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::{env, fs, io};

use mlua::{Function, Lua, LuaOptions, StdLib, Table};

struct Args {
    check_only: bool,
    filter: String,
    seed: f64,
    fuzz: f64,
}

fn parse_args() -> Result<Args, String> {
    let mut args = Args { check_only: false, filter: String::new(), seed: 1.0, fuzz: 300.0 };
    let mut rest = env::args().skip(1);
    while let Some(flag) = rest.next() {
        if flag == "--check-only" {
            args.check_only = true;
            continue;
        }
        let value = rest.next().ok_or(format!("{flag} needs a value, or is unknown"))?;
        let number = || value.parse::<f64>().map_err(|e| format!("{flag}: {e}"));
        match flag.as_str() {
            "--filter" => args.filter = value,
            "--seed" => args.seed = number()?,
            "--fuzz" => args.fuzz = number()?,
            _ => return Err(format!("unknown option {flag}")),
        }
    }
    Ok(args)
}

/// Every .luau file below `dir` as (path relative to `dir` with forward slashes, source), sorted.
fn read_sources(dir: &Path) -> io::Result<Vec<(String, String)>> {
    let mut pending: Vec<PathBuf> = vec![dir.to_path_buf()];
    let mut found = Vec::new();
    while let Some(folder) = pending.pop() {
        for entry in fs::read_dir(folder)? {
            let path = entry?.path();
            if path.is_dir() {
                pending.push(path);
            } else if path.extension().is_some_and(|e| e == "luau") {
                let relative = path.strip_prefix(dir).expect("found below dir");
                let key = relative.to_string_lossy().replace('\\', "/");
                found.push((key, fs::read_to_string(&path)?));
            }
        }
    }
    found.sort();
    Ok(found)
}

fn run() -> Result<bool, Box<dyn std::error::Error>> {
    let args = parse_args()?;
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
    let sources = read_sources(&root.join("src"))?;
    let harness = read_sources(&root.join("tests/harness"))?;

    // mlua normally swaps pcall for its own version, which cannot yield. The game yields inside pcall
    // (DataStore calls), as Roblox allows, so keep Luau's. The harness wants the debug library too.
    let options = LuaOptions::new().catch_rust_panics(false);
    let lua = unsafe { Lua::unsafe_new_with(StdLib::ALL, options) };

    let mut bad = 0;
    for (path, source) in sources.iter().chain(&harness) {
        if let Err(error) = lua.load(source.as_str()).set_name(format!("={path}")).into_function() {
            bad += 1;
            println!("SYNTAX {error}");
        }
    }
    println!("compiled {} files from src/ and {} from tests/harness/, {bad} bad", sources.len(), harness.len());
    if bad > 0 || args.check_only {
        return Ok(bad == 0);
    }

    let host = lua.create_table()?;
    let files = lua.create_table()?;
    for (path, source) in &sources {
        files.set(path.as_str(), source.as_str())?;
    }
    let modules = lua.create_table()?;
    for (path, source) in &harness {
        modules.set(path.trim_end_matches(".luau"), source.as_str())?;
    }
    host.set("files", files)?;
    host.set("harness", modules)?;
    host.set("filter", args.filter)?;
    host.set("seed", args.seed)?;
    host.set("fuzz", args.fuzz)?;
    host.set(
        "compile",
        lua.create_function(|lua, (source, name, env): (String, String, Table)| {
            lua.load(source).set_name(name).set_environment(env).into_function()
        })?,
    )?;
    host.set(
        "print",
        lua.create_function(|_, text: String| {
            println!("{text}");
            Ok(())
        })?,
    )?;

    let main = &harness.iter().find(|(path, _)| path == "main.luau").ok_or("tests/harness/main.luau is missing")?.1;
    let entry: Function = lua.load(main.as_str()).set_name("=main").call(())?;
    let failures: f64 = entry.call(host)?;
    Ok(failures == 0.0)
}

fn main() -> ExitCode {
    match run() {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::FAILURE,
        Err(error) => {
            eprintln!("error: {error}");
            ExitCode::FAILURE
        }
    }
}
