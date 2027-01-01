// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! The one class that Godot sees. Godot only gets ids and packed arrays. An id that is not known
//! gives an empty answer.

#![deny(unsafe_code)]
// a signal has one argument for each value, Godot has no nicer way
#![allow(clippy::too_many_arguments)]

use std::collections::HashMap;
use std::os::unix::ffi::OsStrExt;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};

use framediskhaven_core::details::Details;
use framediskhaven_core::film::{Film, Next};
use framediskhaven_core::launch;
use framediskhaven_core::model::{flag, Kind, ROOT};
use framediskhaven_core::preview::{Page, Preview};
use framediskhaven_core::scan::Options;
use framediskhaven_core::text::{date, display_name, human_size};
use framediskhaven_core::trash::{Ticket, Trashed};
use framediskhaven_core::trash_list::{Contents, Kept};
use framediskhaven_core::watch::{Changes, FolderWatcher};
use framediskhaven_core::{FileClass, NodeId, Tree};
use framediskhaven_layout::{pick, ring, street, touch, towers, LayoutParams, Tower};
use godot::classes::image::Format;
use godot::classes::{INode, Image, Node};
use godot::prelude::*;

use crate::convert::{kept_info, signed, to_id, to_path, to_raw};
use crate::jobs::{now, Jobs, Ranking, Reply, Request};

const MAX_TOWERS: i64 = 4000;
const MAX_CHILDREN: i64 = 200;
const FLOATS: usize = 16;
const REFRESH_MIN: Duration = Duration::from_secs(3);
const REFRESH_MAX: Duration = Duration::from_secs(15);

struct Folder {
    ids: Vec<NodeId>,
    towers: Vec<Tower>,
}

#[derive(GodotClass)]
#[class(base = Node)]
struct FrameDiskHaven {
    base: Base<Node>,
    jobs: Jobs,
    tree: Option<Arc<Tree>>,
    generation: u64,
    options: Options,
    folders: HashMap<NodeId, Folder>,
    watcher: Option<FolderWatcher>,
    refreshing: bool,
    next_refresh: Instant,
    refresh_gap: Duration,
    cancel_search: Arc<AtomicBool>,
    params: LayoutParams,
    film: Option<Film>,
    film_problem: String,
    /// The one file that the question is about now. Never more than one.
    trash_asked: Option<PathBuf>,
    trash_ticket: Option<Ticket>,
    last_trashed: Option<Trashed>,
    /// What the last look in the trash gave. Only these can be put back.
    kept: Vec<Kept>,
    /// Folders that we changed ourselves, also when nobody watches them.
    own_changes: Changes,
}

fn to_ids(ids: &[NodeId]) -> PackedInt64Array {
    ids.iter().map(|id| i64::from(*id)).collect()
}

fn to_image(width: u32, height: u32, rgba: Vec<u8>) -> Option<Gd<Image>> {
    let data = PackedByteArray::from(rgba);
    Image::create_from_data(width as i32, height as i32, false, Format::RGBA8, &data)
}

/// Empty when it went well.
fn problem_of(result: Result<(), framediskhaven_core::CoreError>) -> GString {
    result.map_or_else(|e| GString::from(&e.to_string()), |()| GString::new())
}

#[godot_api]
impl INode for FrameDiskHaven {
    fn init(base: Base<Node>) -> Self {
        let watcher = FolderWatcher::new().inspect_err(|e| godot_warn!("no live updates: {e}")).ok();
        Self {
            base,
            jobs: Jobs::new(),
            tree: None,
            generation: 0,
            options: Options::default(),
            folders: HashMap::new(),
            watcher,
            refreshing: false,
            next_refresh: Instant::now(),
            refresh_gap: REFRESH_MIN,
            cancel_search: Arc::new(AtomicBool::new(false)),
            params: LayoutParams::default(),
            film: None,
            film_problem: String::new(),
            trash_asked: None,
            trash_ticket: None,
            last_trashed: None,
            kept: Vec::new(),
            own_changes: Changes::default(),
        }
    }
}

