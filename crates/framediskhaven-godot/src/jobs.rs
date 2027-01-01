// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Work that may not run on the render thread. One thread does the questions, another one the scan.

#![deny(unsafe_code)]

use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread::JoinHandle;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use crossbeam_channel::{unbounded, Receiver, Sender};
use framediskhaven_core::details::{details, Details};
use framediskhaven_core::preview::{preview, view, Page, Preview};
use framediskhaven_core::rank::{self, ClassTotal};
use framediskhaven_core::scan::{lower_priority, scan, Event, Options, Progress};
use framediskhaven_core::search::search;
use framediskhaven_core::space::{space, Space};
use framediskhaven_core::trash::{Ticket, Trash, Trashed};
use framediskhaven_core::trash_list::{self, Contents};
use framediskhaven_core::watch::Changes;
use framediskhaven_core::{index, patch, CoreError, FileClass, NodeId, Tree};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Ranking {
    Folders,
    Files,
    OldFiles,
    Recent,
    /// OldFiles without the trash, with its own number so the wall does not take the answer.
    Wrecks,
}

impl Ranking {
    pub fn from_number(n: i64) -> Option<Self> {
        [Self::Folders, Self::Files, Self::OldFiles, Self::Recent, Self::Wrecks].get(usize::try_from(n).ok()?).copied()
    }
}

pub enum Request {
    Rank {
        tree: Arc<Tree>,
        generation: u64,
        kind: Ranking,
        scope: NodeId,
        limit: usize,
    },
    Classes {
        tree: Arc<Tree>,
        generation: u64,
        scope: NodeId,
    },
    Search {
        tree: Arc<Tree>,
        generation: u64,
        scope: NodeId,
        query: String,
        cancel: Arc<AtomicBool>,
    },
    Preview {
        id: NodeId,
        generation: u64,
        path: PathBuf,
    },
    Details {
        id: NodeId,
        generation: u64,
        path: PathBuf,
    },
    View {
        path: PathBuf,
        start: u64,
    },
    Space {
        path: PathBuf,
    },
    /// May this file go to the trash? Changes nothing.
    TrashLook {
        path: PathBuf,
    },
    Trash {
        path: PathBuf,
        ticket: Ticket,
    },
    PutBack {
        trashed: Trashed,
    },
    /// What is in the trash, also of the disk of `near`. Changes nothing.
    TrashList {
        near: Option<PathBuf>,
        limit: usize,
    },
}

pub enum Reply {
    Progress(Progress),
    Tree {
        tree: Arc<Tree>,
        finished: bool,
    },
    ScanFailed(String),
    ScanCancelled,
    Rank {
        generation: u64,
        kind: Ranking,
        ids: Vec<NodeId>,
    },
    Classes {
        generation: u64,
        totals: [ClassTotal; FileClass::COUNT],
    },
    Search {
        generation: u64,
        ids: Vec<NodeId>,
    },
    Preview {
        generation: u64,
        id: NodeId,
        result: Result<Preview, String>,
    },
    Details {
        generation: u64,
        id: NodeId,
        result: Result<Details, String>,
    },
    View(Result<Page, String>),
    /// None when the system does not tell it.
    Space(Option<Space>),
    /// A program that we started stopped with an error.
    LaunchFailed {
        path: PathBuf,
        problem: String,
    },
    TrashLook {
        path: PathBuf,
        result: Result<Ticket, String>,
    },
    Trash {
        path: PathBuf,
        result: Result<Trashed, String>,
    },
    PutBack {
        trashed: Trashed,
        result: Result<(), String>,
    },
    TrashList(Contents),
    Refreshed {
        generation: u64,
        tree: Option<Arc<Tree>>,
    },
}

pub fn now() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| i64::try_from(d.as_secs()).unwrap_or(i64::MAX))
}

pub struct Jobs {
    requests: Option<Sender<Request>>,
    file_requests: Option<Sender<Request>>,
    trash_requests: Option<Sender<Request>>,
    replies: Receiver<Reply>,
    reply_to: Sender<Reply>,
    worker: Option<JoinHandle<()>>,
    file_worker: Option<JoinHandle<()>>,
    trash_worker: Option<JoinHandle<()>>,
    scanner: Option<JoinHandle<()>>,
    refresher: Option<JoinHandle<()>>,
    cancel_scan: Arc<AtomicBool>,
    cancel_refresh: Arc<AtomicBool>,
    stop: Arc<AtomicBool>,
}

