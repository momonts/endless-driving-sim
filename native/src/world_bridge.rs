use crate::road::{self, Chunk, Key, Kind, RoadStencil};
use crate::stream::Stream;
use godot::prelude::*;
use std::cell::RefCell;

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct DrivingWorld {
    seed: u64,
    worker: Option<Stream>,
    surface: RefCell<Option<(Key, RoadStencil)>>,
}

#[godot_api]
impl DrivingWorld {
    #[func]
    fn configure(&mut self, seed: i64) {
        self.worker.take();
        self.surface.get_mut().take();
        self.seed = seed as u64;
    }

    #[func]
    fn start_stream(&mut self) {
        self.worker = Some(Stream::start(self.seed));
    }

    #[func]
    fn cancel_stream(&mut self) {
        self.worker.take();
    }

    #[func]
    fn queue_chunk(&self, x: i64, z: i64) -> bool {
        self.worker
            .as_ref()
            .is_some_and(|worker| worker.queue(Key(x, z)))
    }

    #[func]
    fn take_chunk(&self) -> VarDictionary {
        self.worker
            .as_ref()
            .and_then(Stream::take)
            .map(pack)
            .unwrap_or_default()
    }

    #[func]
    fn generator_version(&self) -> i32 {
        road::VERSION
    }

    #[func]
    fn build_chunk(&self, x: i64, z: i64) -> VarDictionary {
        pack(road::chunk(self.seed, Key(x, z)))
    }

    #[func]
    fn grip_at(&self, x: i64, z: i64, local: Vector3) -> f32 {
        let key = Key(x, z);
        let mut cached = self.surface.borrow_mut();
        if cached.as_ref().is_none_or(|(last, _)| *last != key) {
            *cached = Some((key, RoadStencil::new(self.seed, key)));
        }
        if cached.as_ref().unwrap().1.contains(local.x, local.z, 0.04) {
            1.0
        } else {
            0.67
        }
    }

    #[func]
    fn spawn_for(&self, x: i64, z: i64, wanted: i32) -> VarDictionary {
        let area = Key(x, z);
        for radius in 0i64..=20 {
            for dx in -radius..=radius {
                for dz in -radius..=radius {
                    if dx.abs().max(dz.abs()) != radius {
                        continue;
                    }
                    let Some(key) = area.offset(dx, dz) else {
                        continue;
                    };
                    let kind = road::region_kind(self.seed, key);
                    for dir in 0..4 {
                        if let Some((point, yaw, road_kind)) = road::spawn_at(self.seed, key, dir) {
                            let mode = if road_kind == Kind::Highway {
                                road_kind
                            } else {
                                kind
                            };
                            if wanted < 0 || mode as i32 == wanted {
                                return spawn_dict(key, point, yaw, mode);
                            }
                        }
                    }
                }
            }
        }
        VarDictionary::new()
    }

    #[func]
    fn lane_ahead(&self, x: i64, z: i64, local: Vector3, dir: i32, look: f32) -> Vector3 {
        let direction = dir.rem_euclid(4) as usize;
        let [dx, dz] = road::DIRS[direction];
        let movement = Vector3::new(dx as f32, 0.0, dz as f32);
        let ahead = local + movement * look.clamp(2.0, 31.0);
        let key = Key(x, z);
        let along = (ahead.x - road::CENTER) * dx as f32 + (ahead.z - road::CENTER) * dz as f32;
        let step = (along / road::SIDE).floor() as i64;
        let Some(start) = key.offset(dx * step, dz * step) else {
            return ahead;
        };
        let Some(leg) = road::edge(self.seed, start, direction) else {
            return ahead;
        };
        let [px, pz] = leg.lane(along.rem_euclid(road::SIDE), 0.0);
        let height = road::terrain_height(self.seed, start, px, pz);
        Vector3::new(
            px + (dx * step) as f32 * road::SIDE,
            height,
            pz + (dz * step) as f32 * road::SIDE,
        )
    }

    #[func]
    fn height_at(&self, x: i64, z: i64, at: Vector3) -> f32 {
        road::terrain_height(self.seed, Key(x, z), at.x, at.z)
    }
}

fn spawn_dict(key: Key, [x, y, z]: [f32; 3], yaw: f32, mode: Kind) -> VarDictionary {
    let mut detail = VarDictionary::new();
    detail.set("x", key.0);
    detail.set("z", key.1);
    detail.set("position", Vector3::new(x, y, z));
    detail.set("yaw", yaw);
    detail.set("kind", mode as i32);
    detail
}

fn vertices(points: Vec<[f32; 3]>) -> Variant {
    let data: Vec<_> = points
        .into_iter()
        .map(|[x, y, z]| Vector3::new(x, y, z))
        .collect();
    PackedVector3Array::from(data.as_slice()).to_variant()
}

fn pack(data: Chunk) -> VarDictionary {
    let mut result = VarDictionary::new();
    result.set("x", data.key.0);
    result.set("z", data.key.1);
    result.set("kind", data.kind as i32);
    result.set("signals", data.signals);
    result.set("arms", &PackedInt32Array::from(&data.arms[..]).to_variant());
    result.set("pad", data.pad);
    let plots: Vec<f32> = data
        .parcels
        .into_iter()
        .flat_map(|plot| {
            let [x, y, z] = plot.position;
            let [width, height, depth] = plot.size;
            [plot.kind as f32, x, y, z, width, height, depth, plot.color]
        })
        .collect();
    result.set(
        "parcels",
        &PackedFloat32Array::from(plots.as_slice()).to_variant(),
    );
    result.set("ground", &vertices(data.ground));
    result.set("road", &vertices(data.road));
    result.set("markings", &vertices(data.markings));
    result
}