#[godot_api]
impl FrameDiskHaven {
    #[signal]
    fn scan_progress(folders: i64, files: i64, bytes: i64, current: GString);
    /// All ids are different after this one, so look everything up again by path.
    #[signal]
    fn tree_changed(finished: bool, live: bool);
    #[signal]
    fn scan_stopped(problem: GString);
    #[signal]
    fn ranking_ready(kind: i64, ids: PackedInt64Array);
    #[signal]
    fn classes_ready(sizes: PackedInt64Array, files: PackedInt64Array);
    #[signal]
    fn search_ready(ids: PackedInt64Array);
    #[signal]
    fn preview_ready(id: i64, text: GString, picture: Option<Gd<Image>>, problem: GString);
    /// Labels and values belong together by position.
    #[signal]
    fn details_ready(
        id: i64,
        labels: PackedStringArray,
        values: PackedStringArray,
        can_view: bool,
        can_run: bool,
        open_asks: bool,
    );
    /// Something that was opened or started stopped with an error, a moment later.
    #[signal]
    fn launch_failed(path: PackedByteArray, problem: GString);
    /// One page in the viewer. `next` is -1 on the last page.
    #[signal]
    fn view_ready(
        text: GString,
        picture: Option<Gd<Image>>,
        hex: bool,
        start: i64,
        next: i64,
        total: i64,
        problem: GString,
    );
    /// How big the disk is and what is free on it. Zero when nobody knows.
    #[signal]
    fn space_ready(total: i64, free: i64);
    /// The answer on ask_trash(). Without a problem the file may go after a yes.
    #[signal]
    fn trash_ready(path: PackedByteArray, careful: bool, problem: GString);
    /// The file is in the trash now, or there is a problem and it is still where it was.
    #[signal]
    fn trashed(path: PackedByteArray, problem: GString);
    #[signal]
    fn returned(path: PackedByteArray, problem: GString);
    /// The biggest things in the trash, and how much there is in total.
    #[signal]
    fn trash_listed(items: Array<VarDictionary>, count: i64, size: i64, complete: bool);

    #[func]
    fn start_scan(
        &mut self,
        path: GString,
        cross_mounts: bool,
        threads: i64,
        node_limit: i64,
        use_index: bool,
    ) -> bool {
        let path = PathBuf::from(path.to_string());
        if !path.is_absolute() {
            return false;
        }
        let options = Options {
            cross_mounts,
            threads: usize::try_from(threads).unwrap_or(1),
            node_limit: usize::try_from(node_limit).unwrap_or(0).clamp(1000, 20_000_000),
        };
        let started = self.jobs.start_scan(path, options, use_index);
        if started {
            self.options = options;
        }
        started
    }

    #[func]
    fn cancel_scan(&self) {
        self.jobs.cancel_scan();
    }

    #[func]
    fn is_scanning(&self) -> bool {
        self.jobs.is_scanning()
    }

    /// Hands out what the threads finished. Call this a few times per second.
    #[func]
    fn poll(&mut self) {
        // not more than a few, the rest can wait for the next call
        for _ in 0..8 {
            let Some(reply) = self.jobs.next_reply() else { break };
            self.hand_out(reply);
        }
        // the thread can live a moment longer than its answer, and changes that we take out now would be lost
        let busy = self.refreshing || self.jobs.is_refreshing() || self.jobs.is_scanning();
        let hold = busy || Instant::now() < self.next_refresh;
        let mut changed = self.watcher.as_mut().and_then(|w| w.poll(hold));
        // for what we did ourselves nobody has to wait
        if !busy && !self.own_changes.folders.is_empty() && self.tree.is_some() {
            let own = std::mem::take(&mut self.own_changes);
            changed.get_or_insert_with(Changes::default).folders.extend(own.folders);
        }
        if let (Some(changes), Some(tree)) = (changed, self.tree.clone()) {
            self.refreshing = self.jobs.refresh(tree, self.generation, changes, self.options);
            // a log or a download changes all the time: look less and less often
            let calm = self.next_refresh.elapsed() > REFRESH_MAX;
            self.refresh_gap = if calm { REFRESH_MIN } else { (self.refresh_gap * 2).min(REFRESH_MAX) };
            self.next_refresh = Instant::now() + self.refresh_gap;
        }
    }

