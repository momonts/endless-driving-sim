use std::f32::consts::PI;

pub const SIDE: f32 = 128.0;
pub const CENTER: f32 = SIDE * 0.5;
pub const LANE_WIDTH: f32 = 3.25;
pub const VERSION: i32 = 1;
pub const DIRS: [[i64; 2]; 4] = [[0, -1], [1, 0], [0, 1], [-1, 0]];

#[derive(Clone, Copy, Debug, Eq, PartialEq, Hash, Ord, PartialOrd)]
pub struct Key(pub i64, pub i64);

impl Key {
    pub fn offset(self, x: i64, z: i64) -> Option<Self> {
        Some(Self(self.0.checked_add(x)?, self.1.checked_add(z)?))
    }

    pub fn neighbor(self, direction: usize) -> Option<Self> {
        let [x, z] = DIRS[direction];
        self.offset(x, z)
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
#[repr(i32)]
pub enum Kind {
    City = 0,
    Suburban = 1,
    Country = 2,
    Highway = 3,
}

impl Kind {
    pub fn speed(self) -> f32 {
        match self {
            Self::City => 13.89,
            Self::Suburban => 12.50,
            Self::Country => 18.05,
            Self::Highway => 27.78,
        }
    }
}

pub fn mix(mut value: u64) -> u64 {
    value = (value ^ (value >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    value = (value ^ (value >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    value ^ (value >> 31)
}

pub fn sample(seed: u64, key: Key, domain: u64) -> u64 {
    mix(seed
        ^ mix(key.0 as u64)
        ^ mix(key.1 as u64).rotate_left(27)
        ^ mix(domain)
        ^ mix(VERSION as u64))
}

pub fn fraction(bits: u64) -> f32 {
    (bits >> 40) as f32 / (1_u32 << 24) as f32
}

#[derive(Clone, Copy, Debug)]
pub struct Edge {
    pub from: Key,
    pub direction: usize,
    pub kind: Kind,
    pub bow: f32,
}

impl Edge {
    pub fn to(self) -> Key {
        self.from
            .neighbor(self.direction)
            .expect("edge endpoints were validated")
    }

    pub fn lanes(self) -> usize {
        if self.kind == Kind::Highway { 2 } else { 1 }
    }

    pub fn half_width(self) -> f32 {
        self.lanes() as f32 * LANE_WIDTH + 0.68
    }

    pub fn point(self, along: f32, right: f32) -> [f32; 2] {
        let [x, z] = DIRS[self.direction].map(|n| n as f32);
        let progress = ((along - 19.0) / (SIDE - 38.0)).clamp(0.0, 1.0);
        let curve = self.bow * (PI * progress).sin().powi(2);
        let slope = self.bow * (2.0 * PI * progress).sin() * PI / (SIDE - 38.0);
        let [cx, cz] = if x == 0.0 { [1.0, 0.0] } else { [0.0, 1.0] };
        let dx = x + cx * slope;
        let dz = z + cz * slope;
        let length = dx.hypot(dz);
        [
            CENTER + along * x + curve * cx - dz / length * right,
            CENTER + along * z + curve * cz + dx / length * right,
        ]
    }

    pub fn lane(self, along: f32, lane: f32) -> [f32; 2] {
        self.point(along, LANE_WIDTH * (lane + 0.5))
    }

    pub fn along(self, x: f32, z: f32) -> f32 {
        let [dx, dz] = DIRS[self.direction].map(|n| n as f32);
        (x - CENTER) * dx + (z - CENTER) * dz
    }
}

pub use crate::land::{height_at as terrain_height, region as region_kind};

pub fn edge(seed: u64, from: Key, direction: usize) -> Option<Edge> {
    let to = from.neighbor(direction)?;
    let anchor = from.min(to);
    let horizontal = direction % 2 == 1;
    let primary = if horizontal {
        anchor.1 % 8 == 0
    } else {
        anchor.0 % 8 == 0
    };
    let from_kind = region_kind(seed, from);
    let to_kind = region_kind(seed, to);
    let kind = if primary {
        Kind::Highway
    } else if from_kind == Kind::City || to_kind == Kind::City {
        Kind::City
    } else if from_kind == Kind::Suburban || to_kind == Kind::Suburban {
        Kind::Suburban
    } else {
        Kind::Country
    };
    let bits = sample(seed, anchor, if horizontal { 31 } else { 32 });
    let spine = if horizontal {
        anchor.1 % 2 == 0
    } else {
        anchor.0 % 2 == 0
    };
    let sparse = match kind {
        Kind::City => false,
        Kind::Suburban => bits % 5 >= 3,
        _ => !bits.is_multiple_of(13),
    };
    if !spine && !primary && sparse {
        return None;
    }

    let amplitude = match kind {
        Kind::City => 0.9,
        Kind::Suburban => 3.5,
        Kind::Country => 8.0,
        Kind::Highway => 2.0,
    };
    let bow = (fraction(bits) - 0.5) * 2.0 * amplitude;
    Some(Edge {
        from,
        direction,
        kind,
        bow,
    })
}

pub fn junction_radius(seed: u64, key: Key) -> f32 {
    (0..4)
        .filter_map(|direction| edge(seed, key, direction))
        .map(Edge::half_width)
        .fold(0.0, f32::max)
        + 2.1
}

pub struct RoadStencil {
    edges: [Option<Edge>; 4],
    radius: f32,
}

impl RoadStencil {
    pub fn new(seed: u64, key: Key) -> Self {
        let edges = std::array::from_fn(|direction| edge(seed, key, direction));
        let radius = edges
            .iter()
            .flatten()
            .copied()
            .map(Edge::half_width)
            .fold(0.0, f32::max)
            + 2.1;
        Self { edges, radius }
    }

    pub fn contains(&self, x: f32, z: f32, margin: f32) -> bool {
        let pad = self.radius + margin;
        if self.edges.iter().any(Option::is_some)
            && (x - CENTER).abs() <= pad
            && (z - CENTER).abs() <= pad
        {
            return true;
        }
        self.edges.iter().flatten().any(|road| {
            let along = road.along(x, z);
            if along < self.radius - 0.1 {
                return false;
            }
            let [cx, cz] = road.point(along, 0.0);
            (cx - x).hypot(cz - z) < road.half_width() + margin
        })
    }
}

#[cfg(test)]
pub fn drivable_at(seed: u64, key: Key, x: f32, z: f32, margin: f32) -> bool {
    RoadStencil::new(seed, key).contains(x, z, margin)
}

#[derive(Debug, PartialEq)]
pub struct Chunk {
    pub key: Key,
    pub kind: Kind,
    pub ground: Vec<[f32; 3]>,
    pub road: Vec<[f32; 3]>,
    pub markings: Vec<[f32; 3]>,
    pub signals: bool,
    pub parcels: Vec<crate::land::Parcel>,
    pub arms: [i32; 4],
    pub pad: f32,
}

pub fn chunk(seed: u64, key: Key) -> Chunk {
    let kind = region_kind(seed, key);
    let mut ground = Vec::new();
    let mut road = Vec::new();
    let mut markings = Vec::new();
    let vertex =
        |p: [f32; 2], layer: f32| [p[0], terrain_height(seed, key, p[0], p[1]) + layer, p[1]];
    for z in 0..8 {
        for x in 0..8 {
            let x = x as f32 * 16.0;
            let z = z as f32 * 16.0;
            quad(
                &mut ground,
                [
                    vertex([x, z], 0.0),
                    vertex([x + 16.0, z], 0.0),
                    vertex([x, z + 16.0], 0.0),
                    vertex([x + 16.0, z + 16.0], 0.0),
                ],
            );
        }
    }
    let layout = RoadStencil::new(seed, key);
    let radius = layout.radius;
    if layout.edges.iter().any(Option::is_some) {
        for z in 0..5 {
            for x in 0..5 {
                let step = radius * 2.0 / 5.0;
                let x = CENTER - radius + x as f32 * step;
                let z = CENTER - radius + z as f32 * step;
                quad(
                    &mut road,
                    [
                        vertex([x, z], 0.043),
                        vertex([x + step, z], 0.043),
                        vertex([x, z + step], 0.043),
                        vertex([x + step, z + step], 0.043),
                    ],
                );
            }
        }
    }
    for arm in layout.edges.iter().flatten().copied() {
        let right = arm.half_width();
        let segments = ((CENTER - radius) / 3.5).ceil() as i32;
        for segment in 0..segments {
            let along = radius + (CENTER - radius) * segment as f32 / segments as f32;
            let end = radius + (CENTER - radius) * (segment + 1) as f32 / segments as f32;
            strip(
                &mut road,
                arm,
                [along, end],
                [-right, right],
                0.043,
                &vertex,
            );
            for side in [-1.0, 1.0] {
                let line = side * (right - 0.37);
                strip(
                    &mut markings,
                    arm,
                    [along, end],
                    [line - 0.057, line + 0.057],
                    0.062,
                    &vertex,
                );
            }
        }
        for dash in 0..7 {
            let along = radius + 2.0 + dash as f32 * 8.0;
            let end = (along + 3.5).min(CENTER - 0.20);
            if along < end {
                for lane in (1..arm.lanes())
                    .flat_map(|lane| [lane as f32, -(lane as f32)])
                    .chain([0.0])
                {
                    let centerline = lane * LANE_WIDTH;
                    strip(
                        &mut markings,
                        arm,
                        [along, end],
                        [centerline - 0.078, centerline + 0.078],
                        0.062,
                        &vertex,
                    );
                }
            }
        }
        if kind == Kind::City {
            strip(
                &mut markings,
                arm,
                [radius + 0.68, radius + 0.84],
                [0.16, right - 0.40],
                0.062,
                &vertex,
            );
        }
    }
    Chunk {
        key,
        kind,
        ground,
        road,
        markings,
        signals: kind == Kind::City,
        parcels: crate::land::parcels(seed, key, kind, &layout),
        arms: layout
            .edges
            .map(|road| road.map_or(-1, |edge| edge.kind as i32)),
        pad: radius,
    }
}

fn quad(out: &mut Vec<[f32; 3]>, [a, b, c, d]: [[f32; 3]; 4]) {
    out.extend([a, b, c, b, d, c]);
}

fn strip(
    out: &mut Vec<[f32; 3]>,
    arm: Edge,
    [start, end]: [f32; 2],
    [left, right]: [f32; 2],
    layer: f32,
    vertex: &impl Fn([f32; 2], f32) -> [f32; 3],
) {
    quad(
        out,
        [
            vertex(arm.point(start, left), layer),
            vertex(arm.point(end, left), layer),
            vertex(arm.point(start, right), layer),
            vertex(arm.point(end, right), layer),
        ],
    );
}

pub fn spawn_at(seed: u64, key: Key, direction: usize) -> Option<([f32; 3], f32, Kind)> {
    let road = edge(seed, key, direction)?;
    let along = 30.0;
    let [x, z] = road.lane(along, 0.0);
    let [nx, nz] = road.lane(along + 0.4, 0.0);
    Some((
        [x, terrain_height(seed, key, x, z), z],
        (x - nx).atan2(z - nz),
        road.kind,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn neighboring_lanes_match_at_seam_in_both_directions() {
        for seed in [0, 42, u64::MAX] {
            for x in -6..=6 {
                for z in -6..=6 {
                    let from = Key(x, z);
                    for (direction, &[dx, dz]) in DIRS.iter().enumerate() {
                        let Some(a) = edge(seed, from, direction) else {
                            continue;
                        };
                        let b = edge(seed, a.to(), (direction + 2) % 4).unwrap();
                        assert_eq!(a.kind, b.kind);
                        assert_eq!(a.bow, b.bow);
                        for side in [-a.half_width(), -1.625, 0.0, 1.625, a.half_width()] {
                            let [ax, az] = a.point(CENTER, side);
                            let [bx, bz] = b.point(CENTER, -side);
                            assert!((ax - bx - dx as f32 * SIDE).abs() < 0.001);
                            assert!((az - bz - dz as f32 * SIDE).abs() < 0.001);
                            let fa = a.point(CENTER - 0.5, side);
                            let fb = b.point(CENTER - 0.5, -side);
                            assert!((ax - fa[0] + bx - fb[0]).abs() < 0.02);
                            assert!((az - fa[1] + bz - fb[1]).abs() < 0.02);
                        }
                    }
                }
            }
        }
    }

    #[test]
    fn lane_centers_are_right_hand_and_inside_pavement() {
        for key in [Key(0, 0), Key(-3, 4), Key(3, -6)] {
            for dir in 0..4 {
                let Some(road) = edge(42, key, dir) else {
                    continue;
                };
                assert!(road.kind.speed() > 10.0);
                for m in 14..=64 {
                    for lane in 0..road.lanes() {
                        let [x, z] = road.lane(m as f32, lane as f32);
                        assert!(drivable_at(42, key, x, z, 0.0));
                    }
                }
            }
        }
        assert!(edge(0, Key(i64::MAX, 0), 1).is_none());
    }
}
