// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
//! Turns sizes in places. Pure math in metres: the same input gives always the same city.

use std::f32::consts::{PI, TAU};

/// The ring stays open behind you, else a disc hangs against your back.
const CIRCLE: f32 = TAU - 1.0;
const GOLDEN_ANGLE: f32 = 2.399_963;

#[derive(Clone, Copy, Debug)]
pub struct LayoutParams {
    pub min_disc: f32,
    pub max_disc: f32,
    pub gap: f32,
    pub min_ring: f32,
    /// Part of the disc that the towers may use, the rest is border.
    pub usable: f32,
    pub min_height: f32,
    pub max_height: f32,
    pub max_width: f32,
}

impl Default for LayoutParams {
    fn default() -> Self {
        Self {
            min_disc: 0.28,
            max_disc: 1.1,
            gap: 0.35,
            min_ring: 3.6,
            usable: 0.86,
            min_height: 0.02,
            max_height: 2.2,
            max_width: 0.11,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Tower {
    pub x: f32,
    pub z: f32,
    pub width: f32,
    pub height: f32,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Disc {
    pub x: f32,
    pub z: f32,
    pub radius: f32,
}

/// Log scale: 4 KiB is low, 1 TiB is the top.
pub fn tower_height(size: u64, p: &LayoutParams) -> f32 {
    let steps = ((size.max(1) as f32).log2() - 11.0) / 29.0;
    p.min_height + steps.clamp(0.0, 1.0).powi(2) * (p.max_height - p.min_height)
}

/// Give the sizes from big to small, then the biggest stands in the middle of the disc.
pub fn towers(sizes: &[u64], radius: f32, p: &LayoutParams) -> Vec<Tower> {
    let count = sizes.len().max(1) as f32;
    let step = radius * p.usable / count.sqrt();
    let width = (step * 0.95).min(p.max_width).min(radius * 0.22);
    sizes
        .iter()
        .enumerate()
        .map(|(n, size)| {
            let away = step * (n as f32 + 0.5).sqrt();
            let (sin, cos) = (n as f32 * GOLDEN_ANGLE).sin_cos();
            Tower { x: cos * away, z: sin * away, width, height: tower_height(*size, p) }
        })
        .collect()
}

/// Radius grows with the cube root, compared with the biggest neighbour.
pub fn disc_radius(size: u64, biggest: u64, p: &LayoutParams) -> f32 {
    let share = size as f32 / biggest.max(1) as f32;
    (p.max_disc * share.cbrt()).clamp(p.min_disc, p.max_disc)
}

/// Puts discs on a ring. The first one is straight ahead (-z), the next ones go left and right of it
/// by turns, so the biggest folders are in view.
pub fn ring(sizes: &[u64], p: &LayoutParams) -> Vec<Disc> {
    let biggest = sizes.iter().copied().max().unwrap_or(0);
    let radii: Vec<f32> = sizes.iter().map(|s| disc_radius(*s, biggest, p)).collect();
    if radii.is_empty() {
        return Vec::new();
    }
    // order around the circle: ... 4 2 0 1 3 5 ...
    let mut order: Vec<usize> = (0..radii.len()).filter(|n| n % 2 == 0).rev().collect();
    let centre = order.len() - 1;
    order.extend((0..radii.len()).filter(|n| n % 2 == 1));
    let big = ring_radius(&radii, &order, p);
    let slack = (CIRCLE - total_angle(&radii, &order, big, p)).max(0.0) / order.len() as f32;
    // do not spread two or three folders over the whole circle
    let slack = slack.min(0.12);
    let mut angles = Vec::with_capacity(order.len());
    let mut at = 0.0f32;
    for (n, id) in order.iter().enumerate() {
        if n > 0 {
            at += between(radii[order[n - 1]], radii[*id], big, p) + slack;
        }
        angles.push(at);
    }
    let zero = angles[centre];
    let mut out = vec![Disc { x: 0.0, z: 0.0, radius: 0.0 }; radii.len()];
    for (angle, id) in angles.iter().zip(&order) {
        let (sin, cos) = (angle - zero).sin_cos();
        out[*id] = Disc { x: sin * big, z: -cos * big, radius: radii[*id] };
    }
    out
}

fn between(a: f32, b: f32, ring: f32, p: &LayoutParams) -> f32 {
    2.0 * ((a + b + p.gap) / (2.0 * ring)).min(1.0).asin()
}

fn total_angle(radii: &[f32], order: &[usize], ring: f32, p: &LayoutParams) -> f32 {
    if order.len() < 2 {
        return 0.0;
    }
    (0..order.len()).map(|n| between(radii[order[n]], radii[order[(n + 1) % order.len()]], ring, p)).sum()
}

fn ring_radius(radii: &[f32], order: &[usize], p: &LayoutParams) -> f32 {
    let around: f32 = radii.iter().map(|r| 2.0 * r + p.gap).sum();
    let mut low = p.min_ring.max(p.max_disc * 2.0 + p.gap);
    let mut high = low.max(around);
    if total_angle(radii, order, low, p) <= CIRCLE {
        return low;
    }
    for _ in 0..32 {
        let mid = (low + high) / 2.0;
        if total_angle(radii, order, mid, p) <= CIRCLE {
            high = mid;
        } else {
            low = mid;
        }
    }
    high * (1.0 + 0.01 / PI)
}

/// A place between the towers where a person can stand, as x, z and how far the nearest wall is.
/// Not at the border, you want to have towers all around you.
pub fn street(towers: &[Tower]) -> Option<(f32, f32, f32)> {
    const TRIES: usize = 400;
    let reach = towers.iter().map(|t| t.x.hypot(t.z)).fold(0.0, f32::max) * 0.62;
    let wall = |x: f32, z: f32| {
        let gap = |t: &Tower| (x - t.x).abs().max((z - t.z).abs()) - t.width * 0.5;
        towers.iter().map(gap).fold(f32::INFINITY, f32::min)
    };
    (0..TRIES)
        .map(|n| {
            let away = reach * (n as f32 / TRIES as f32).sqrt();
            let (sin, cos) = (n as f32 * GOLDEN_ANGLE + 0.5).sin_cos();
            (cos * away, sin * away)
        })
        .map(|(x, z)| (x, z, wall(x, z)))
        .filter(|place| place.2.is_finite() && place.2 > 0.0)
        .max_by(|a, b| a.2.total_cmp(&b.2))
}

/// First tower on the line, as index and distance. Origin and direction are in the space of the disc.
pub fn pick(towers: &[Tower], origin: [f32; 3], dir: [f32; 3]) -> Option<(usize, f32)> {
    let ok = origin.iter().chain(&dir).all(|v| v.is_finite()) && dir.iter().any(|v| *v != 0.0);
    if !ok {
        return None;
    }
    towers
        .iter()
        .enumerate()
        .filter_map(|(n, t)| {
            // a bit wider than drawn, thin towers are hard to hit with an unsteady hand
            let half = (t.width * 0.5).max(0.008) * 1.15;
            let low = [t.x - half, 0.0, t.z - half];
            let high = [t.x + half, t.height.max(0.02), t.z + half];
            hit_box(origin, dir, low, high).map(|d| (n, d))
        })
        .min_by(|a, b| a.1.total_cmp(&b.1))
}

/// The tower closest to a point, when that is not further than `reach`. For a hand that touches them.
pub fn touch(towers: &[Tower], point: [f32; 3], reach: f32) -> Option<usize> {
    if !point.iter().all(|v| v.is_finite()) || reach.is_nan() {
        return None;
    }
    let outside = |value: f32, middle: f32, half: f32| ((value - middle).abs() - half).max(0.0);
    towers
        .iter()
        .enumerate()
        .map(|(n, t)| {
            let (half, tall) = (t.width * 0.5, t.height * 0.5);
            let away = outside(point[0], t.x, half).hypot(outside(point[2], t.z, half));
            (n, away.hypot(outside(point[1], tall, tall)))
        })
        .filter(|(_, away)| *away <= reach)
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .map(|(n, _)| n)
}

fn hit_box(origin: [f32; 3], dir: [f32; 3], low: [f32; 3], high: [f32; 3]) -> Option<f32> {
    let (mut near, mut far) = (0.0f32, f32::INFINITY);
    for axis in 0..3 {
        if dir[axis].abs() < 1e-9 {
            if origin[axis] < low[axis] || origin[axis] > high[axis] {
                return None;
            }
            continue;
        }
        let a = (low[axis] - origin[axis]) / dir[axis];
        let b = (high[axis] - origin[axis]) / dir[axis];
        near = near.max(a.min(b));
        far = far.min(a.max(b));
    }
    (near <= far).then_some(near)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sizes(count: usize, seed: u64) -> Vec<u64> {
        let mut state = seed;
        let mut list: Vec<u64> = (0..count)
            .map(|_| {
                state = state.wrapping_mul(6_364_136_223_846_793_005).wrapping_add(1);
                1u64 << (state >> 59)
            })
            .collect();
        list.sort_unstable_by(|a, b| b.cmp(a));
        list
    }

    #[test]
    fn a_street_is_never_in_a_wall() {
        let p = LayoutParams::default();
        assert!(street(&[]).is_none());
        for (count, radius) in [(1usize, 0.6), (2, 0.7), (7, 0.8), (60, 1.2), (1500, 1.7), (4000, 1.7)] {
            let list = towers(&vec![1 << 30; count], radius, &p);
            let (x, z, room) = street(&list).unwrap();
            assert!(room > 0.005 && x.hypot(z) < radius, "{count}: {room}");
            for t in &list {
                let inside = (x - t.x).abs() < t.width * 0.5 && (z - t.z).abs() < t.width * 0.5;
                assert!(!inside, "{count}");
            }
        }
    }

    #[test]
    fn discs_never_overlap() {
        let p = LayoutParams::default();
        for count in [1, 2, 3, 7, 14, 40, 48, 200] {
            for seed in 0..40 {
                let discs = ring(&sizes(count, seed), &p);
                assert_eq!(discs.len(), count);
                for (n, a) in discs.iter().enumerate() {
                    for b in &discs[n + 1..] {
                        let apart = (a.x - b.x).hypot(a.z - b.z);
                        assert!(apart > a.radius + b.radius, "{count} discs, seed {seed}");
                    }
                }
            }
        }
        assert!(ring(&[], &p).is_empty());
    }

    #[test]
    fn a_hand_finds_the_nearest_tower() {
        let tower = |x: f32| Tower { x, z: 0.0, width: 0.1, height: 0.5 };
        let list = [tower(0.0), tower(0.3)];
        assert_eq!(touch(&list, [0.0, 0.2, 0.0], 0.02), Some(0));
        assert_eq!(touch(&list, [0.24, 0.2, 0.0], 0.02), Some(1));
        assert_eq!(touch(&list, [0.3, 0.51, 0.0], 0.02), Some(1));
        assert_eq!(touch(&list, [0.15, 0.2, 0.0], 0.02), None);
        assert_eq!(touch(&list, [f32::NAN, 0.0, 0.0], 1.0), None);
        assert_eq!(touch(&list, [0.0; 3], f32::NAN), None);
    }

    #[test]
    fn biggest_is_straight_ahead() {
        let discs = ring(&[900, 800, 10], &LayoutParams::default());
        assert!(discs[0].x.abs() < 1e-4 && discs[0].z < 0.0);
        assert_eq!(discs, ring(&[900, 800, 10], &LayoutParams::default()));
    }

    #[test]
    fn towers_stay_on_the_disc_and_apart() {
        let p = LayoutParams::default();
        for count in [1usize, 2, 10, 300, 2000] {
            let list = towers(&sizes(count, 3), 1.0, &p);
            for (n, t) in list.iter().enumerate() {
                assert!(t.x.hypot(t.z) + t.width * 0.71 <= 1.0, "{count}");
                assert!(t.height >= p.min_height && t.height <= p.max_height);
                for o in &list[n + 1..list.len().min(n + 60)] {
                    assert!((t.x - o.x).abs().max((t.z - o.z).abs()) > t.width * 0.98, "{count}");
                }
            }
        }
        assert!(tower_height(u64::MAX, &p) <= p.max_height && tower_height(0, &p) >= p.min_height);
    }

    #[test]
    fn picks_the_nearest() {
        let list =
            [Tower { x: 0.0, z: 0.0, width: 0.1, height: 1.0 }, Tower { x: 0.0, z: -1.0, width: 0.1, height: 1.0 }];
        let (n, d) = pick(&list, [0.0, 0.5, 2.0], [0.0, 0.0, -1.0]).unwrap();
        assert!(n == 0 && (d - 1.94).abs() < 0.01);
        assert_eq!(pick(&list, [0.0, 0.5, -3.0], [0.0, 0.0, 1.0]).unwrap().0, 1);
        assert!(pick(&list, [0.0, 0.5, 2.0], [0.0, 1.0, 0.0]).is_none());
        assert!(pick(&list, [0.0, 0.5, 2.0], [0.0; 3]).is_none());
        assert!(pick(&list, [f32::NAN, 0.5, 2.0], [0.0, 0.0, -1.0]).is_none());
    }
}