    fn hand_out(&mut self, reply: Reply) {
        let current = self.generation;
        match reply {
            Reply::Progress(p) => {
                let path = GString::from(&display_name(p.current.as_os_str().as_bytes()));
                self.signals().scan_progress().emit(signed(p.folders), signed(p.files), signed(p.bytes), &path);
            }
            Reply::Tree { tree, finished } => self.use_tree(tree, finished, false),
            Reply::ScanFailed(problem) => self.signals().scan_stopped().emit(&GString::from(&problem)),
            Reply::ScanCancelled => self.signals().scan_stopped().emit(&GString::new()),
            Reply::Refreshed { generation, tree } => {
                self.refreshing = false;
                if let (true, Some(tree)) = (generation == current, tree) {
                    self.use_tree(tree, true, true);
                }
            }
            Reply::Rank { generation, kind, ids } if generation == current => {
                self.signals().ranking_ready().emit(kind as i64, &to_ids(&ids));
            }
            Reply::Classes { generation, totals } if generation == current => {
                let sizes: PackedInt64Array = totals.iter().map(|t| signed(t.size)).collect();
                let files: PackedInt64Array = totals.iter().map(|t| signed(t.files)).collect();
                self.signals().classes_ready().emit(&sizes, &files);
            }
            Reply::Search { generation, ids } if generation == current => {
                self.signals().search_ready().emit(&to_ids(&ids));
            }
            Reply::Preview { generation, id, result } if generation == current => self.hand_out_preview(id, result),
            Reply::Details { generation, id, result } if generation == current => self.hand_out_details(id, result),
            Reply::View(result) => self.hand_out_view(result),
            Reply::Space(found) => {
                let (total, free) = found.map_or((0, 0), |s| (signed(s.total), signed(s.free)));
                self.signals().space_ready().emit(total, free);
            }
            Reply::LaunchFailed { path, problem } => {
                self.signals().launch_failed().emit(&to_raw(&path), &GString::from(&problem));
            }
            Reply::TrashLook { path, result } => self.hand_out_trash_look(path, result),
            Reply::Trash { path, result } => {
                let problem = self.keep_trashed(result);
                self.signals().trashed().emit(&to_raw(&path), &problem);
            }
            Reply::TrashList(found) => self.hand_out_trash(found),
            Reply::PutBack { trashed, result } => {
                let problem = match result {
                    Ok(()) => {
                        self.own_changes.folders.extend(trashed.path.parent().map(PathBuf::from));
                        GString::new()
                    }
                    Err(problem) => {
                        self.last_trashed.get_or_insert_with(|| trashed.clone());
                        GString::from(&problem)
                    }
                };
                self.signals().returned().emit(&to_raw(&trashed.path), &problem);
            }
            // made for an older tree, the ids mean something else now
            Reply::Rank { .. }
            | Reply::Classes { .. }
            | Reply::Search { .. }
            | Reply::Preview { .. }
            | Reply::Details { .. } => {}
        }
    }

    fn hand_out_trash_look(&mut self, path: PathBuf, result: Result<Ticket, String>) {
        // an answer for a question that is gone by now
        if self.trash_asked.as_ref() != Some(&path) {
            return;
        }
        let (careful, problem) = match result {
            Ok(ticket) => {
                let careful = ticket.careful;
                self.trash_ticket = Some(ticket);
                (careful, GString::new())
            }
            Err(problem) => {
                self.trash_asked = None;
                (false, GString::from(&problem))
            }
        };
        self.signals().trash_ready().emit(&to_raw(&path), careful, &problem);
    }

    fn hand_out_trash(&mut self, found: Contents) {
        let items: Array<VarDictionary> = found.items.iter().map(kept_info).collect();
        self.kept = found.items;
        let count = i64::try_from(found.count).unwrap_or(i64::MAX);
        self.signals().trash_listed().emit(&items, count, signed(found.size), found.complete);
    }

