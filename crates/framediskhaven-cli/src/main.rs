// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Prints the same totals and rankings as the app, to compare with `du` and to measure.

use std::path::PathBuf;
use std::process::ExitCode;
use std::sync::atomic::AtomicBool;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use framediskhaven_core::model::{flag, ROOT};
use framediskhaven_core::scan::{scan, Options};
use framediskhaven_core::text::{display_name, human_size};
use framediskhaven_core::{index, rank, FileClass, NodeId, Tree};

const USAGE: &str =
    "usage: framediskhaven-cli [--cross-mounts] [--threads N] [--limit N] [--rows N] [--check-index] FOLDER";

struct Args {
    folder: PathBuf,
    options: Options,
    rows: usize,
    check_index: bool,
}

fn parse() -> Result<Args, String> {
    let mut args = std::env::args_os().skip(1);
    let mut out = Args { folder: PathBuf::new(), options: Options::default(), rows: 10, check_index: false };
    while let Some(arg) = args.next() {
        let mut number = |name: &str| {
            let raw = args.next().ok_or(format!("{name} needs a number"))?;
            raw.to_string_lossy().parse::<usize>().map_err(|_| format!("{name} needs a number"))
        };
        match arg.to_str() {
            Some("--cross-mounts") => out.options.cross_mounts = true,
            Some("--check-index") => out.check_index = true,
            Some("--threads") => out.options.threads = number("--threads")?,
            Some("--limit") => out.options.node_limit = number("--limit")?.max(1),
            Some("--rows") => out.rows = number("--rows")?,
            Some(other) if other.starts_with("--") => return Err(format!("unknown option {other}")),
            _ => out.folder = PathBuf::from(arg),
        }
    }
    if out.folder.as_os_str().is_empty() {
        return Err("no folder given".into());
    }
    out.folder = std::fs::canonicalize(&out.folder).map_err(|e| format!("cannot open the folder: {e}"))?;
    Ok(out)
}

fn main() -> ExitCode {
    match parse().and_then(|args| run(&args)) {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            eprintln!("{message}\n{USAGE}");
            ExitCode::FAILURE
        }
    }
}

fn run(args: &Args) -> Result<(), String> {
    let start = Instant::now();
    let tree = scan(&args.folder, args.options, &AtomicBool::new(false), |_| {})
        .map_err(|e| e.to_string())?
        .ok_or("cancelled")?;
    let took = start.elapsed();
    let root = tree.node(ROOT).ok_or("empty tree")?;
    println!(
        "total {} ({} bytes), {} files, {} nodes in {:.2?}",
        human_size(root.size),
        root.size,
        root.files,
        tree.len(),
        took
    );
    if root.flags & flag::INCOMPLETE != 0 {
        println!("not complete: some folders could not be read, or the limit was reached");
    }
    let now = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs() as i64);
    list(&tree, "biggest folders", &rank::biggest_folders(&tree, ROOT, args.rows, true));
    list(&tree, "biggest files", &rank::biggest_files(&tree, ROOT, args.rows));
    list(&tree, "big and not changed for a year", &rank::old_big_files(&tree, ROOT, args.rows, now));
    list(&tree, "changed this week", &rank::changed_this_week(&tree, ROOT, args.rows, now));
    println!("\nper type");
    for (class, total) in FileClass::ALL.iter().zip(rank::by_class(&tree, ROOT)) {
        println!("{:>12}  {:>9} files  {}", human_size(total.size), total.files, class.label());
    }
    if args.check_index {
        check_index(&tree, args)?;
    }
    Ok(())
}

fn check_index(tree: &Tree, args: &Args) -> Result<(), String> {
    let dir = index::cache_dir().ok_or("no cache folder")?;
    let file = index::index_path(&dir, &args.folder);
    let start = Instant::now();
    index::save(tree, &file).map_err(|e| e.to_string())?;
    let saved = start.elapsed();
    let start = Instant::now();
    let back = index::load(&file, &args.folder).map_err(|e| e.to_string())?;
    println!("\nindex: saved in {saved:.2?}, loaded {} nodes in {:.2?}", back.len(), start.elapsed());
    Ok(())
}

fn list(tree: &Tree, title: &str, ids: &[NodeId]) {
    println!("\n{title}");
    for id in ids {
        if let (Some(node), Some(path)) = (tree.node(*id), tree.path(*id)) {
            println!(
                "{:>12}  {}",
                human_size(node.size),
                display_name(std::os::unix::ffi::OsStrExt::as_bytes(path.as_os_str()))
            );
        }
    }
}
