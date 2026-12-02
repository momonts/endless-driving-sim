use crate::road::{CENTER, Key, Kind, RoadStencil, SIDE, fraction, sample};

const REGION: i64 = 10;
const HILL_SPAN: i64 = 6;

pub fn region(seed: u64, key: Key) -> Kind {
    let cell = Key(key.0.div_euclid(REGION), key.1.div_euclid(REGION));
    let local = [key.0.rem_euclid(REGION), key.1.rem_euclid(REGION)];
    let mut distance = i64::MAX;
    for dz in -1..=1 {
        for dx in -1..=1 {
            let Some(neighbor) = cell.offset(dx, dz) else {
                continue;
            };
            let hash = sample(seed, neighbor, 70);
            let x = local[0] - (dx * REGION + 4 + (hash % 3) as i64);
            let z = local[1] - (dz * REGION + 4 + (hash.rotate_left(21) % 3) as i64);
            distance = distance.min(x * x + z * z);
        }
    }
    match distance {
        0..=6 => Kind::City,
        7..=22 => Kind::Suburban,
        _ => Kind::Country,
    }
}

pub fn height_at(seed: u64, key: Key, x: f32, z: f32) -> f32 {
    const CELL: f32 = 16.0;
    if !x.is_finite() || !z.is_finite() {
        return 0.0;
    }
    let x0 = (x / CELL).floor() * CELL;
    let z0 = (z / CELL).floor() * CELL;
    let u = (x - x0) / CELL;
    let v = (z - z0) / CELL;
    let b = height_field(seed, key, x0 + CELL, z0);
    let c = height_field(seed, key, x0, z0 + CELL);
    if u + v <= 1.0 {
        let a = height_field(seed, key, x0, z0);
        a + (b - a) * u + (c - a) * v
    } else {
        let d = height_field(seed, key, x0 + CELL, z0 + CELL);
        d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)
    }
}