    fn keep_trashed(&mut self, result: Result<Trashed, String>) -> GString {
        match result {
            Ok(trashed) => {
                self.own_changes.folders.extend(trashed.path.parent().map(PathBuf::from));
                self.last_trashed = Some(trashed);
                GString::new()
            }
            Err(problem) => GString::from(&problem),
        }
    }

    fn hand_out_details(&mut self, id: NodeId, result: Result<Details, String>) {
        let found = result.unwrap_or_else(|problem| Details {
            rows: vec![framediskhaven_core::details::Detail { label: "Problem", value: problem }],
            ..Details::default()
        });
        let labels: PackedStringArray = found.rows.iter().map(|r| GString::from(r.label)).collect();
        let values: PackedStringArray = found.rows.iter().map(|r| GString::from(&r.value)).collect();
        self.signals().details_ready().emit(
            i64::from(id),
            &labels,
            &values,
            found.can_view,
            found.can_run,
            found.open_asks,
        );
    }

    fn hand_out_view(&mut self, result: Result<Page, String>) {
        let none = GString::new();
        match result {
            Err(e) => self.signals().view_ready().emit(&none, None::<&Gd<Image>>, false, 0, -1, 0, &GString::from(&e)),
            Ok(page) => {
                let next = page.next.map_or(-1, signed);
                let (start, total) = (signed(page.start), signed(page.total));
                let (text, picture) = match page.content {
                    Preview::Text(t) => (GString::from(&t), None),
                    Preview::Image { width, height, rgba } => (GString::new(), to_image(width, height, rgba)),
                };
                self.signals().view_ready().emit(&text, picture.as_ref(), page.hex, start, next, total, &none);
            }
        }
    }

    fn hand_out_preview(&mut self, id: NodeId, result: Result<Preview, String>) {
        let (mut text, mut problem, mut picture) = (GString::new(), GString::new(), None);
        match result {
            Ok(Preview::Text(t)) => text = GString::from(&t),
            Ok(Preview::Image { width, height, rgba }) => {
                picture = to_image(width, height, rgba);
            }
            Err(e) => problem = GString::from(&e),
        }
        self.signals().preview_ready().emit(i64::from(id), &text, picture.as_ref(), &problem);
    }

    fn use_tree(&mut self, tree: Arc<Tree>, finished: bool, live: bool) {
        self.cancel_search.store(true, Ordering::Relaxed);
        self.tree = Some(tree);
        self.generation += 1;
        self.folders.clear();
        self.signals().tree_changed().emit(finished, live);
    }

    #[func]
    fn has_tree(&self) -> bool {
        self.tree.is_some()
    }

    #[func]
    fn node_count(&self) -> i64 {
        self.tree.as_ref().map_or(0, |t| t.len() as i64)
    }

    /// The id for a path, or -1. Takes the raw path from `path_of`.
    #[func]
    fn find(&self, path: PackedByteArray) -> i64 {
        let path = PathBuf::from(std::ffi::OsStr::from_bytes(path.as_slice()));
        self.tree.as_ref().and_then(|t| t.find(&path)).map_or(-1, i64::from)
    }

    /// Raw bytes, because a file name is not always valid text.
    #[func]
    fn path_of(&self, id: i64) -> PackedByteArray {
        let path = self.tree.as_ref().and_then(|t| t.path(to_id(id)));
        path.map(|p| PackedByteArray::from(p.as_os_str().as_bytes())).unwrap_or_default()
    }

    #[func]
    fn parent_of(&self, id: i64) -> i64 {
        let node = self.tree.as_ref().and_then(|t| t.node(to_id(id)).copied());
        node.filter(|_| to_id(id) != ROOT).map_or(-1, |n| i64::from(n.parent))
    }