impl Jobs {
    /// Gives a function that can tell later, from another thread, that a program went wrong.
    pub fn on_launch_failed(&self, path: PathBuf) -> impl FnOnce(String) + Send + 'static {
        let out = self.reply_to.clone();
        move |problem| {
            let _ = out.send(Reply::LaunchFailed { path, problem });
        }
    }

    pub fn new() -> Self {
        let (reply_to, replies) = unbounded();
        let stop = Arc::new(AtomicBool::new(false));
        let (requests, worker) = answering("fdh-worker", &reply_to, &stop);
        // apart, so a file on a disk that hangs does not stop the rankings and the search
        let (file_requests, file_worker) = answering("fdh-files", &reply_to, &stop);
        // a big folder in the trash takes a while to count
        let (trash_requests, trash_worker) = answering("fdh-trash", &reply_to, &stop);
        Self {
            requests: Some(requests),
            file_requests: Some(file_requests),
            trash_requests: Some(trash_requests),
            replies,
            reply_to,
            worker,
            file_worker,
            trash_worker,
            scanner: None,
            refresher: None,
            cancel_scan: Arc::new(AtomicBool::new(false)),
            cancel_refresh: Arc::new(AtomicBool::new(false)),
            stop,
        }
    }

    pub fn ask(&self, request: Request) {
        let lane = match request {
            Request::Rank { .. } | Request::Classes { .. } | Request::Search { .. } => &self.requests,
            Request::TrashList { .. } => &self.trash_requests,
            _ => &self.file_requests,
        };
        if let Some(tx) = lane {
            let _ = tx.send(request);
        }
    }

    pub fn next_reply(&self) -> Option<Reply> {
        self.replies.try_recv().ok()
    }

    pub fn is_scanning(&self) -> bool {
        self.scanner.as_ref().is_some_and(|s| !s.is_finished())
    }

    pub fn is_refreshing(&self) -> bool {
        self.refresher.as_ref().is_some_and(|r| !r.is_finished())
    }

    pub fn cancel_scan(&self) {
        self.cancel_scan.store(true, Ordering::Relaxed);
    }

    /// Shows the saved index first when there is one, then reads the disk again.
    pub fn start_scan(&mut self, root: PathBuf, options: Options, use_index: bool) -> bool {
        if self.is_scanning() {
            return false;
        }
        // the scan does the work of a live update that is busy
        self.cancel_refresh.store(true, Ordering::Relaxed);
        let cancel = Arc::new(AtomicBool::new(false));
        self.cancel_scan = cancel.clone();
        let out = self.reply_to.clone();
        self.scanner = std::thread::Builder::new()
            .name("fdh-scan".into())
            .spawn(move || run_scan(&root, options, use_index, &cancel, &out))
            .ok();
        self.scanner.is_some()
    }

    /// Has its own thread, because a new subfolder can be very big. False when it did not start.
    pub fn refresh(&mut self, tree: Arc<Tree>, generation: u64, changes: Changes, options: Options) -> bool {
        if self.is_refreshing() {
            return false;
        }
        let cancel = Arc::new(AtomicBool::new(false));
        self.cancel_refresh = cancel.clone();
        let out = self.reply_to.clone();
        self.refresher = std::thread::Builder::new()
            .name("fdh-refresh".into())
            .spawn(move || {
                lower_priority();
                let mut newest: Option<Arc<Tree>> = None;
                for folder in &changes.folders {
                    let base = newest.as_ref().unwrap_or(&tree);
                    if let Ok(Some(next)) = patch::refresh(base, folder, &changes.renewed, options, &cancel) {
                        newest = Some(Arc::new(next));
                    }
                }
                let _ = out.send(Reply::Refreshed { generation, tree: newest });
            })
            .ok();
        self.refresher.is_some()
    }
}

impl Drop for Jobs {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        self.cancel_scan();
        self.cancel_refresh.store(true, Ordering::Relaxed);
        self.requests = None;
        self.file_requests = None;
        self.trash_requests = None;
        // a thread can hang on a network disk that is gone, that may not stop us from closing
        let until = Instant::now() + Duration::from_secs(1);
        let all = [
            self.worker.take(),
            self.file_worker.take(),
            self.trash_worker.take(),
            self.scanner.take(),
            self.refresher.take(),
        ];
        for thread in all.into_iter().flatten() {
            while !thread.is_finished() && Instant::now() < until {
                std::thread::sleep(Duration::from_millis(5));
            }
            if thread.is_finished() {
                let _ = thread.join();
            }
        }
    }
}