fn height_field(seed: u64, key: Key, x: f32, z: f32) -> f32 {
    fn terms(index: i64, at: f32) -> (i64, f32) {
        let cell = index.div_euclid(HILL_SPAN);
        let weight = (index.rem_euclid(HILL_SPAN) as f32 + at / SIDE) / HILL_SPAN as f32;
        let adjust = weight.floor();
        let t = weight - adjust;
        (cell.saturating_add(adjust as i64), t * t * (3.0 - 2.0 * t))
    }
    let ((i, dx), (j, dz)) = (terms(key.0, x), terms(key.1, z));
    let height = |i, j| (fraction(sample(seed, Key(i, j), 69)) - 0.5) * 13.0;
    let east = i.saturating_add(1);
    let south = j.saturating_add(1);
    let north = height(i, j) * (1.0 - dx) + height(east, j) * dx;
    let south = height(i, south) * (1.0 - dx) + height(east, south) * dx;
    north * (1.0 - dz) + south * dz
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Parcel {
    pub kind: i32,
    pub position: [f32; 3],
    pub size: [f32; 3],
    pub color: f32,
}

pub fn parcels(seed: u64, key: Key, kind: Kind, layout: &RoadStencil) -> Vec<Parcel> {
    let mut plots = Vec::new();
    let (step, start) = match kind {
        Kind::City => (16, 10),
        Kind::Suburban => (22, 13),
        _ => (28, 15),
    };
    for z in (start..119).step_by(step) {
        for x in (start..119).step_by(step) {
            let hash = sample(seed, key, 330 + (x + z * 128) as u64);
            let r = |offset: u32| fraction(hash.rotate_left(offset));
            let x = x as f32 + (r(0) - 0.5) * 3.0;
            let z = z as f32 + (r(13) - 0.5) * 3.0;
            let variant = r(25);
            let (class, width, height, depth) = match kind {
                Kind::City if variant > 0.22 => (
                    0,
                    8.0 + r(7) * 5.0,
                    7.0 + r(42).powi(2) * 26.0,
                    7.5 + r(46) * 5.0,
                ),
                Kind::Suburban if variant > 0.33 => {
                    (1, 7.0 + r(7) * 3.4, 3.1 + r(39) * 2.8, 7.2 + r(46) * 5.0)
                }
                Kind::Country if variant > 0.78 => (2, 11.0, 4.5 + r(40) * 2.2, 12.0),
                Kind::Country if variant < 0.40 => (5, 21.0, 0.08, 19.0),
                _ if variant > 0.12 => (
                    if r(15) > 0.48 { 3 } else { 4 },
                    2.5 + r(7) * 2.7,
                    3.1 + r(39) * 5.0,
                    2.5 + r(46) * 2.7,
                ),
                _ => continue,
            };
            let padding = if class < 3 { 2.25 } else { 1.15 };
            let points = [-0.5, 0.0, 0.5];
            if points.iter().any(|dx| {
                points
                    .iter()
                    .any(|dz| layout.contains(x + dx * width, z + dz * depth, padding))
            }) {
                continue;
            }
            let y = height_at(seed, key, x, z);
            plots.push(Parcel {
                kind: class,
                position: [x, y, z],
                size: [width, height, depth],
                color: r(32),
            });
        }
    }
    // Use small freestanding trees in vegetation strips beside the road center.
    if kind != Kind::City {
        for z in [25.0, 48.0, 81.0, 103.0] {
            for x in [CENTER - 12.0, CENTER + 12.0] {
                let hash = sample(seed, key, 32000 + (x + z * SIDE) as u64);
                if hash.is_multiple_of(4) && !layout.contains(x, z, 4.0) {
                    plots.push(Parcel {
                        kind: 3,
                        position: [x, height_at(seed, key, x, z), z],
                        size: [3.0, 4.3 + fraction(hash) * 2.0, 3.0],
                        color: fraction(hash),
                    });
                }
            }
        }
    }
    plots
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::road::{self, edge, spawn_at};
    use std::collections::{BTreeSet, VecDeque};

    #[test]
    fn connected_backbone_and_three_regions_plus_highways_in_seed_corpus() {
        for seed in [0, 1, 917, 2463534242, u64::MAX] {
            let valid = |key: Key| (-10..=10).contains(&key.0) && (-10..=10).contains(&key.1);
            let mut reached = BTreeSet::from([Key(0, 0)]);
            let mut pending = VecDeque::from([Key(0, 0)]);
            let mut found = [false; 4];
            while let Some(key) = pending.pop_front() {
                found[region(seed, key) as usize] = true;
                for dir in 0..4 {
                    if let Some(link) = edge(seed, key, dir) {
                        if link.kind == Kind::Highway {
                            found[3] = true;
                        }
                        let next = link.to();
                        if valid(next) && reached.insert(next) {
                            pending.push_back(next);
                        }
                        assert!(link.kind.speed() >= 12.0);
                    }
                }
            }
            assert!(found.into_iter().all(|item| item));
            for x in -9..=9 {
                for z in -9..=9 {
                    let key = Key(x, z);
                    if (0..4).any(|dir| spawn_at(seed, key, dir).is_some()) {
                        assert!(reached.contains(&key), "disconnected road at {key:?}");
                    }
                }
            }
        }
    }

    #[test]
    fn terrain_is_continuous_at_region_seams_and_revisits_are_order_independent() {
        for seed in [0, 917, u64::MAX] {
            for key in [Key(-7, -1), Key(-1, -6), Key(0, 0), Key(7, 9)] {
                for step in 0..=32 {
                    let at = step as f32 * 4.0;
                    let east = key.neighbor(1).unwrap();
                    let south = key.neighbor(2).unwrap();
                    assert!(
                        (height_at(seed, key, SIDE, at) - height_at(seed, east, 0.0, at)).abs()
                            < 0.0001
                    );
                    assert!(
                        (height_at(seed, key, at, SIDE) - height_at(seed, south, at, 0.0)).abs()
                            < 0.0001
                    );
                }
                let initial = road::chunk(seed, key);
                let _other = road::chunk(seed, key.neighbor(3).unwrap());
                let revisit = road::chunk(seed, key);
                assert_eq!(initial, revisit);
                for parcel in initial.parcels.into_iter().filter(|p| p.kind < 3) {
                    for dx in [-0.5, 0.0, 0.5] {
                        for dz in [-0.5, 0.0, 0.5] {
                            assert!(!road::drivable_at(
                                seed,
                                key,
                                parcel.position[0] + dx * parcel.size[0],
                                parcel.position[2] + dz * parcel.size[2],
                                0.8
                            ));
                        }
                    }
                }
            }
        }
    }
}