    #[func]
    fn info(&self, id: i64) -> VarDictionary {
        let Some(tree) = &self.tree else { return VarDictionary::new() };
        let id = to_id(id);
        let Some(node) = tree.node(id) else { return VarDictionary::new() };
        let path = tree.path(id).unwrap_or_default();
        let name =
            if id == ROOT { tree.name(id) } else { tree.name(id).rsplit(|b| *b == b'/').next().unwrap_or_default() };
        let has = |f: u8| node.flags & f != 0;
        vdict! {
            "name" => &GString::from(&display_name(name)),
            "path" => &GString::from(&display_name(path.as_os_str().as_bytes())),
            "is_dir" => node.kind == Kind::Dir,
            "is_link" => node.kind == Kind::Symlink,
            "size" => signed(node.size),
            "size_text" => &GString::from(&human_size(node.size)),
            "apparent_text" => &GString::from(&human_size(node.apparent)),
            "files" => i64::from(node.files),
            "children" => i64::from(node.child_count),
            "mtime" => node.mtime,
            "class" => node.class as i64,
            "icon" => i64::from(framediskhaven_core::icon::of_name(name, node.class)),
            "class_name" => &GString::from(node.class.label()),
            "unreadable" => has(flag::UNREADABLE),
            "incomplete" => has(flag::INCOMPLETE | flag::TRUNCATED | flag::UNREADABLE),
            "mount" => has(flag::MOUNT),
            "hard_link" => has(flag::HARD_LINK),
        }
    }

    /// Subfolders, biggest first.
    #[func]
    fn subfolders(&self, id: i64, limit: i64) -> PackedInt64Array {
        to_ids(&self.sorted_children(to_id(id), limit.clamp(0, MAX_CHILDREN), true))
    }

    fn sorted_children(&self, id: NodeId, limit: i64, folders: bool) -> Vec<NodeId> {
        let Some(tree) = &self.tree else { return Vec::new() };
        let mut list: Vec<(u64, NodeId)> = tree
            .children(id)
            .filter_map(|c| tree.node(c).map(|n| (n, c)))
            .filter(|(n, _)| (n.kind == Kind::Dir) == folders)
            .map(|(n, c)| (n.size, c))
            .collect();
        list.sort_unstable_by_key(|(size, c)| (std::cmp::Reverse(*size), *c));
        list.into_iter().take(limit as usize).map(|(_, c)| c).collect()
    }

    /// How many things that are not a folder are directly in here.
    #[func]
    fn direct_files(&self, id: i64) -> i64 {
        let Some(tree) = &self.tree else { return 0 };
        tree.children(to_id(id)).filter_map(|c| tree.node(c)).filter(|n| n.kind != Kind::Dir).count() as i64
    }

    /// The newest pictures directly in this folder.
    #[func]
    fn pictures(&self, id: i64, limit: i64) -> PackedInt64Array {
        let Some(tree) = &self.tree else { return PackedInt64Array::new() };
        let mut list: Vec<(i64, NodeId)> = tree
            .children(to_id(id))
            .filter_map(|c| tree.node(c).map(|n| (n, c)))
            .filter(|(n, c)| n.kind == Kind::File && framediskhaven_core::preview::is_picture(tree.name(*c)))
            .map(|(n, c)| (n.mtime, c))
            .collect();
        list.sort_unstable_by_key(|(time, c)| (std::cmp::Reverse(*time), *c));
        list.iter().take(limit.clamp(0, MAX_CHILDREN) as usize).map(|(_, c)| i64::from(*c)).collect()
    }