/// A thread that answers one request after the other.
fn answering(name: &str, out: &Sender<Reply>, stop: &Arc<AtomicBool>) -> (Sender<Request>, Option<JoinHandle<()>>) {
    let (requests, inbox) = unbounded::<Request>();
    let (out, quit) = (out.clone(), stop.clone());
    let work = move || {
        lower_priority();
        for request in inbox {
            if quit.load(Ordering::Relaxed) {
                return;
            }
            if let Some(reply) = answer(request) {
                if out.send(reply).is_err() {
                    return;
                }
            }
        }
    };
    (requests, std::thread::Builder::new().name(name.into()).spawn(work).ok())
}

fn run_scan(root: &Path, options: Options, use_index: bool, cancel: &AtomicBool, out: &Sender<Reply>) {
    lower_priority();
    let file = index::cache_dir().map(|d| index::index_path(&d, root));
    let known = use_index.then_some(file.as_deref()).flatten().and_then(|f| index::load(f, root).ok());
    let have_index = known.is_some();
    if let Some(tree) = known {
        let _ = out.send(Reply::Tree { tree: Arc::new(tree), finished: false });
    }
    let result = scan(root, options, cancel, |event| {
        let reply = match event {
            Event::Progress(p) => Reply::Progress(p),
            // an old but complete picture is better than a new half one
            Event::Interim(_) if have_index => return,
            Event::Interim(tree) => Reply::Tree { tree: Arc::new(tree), finished: false },
        };
        let _ = out.send(reply);
    });
    match result {
        Ok(Some(tree)) => {
            let tree = Arc::new(tree);
            let _ = out.send(Reply::Tree { tree: tree.clone(), finished: true });
            if let Some(Err(e)) = file.map(|f| index::save(&tree, &f)) {
                eprintln!("could not save the index: {e}");
            }
        }
        Ok(None) => {
            let _ = out.send(Reply::ScanCancelled);
        }
        Err(e) => {
            let _ = out.send(Reply::ScanFailed(e.to_string()));
        }
    }
}

fn answer(request: Request) -> Option<Reply> {
    Some(match request {
        Request::Rank { tree, generation, kind, scope, limit } => {
            let ids = match kind {
                Ranking::Folders => rank::biggest_folders(&tree, scope, limit, true),
                Ranking::Files => rank::biggest_files(&tree, scope, limit),
                Ranking::OldFiles => rank::old_big_files(&tree, scope, limit, now()),
                Ranking::Wrecks => wrecks(&tree, scope, limit),
                Ranking::Recent => rank::changed_this_week(&tree, scope, limit, now()),
            };
            Reply::Rank { generation, kind, ids }
        }
        Request::Classes { tree, generation, scope } => {
            Reply::Classes { generation, totals: rank::by_class(&tree, scope) }
        }
        Request::Search { tree, generation, scope, query, cancel } => {
            Reply::Search { generation, ids: search(&tree, scope, &query, 60, &cancel)? }
        }
        Request::Preview { id, generation, path } => {
            Reply::Preview { generation, id, result: preview(&path).map_err(|e| e.to_string()) }
        }
        Request::Details { id, generation, path } => {
            Reply::Details { generation, id, result: details(&path).map_err(|e| e.to_string()) }
        }
        Request::Space { path } => Reply::Space(space(&path).ok()),
        Request::View { path, start } => Reply::View(view(&path, start).map_err(|e| e.to_string())),
        Request::TrashLook { path } => {
            let result = with_trash(|trash| trash.look(&path));
            Reply::TrashLook { path, result }
        }
        Request::Trash { path, ticket } => Reply::Trash { path, result: with_trash(|trash| trash.take(ticket)) },
        Request::PutBack { trashed } => {
            let result = with_trash(|trash| trash.put_back(&trashed));
            Reply::PutBack { trashed, result }
        }
        Request::TrashList { near, limit } => {
            let found = Trash::of_user().map(|trash| trash_list::list(&trash, near.as_deref(), limit));
            Reply::TrashList(found.unwrap_or_default())
        }
    })
}

/// Old files, without what is in the trash: that lies in its own place.
fn wrecks(tree: &Tree, scope: NodeId, limit: usize) -> Vec<NodeId> {
    let trash = Trash::of_user();
    let thrown = |id: &NodeId| tree.path(*id).is_some_and(|path| trash.as_ref().is_some_and(|t| t.holds(&path)));
    let old = rank::old_big_files(tree, scope, rank::MAX_ROWS, now());
    old.into_iter().filter(|id| !thrown(id)).take(limit).collect()
}

fn with_trash<T>(work: impl FnOnce(&Trash) -> Result<T, CoreError>) -> Result<T, String> {
    let trash = Trash::of_user().ok_or("not moved: nobody knows where your home folder is")?;
    work(&trash).map_err(|e| e.to_string())
}