    /// Places the towers of a folder. Gives `buffer` for a MultiMesh with custom data, `count`,
    /// `hidden` (files that did not fit) and `top` (highest tower).
    #[func]
    fn build_folder(&mut self, id: i64, radius: f64, max_towers: i64) -> VarDictionary {
        let id = to_id(id);
        let Some(tree) = self.tree.clone() else { return VarDictionary::new() };
        if tree.node(id).is_none_or(|n| n.kind != Kind::Dir) || !(0.01..=100.0).contains(&radius) {
            return VarDictionary::new();
        }
        let all = tree.children(id).filter_map(|c| tree.node(c)).filter(|n| n.kind != Kind::Dir).count();
        let ids = self.sorted_children(id, max_towers.clamp(0, MAX_TOWERS), false);
        let sizes: Vec<u64> = ids.iter().filter_map(|c| tree.node(*c)).map(|n| n.size).collect();
        let list = towers(&sizes, radius as f32, &self.params);
        let mut buffer = Vec::with_capacity(list.len() * FLOATS);
        let week_ago = now() - framediskhaven_core::rank::DAY * 7;
        for (child, t) in ids.iter().zip(&list) {
            let Some(node) = tree.node(*child) else { continue };
            let recent = if node.mtime >= week_ago { 1.0 } else { 0.0 };
            // the mesh has its foot on zero, so no offset in height
            buffer.extend([t.width, 0.0, 0.0, t.x, 0.0, t.height, 0.0, 0.0, 0.0, 0.0, t.width, t.z]);
            // colour and picture in one number, the shader takes them apart
            let icon = framediskhaven_core::icon::of_name(tree.name(*child), node.class);
            buffer.extend([f32::from(node.class as u8) + 16.0 * f32::from(icon), recent, t.height, 0.0]);
        }
        let top = list.iter().map(|t| t.height).fold(0.0f32, f32::max);
        let count = ids.len();
        self.folders.insert(id, Folder { ids, towers: list });
        vdict! {
            "buffer" => &PackedFloat32Array::from(buffer),
            "count" => count as i64,
            "hidden" => (all - count.min(all)) as i64,
            "top" => top,
        }
    }

    #[func]
    fn drop_folder(&mut self, id: i64) {
        self.folders.remove(&to_id(id));
    }

    /// Ids in the same order as the buffer.
    #[func]
    fn tower_ids(&self, folder: i64) -> PackedInt64Array {
        self.folders.get(&to_id(folder)).map(|f| to_ids(&f.ids)).unwrap_or_default()
    }

    /// Foot and height of one tower as (x, height, z).
    #[func]
    fn tower_place(&self, folder: i64, index: i64) -> Vector3 {
        let folder = self.folders.get(&to_id(folder));
        let tower = folder.and_then(|f| f.towers.get(usize::try_from(index).ok()?));
        tower.map_or(Vector3::ZERO, |t| Vector3::new(t.x, t.height, t.z))
    }

    #[func]
    fn tower_width(&self, folder: i64, index: i64) -> f32 {
        let folder = self.folders.get(&to_id(folder));
        folder.and_then(|f| f.towers.get(usize::try_from(index).ok()?)).map_or(0.0, |t| t.width)
    }

    /// Where you can stand between the towers, as (x, distance to the nearest wall, z). Zero when there is no place.
    #[func]
    fn street_place(&self, folder: i64) -> Vector3 {
        let found = self.folders.get(&to_id(folder)).and_then(|f| street(&f.towers));
        found.map_or(Vector3::ZERO, |(x, z, room)| Vector3::new(x, room, z))
    }

    /// Which tower a hand touches, or -1. In the space of the disc.
    #[func]
    fn touch_tower(&self, folder: i64, point: Vector3, reach: f32) -> i64 {
        self.folders
            .get(&to_id(folder))
            .and_then(|f| touch(&f.towers, [point.x, point.y, point.z], reach))
            .map_or(-1, |n| n as i64)
    }

    /// Which tower is on the line, as (index, distance), or (-1, 0). In the space of the disc.
    #[func]
    fn pick_tower(&self, folder: i64, origin: Vector3, dir: Vector3) -> Vector2 {
        self.folders
            .get(&to_id(folder))
            .and_then(|f| pick(&f.towers, [origin.x, origin.y, origin.z], [dir.x, dir.y, dir.z]))
            .map_or(Vector2::new(-1.0, 0.0), |(n, d)| Vector2::new(n as f32, d))
    }

    /// Places for folders on a ring, each as (x, radius, z).
    #[func]
    fn ring_places(&self, ids: PackedInt64Array) -> PackedVector3Array {
        let Some(tree) = &self.tree else { return PackedVector3Array::new() };
        let count = ids.len().min(MAX_CHILDREN as usize);
        let sizes: Vec<u64> =
            ids.as_slice()[..count].iter().map(|id| tree.node(to_id(*id)).map_or(0, |n| n.size)).collect();
        ring(&sizes, &self.params).into_iter().map(|d| Vector3::new(d.x, d.radius, d.z)).collect()
    }

    /// The class that takes the most space directly in this folder.
    #[func]
    fn main_class(&self, id: i64) -> i64 {
        let Some(tree) = &self.tree else { return 0 };
        let mut totals = [0u64; FileClass::COUNT];
        for node in tree.children(to_id(id)).filter_map(|c| tree.node(c)).filter(|n| n.kind != Kind::Dir) {
            let slot = &mut totals[node.class as usize];
            *slot = slot.saturating_add(node.size);
        }
        (0..totals.len()).max_by_key(|n| (totals[*n], std::cmp::Reverse(*n))).unwrap_or(0) as i64
    }

    #[func]
    fn ask_ranking(&self, kind: i64, scope: i64, limit: i64) {
        let (Some(tree), Some(kind)) = (self.tree.clone(), Ranking::from_number(kind)) else { return };
        let limit = usize::try_from(limit).unwrap_or(0);
        self.jobs.ask(Request::Rank { tree, generation: self.generation, kind, scope: to_id(scope), limit });
    }

    #[func]
    fn ask_classes(&self, scope: i64) {
        let Some(tree) = self.tree.clone() else { return };
        self.jobs.ask(Request::Classes { tree, generation: self.generation, scope: to_id(scope) });
    }

    /// A new search stops the one before.
    #[func]
    fn ask_search(&mut self, scope: i64, query: GString) {
        self.cancel_search.store(true, Ordering::Relaxed);
        self.cancel_search = Arc::new(AtomicBool::new(false));
        let Some(tree) = self.tree.clone() else { return };
        self.jobs.ask(Request::Search {
            tree,
            generation: self.generation,
            scope: to_id(scope),
            query: query.to_string(),
            cancel: self.cancel_search.clone(),
        });
    }

    #[func]
    fn ask_preview(&self, id: i64) {
        let id = to_id(id);
        let found = self.tree.as_ref().and_then(|t| t.node(id).filter(|n| n.kind == Kind::File).and(t.path(id)));
        if let Some(path) = found {
            self.jobs.ask(Request::Preview { id, generation: self.generation, path });
        }
    }

    #[func]
    fn ask_details(&self, id: i64) {
        let id = to_id(id);
        if let Some(path) = self.tree.as_ref().and_then(|t| t.path(id)) {
            self.jobs.ask(Request::Details { id, generation: self.generation, path });
        }
    }

    /// The answer comes with `space_ready`.
    #[func]
    fn ask_space(&self) {
        if let Some(path) = self.tree.as_ref().and_then(|t| t.path(ROOT)) {
            self.jobs.ask(Request::Space { path });
        }
    }

    /// Plays a video as small pictures, without sound. Only one at a time.
    #[func]
    fn start_film(&mut self, id: i64) {
        self.stop_film();
        let id = to_id(id);
        let found = self.tree.as_ref().and_then(|t| t.node(id).filter(|n| n.kind == Kind::File).and(t.path(id)));
        self.film = found.filter(|p| framediskhaven_core::film::is_video(p)).map(Film::start);
    }

    #[func]
    fn stop_film(&mut self) {
        self.film = None;
        self.film_problem.clear();
    }

    #[func]
    fn is_film_on(&self) -> bool {
        self.film.is_some()
    }

    /// The next picture, or null when there is none yet. Ask it `film_rate` times in a second.
    #[func]
    fn film_frame(&mut self) -> Option<Gd<Image>> {
        match self.film.as_ref()?.next() {
            Next::Frame(frame) => to_image(frame.width, frame.height, frame.rgba),
            Next::NotYet => None,
            Next::Ended(problem) => {
                self.film = None;
                self.film_problem = problem;
                None
            }
        }
    }

    /// Why the last video stopped, or nothing.
    #[func]
    fn film_problem(&self) -> GString {
        GString::from(&self.film_problem)
    }

    #[func]
    fn film_rate() -> i64 {
        i64::from(framediskhaven_core::film::PER_SECOND)
    }

    /// Takes the raw path and not the id, so the viewer stays open when the tree changes.
    #[func]
    fn ask_view(&self, path: PackedByteArray, start: i64) {
        let path = PathBuf::from(std::ffi::OsStr::from_bytes(path.as_slice()));
        self.jobs.ask(Request::View { path, start: u64::try_from(start).unwrap_or(0) });
    }

    /// Opens a file with the app of the system. Gives the problem, or nothing when it started.
    /// `confirmed`: the user said yes to the question.
    #[func]
    fn open_file(&self, path: PackedByteArray, confirmed: bool) -> GString {
        let path = to_path(&path);
        problem_of(launch::open(&path, confirmed, self.jobs.on_launch_failed(path.clone())))
    }

    /// Runs a program. Ask the user first!
    #[func]
    fn run_file(&self, path: PackedByteArray) -> GString {
        let path = to_path(&path);
        problem_of(launch::run(&path, self.jobs.on_launch_failed(path.clone())))
    }

    /// The user gets the question for this file. Forgets the question before it.
    #[func]
    fn ask_trash(&mut self, path: PackedByteArray) {
        let path = to_path(&path);
        self.trash_ticket = None;
        self.trash_asked = Some(path.clone());
        self.jobs.ask(Request::TrashLook { path });
    }

    /// The user said no.
    #[func]
    fn forget_trash(&mut self) {
        self.trash_ticket = None;
        self.trash_asked = None;
    }

    /// The user said yes. Only works for the one file that was asked about, and only once.
    #[func]
    fn trash_file(&mut self, path: PackedByteArray) -> bool {
        let path = to_path(&path);
        let asked = self.trash_asked.take();
        let Some(ticket) = self.trash_ticket.take().filter(|_| asked.as_ref() == Some(&path)) else { return false };
        self.jobs.ask(Request::Trash { path, ticket });
        true
    }

    /// Gets back the last file that went to the trash, when it is this one.
    #[func]
    fn put_back(&mut self, path: PackedByteArray) -> bool {
        let path = to_path(&path);
        let Some(trashed) = self.last_trashed.take_if(|t| t.path == path) else { return false };
        self.jobs.ask(Request::PutBack { trashed });
        true
    }

    /// Looks in the trash. The answer comes with trash_listed.
    #[func]
    fn ask_trash_list(&self, limit: i64) {
        let near = self.tree.as_ref().map(|tree| tree.root_path());
        self.jobs.ask(Request::TrashList { near, limit: usize::try_from(limit).unwrap_or(0) });
    }

    /// Puts back something that was in the last list. `file` is where it is in the trash.
    #[func]
    fn put_back_kept(&mut self, file: PackedByteArray) -> bool {
        let file = to_path(&file);
        let Some(trashed) = self.kept.iter().find(|k| k.file == file).and_then(|k| k.trashed.clone()) else {
            return false;
        };
        self.jobs.ask(Request::PutBack { trashed });
        true
    }

    #[func]
    fn date_text(unix: i64) -> GString {
        GString::from(&date(unix))
    }

    #[func]
    fn watch(&mut self, ids: PackedInt64Array) {
        let Some(tree) = &self.tree else { return };
        let paths: Vec<PathBuf> = ids.as_slice().iter().filter_map(|id| tree.path(to_id(*id))).collect();
        if let Some(watcher) = &mut self.watcher {
            watcher.set(paths);
        }
    }

    #[func]
    fn size_text(bytes: i64) -> GString {
        GString::from(&human_size(u64::try_from(bytes).unwrap_or(0)))
    }

    #[func]
    fn class_label(class: i64) -> GString {
        let class = u8::try_from(class).ok().and_then(FileClass::from_u8).unwrap_or(FileClass::Other);
        GString::from(class.label())
    }
}
