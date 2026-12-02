use crate::road::{
    self, CENTER, DIRS, Edge, Key, Kind, SIDE, edge, fraction, junction_radius, sample,
};
use std::collections::{HashMap, HashSet};

#[derive(Clone, Copy, Debug)]
pub struct Position {
    pub key: Key,
    pub x: f32,
    pub z: f32,
}

impl Position {
    pub fn local(self, origin: Key) -> [f32; 2] {
        [
            self.x + self.key.0.saturating_sub(origin.0) as f32 * SIDE,
            self.z + self.key.1.saturating_sub(origin.1) as f32 * SIDE,
        ]
    }

    pub fn normal(self) -> Self {
        let dx = (self.x / SIDE).floor() as i64;
        let dz = (self.z / SIDE).floor() as i64;
        Self {
            key: self.key.offset(dx, dz).unwrap_or(self.key),
            x: self.x.rem_euclid(SIDE),
            z: self.z.rem_euclid(SIDE),
        }
    }

    fn delta(self, other: Self) -> [f32; 2] {
        let [x, z] = self.local(other.key);
        [x - other.x, z - other.z]
    }

    fn distance(self, other: Self) -> f32 {
        let [x, z] = self.delta(other);
        x.hypot(z)
    }
}

#[derive(Clone, Copy, Debug)]
struct Leg {
    road: Edge,
    lane: usize,
    enter: f32,
    exit: f32,
}

#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
struct Lane(Key, usize, usize);

impl Leg {
    fn new(seed: u64, from: Key, direction: usize, lane: usize) -> Option<Self> {
        let road = edge(seed, from, direction)?;
        Some(Self {
            road,
            lane: lane.min(road.lanes() - 1),
            enter: junction_radius(seed, from),
            exit: SIDE - junction_radius(seed, road.to()),
        })
    }

    fn key(self) -> Lane {
        Lane(self.road.from, self.road.direction, self.lane)
    }

    fn at(self, distance: f32, lane: f32) -> Position {
        let [x, z] = self.road.lane(distance, lane);
        Position {
            key: self.road.from,
            x,
            z,
        }
    }

    fn yaw(self, distance: f32, lane: f32) -> f32 {
        let a = self.at(distance - 0.21, lane);
        let b = self.at(distance + 0.21, lane);
        let [x, z] = a.delta(b);
        x.atan2(z)
    }
}

#[derive(Clone)]
struct Connector {
    junction: Key,
    to: Leg,
    controls: [[f32; 2]; 4],
    distances: [f32; 13],
    position: f32,
    indicator: i32,
}

impl Connector {
    fn new(from: Leg, to: Leg) -> Self {
        let junction = from.road.to();
        let start = from.at(from.exit, from.lane as f32).local(junction);
        let end = to.at(to.enter, to.lane as f32).local(junction);
        let [ix, iz] = DIRS[from.road.direction].map(|v| v as f32);
        let [ox, oz] = DIRS[to.road.direction].map(|v| v as f32);
        let movement = (to.road.direction + 4 - from.road.direction) % 4;
        let radius = (SIDE - from.exit).min(to.enter);
        let handle = if movement == 2 {
            radius * 1.40
        } else {
            radius * 0.82
        };
        let control = [
            start,
            [start[0] + ix * handle, start[1] + iz * handle],
            [end[0] - ox * handle, end[1] - oz * handle],
            end,
        ];
        let mut previous = start;
        let mut distances = [0.0; 13];
        for i in 1..distances.len() {
            let point = cubic(control, i as f32 / 12.0);
            distances[i] =
                distances[i - 1] + (point[0] - previous[0]).hypot(point[1] - previous[1]);
            previous = point;
        }
        Self {
            junction,
            to,
            controls: control,
            distances,
            position: 0.0,
            indicator: match movement {
                1 => 1,
                2 | 3 => -1,
                _ => 0,
            },
        }
    }

    fn length(&self) -> f32 {
        self.distances[12]
    }

    fn at(&self) -> (Position, f32) {
        let upper = self
            .distances
            .partition_point(|distance| *distance < self.position)
            .clamp(1, 12);
        let lower = upper - 1;
        let t = (lower as f32
            + ((self.position - self.distances[lower])
                / (self.distances[upper] - self.distances[lower]).max(0.001))
            .clamp(0.0, 1.0))
            / 12.0;
        let [x, z] = cubic(self.controls, t);
        let [ax, az] = cubic(self.controls, (t - 0.006).max(0.0));
        let [bx, bz] = cubic(self.controls, (t + 0.006).min(1.0));
        (
            Position {
                key: self.junction,
                x,
                z,
            },
            (ax - bx).atan2(az - bz),
        )
    }
}

fn cubic(points: [[f32; 2]; 4], t: f32) -> [f32; 2] {
    let s = 1.0 - t;
    let weights = [s * s * s, 3.0 * s * s * t, 3.0 * s * t * t, t * t * t];
    std::array::from_fn(|axis| (0..4).map(|i| points[i][axis] * weights[i]).sum())
}

struct Agent {
    id: i32,
    leg: Leg,
    distance: f32,
    speed: f32,
    braking: bool,
    lane_offset: f32,
    lane_from: usize,
    next: Option<Leg>,
    connection: Option<Connector>,
    blocked_time: f32,
    color: f32,
}

impl Agent {
    fn pose(&self) -> (Position, f32) {
        self.connection.as_ref().map_or_else(
            || {
                (
                    self.leg.at(self.distance, self.lane_offset),
                    self.leg.yaw(self.distance, self.lane_offset),
                )
            },
            Connector::at,
        )
    }

    fn indicator(&self) -> i32 {
        if let Some(turn) = &self.connection {
            return turn.indicator;
        }
        let lane_change = (self.leg.lane as f32 - self.lane_offset).signum() as i32;
        if (self.leg.lane as f32 - self.lane_offset).abs() > 0.02 {
            return lane_change;
        }
        if let Some(leg) = self.next.filter(|_| self.leg.exit - self.distance < 16.0) {
            match (leg.road.direction + 4 - self.leg.road.direction) % 4 {
                1 => return 1,
                2 | 3 => return -1,
                _ => {}
            }
        }
        0
    }
}

#[derive(Clone, Copy)]
struct Occupant {
    id: i32,
    position: f32,
    speed: f32,
}

type Occupancy = HashMap<Lane, Vec<Occupant>>;

pub struct State {
    pub id: i32,
    pub position: Position,
    pub yaw: f32,
    pub speed: f32,
    pub brake: bool,
    pub turn: i32,
    pub color: f32,
}

pub struct Traffic {
    pub seed: u64,
    pub elapsed: f32,
    agents: Vec<Agent>,
    next_id: i32,
    spawn_counter: u64,
    spawn_timer: f32,
    started: bool,
}

impl Traffic {
    pub fn new(seed: u64) -> Self {
        Self {
            seed,
            elapsed: 0.0,
            agents: vec![],
            next_id: 1,
            spawn_counter: 0,
            spawn_timer: 0.0,
            started: false,
        }
    }

    pub fn states(&self) -> impl Iterator<Item = State> + '_ {
        self.agents.iter().map(|agent| {
            let (position, yaw) = agent.pose();
            State {
                id: agent.id,
                position,
                yaw,
                speed: agent.speed,
                brake: agent.braking,
                turn: agent.indicator(),
                color: agent.color,
            }
        })
    }

    pub fn tick(&mut self, dt: f32, input: DriveArea, blocked: &[i32]) {
        let dt = dt.clamp(1.0 / 120.0, 0.1);
        self.elapsed += dt;
        let player = input.position.normal();
        if input.density <= 0.0 {
            self.agents.clear();
            self.started = false;
            return;
        }
        let seed = self.seed;
        let elapsed = self.elapsed;
        self.agents
            .retain(|agent| agent.pose().0.distance(player) < 610.0);
        let mut occupancy = self.occupancy(player, input.speed);
        let mut busy: HashSet<Key> = self
            .agents
            .iter()
            .filter_map(|a| a.connection.as_ref().map(|turn| turn.junction))
            .collect();
        for agent in &mut self.agents {
            update_agent(
                seed,
                elapsed,
                dt,
                agent,
                &mut occupancy,
                &mut busy,
                player,
                &input,
                blocked.contains(&agent.id),
            );
        }

        self.spawn_timer = (self.spawn_timer - dt).max(0.0);
        let target = match road::region_kind(seed, player.key) {
            Kind::City => 46.0,
            Kind::Suburban => 31.0,
            _ if player.key.0 % 8 == 0 || player.key.1 % 8 == 0 => 34.0,
            _ => 16.0,
        };
        let target = (target * input.density).round().clamp(0.0, 54.0) as usize;
        if self.agents.len() < target && self.spawn_timer == 0.0 {
            let attempts = if self.started { 14 } else { target * 16 };
            let startup = !self.started;
            for _ in 0..attempts {
                if self.agents.len() >= target {
                    break;
                }
                if self.spawn(&mut occupancy, player, input.forward, input.view, startup)
                    && !startup
                {
                    break;
                }
            }
            self.started = true;
            self.spawn_timer = 0.24;
        } else if self.agents.len() > target && self.spawn_timer == 0.0 {
            if let Some(index) = self
                .agents
                .iter()
                .position(|agent| agent.pose().0.distance(player) > input.view + 30.0)
            {
                self.agents.swap_remove(index);
            }
            self.spawn_timer = 0.14;
        }
    }

    fn spawn(
        &mut self,
        occupancy: &mut Occupancy,
        player: Position,
        forward: [f32; 2],
        view: f32,
        startup: bool,
    ) -> bool {
        self.spawn_counter = self.spawn_counter.wrapping_add(1);
        let hash = sample(
            self.seed,
            player.key,
            21_000_u64.wrapping_add(self.spawn_counter),
        );
        let span = if startup { 5 } else { 9 };
        let x = (hash % span) as i64 - (span / 2) as i64;
        let z = (hash.rotate_left(30) % span) as i64 - (span / 2) as i64;
        let Some(key) = player.key.offset(x, z) else {
            return false;
        };
        let dir = (hash.rotate_left(13) % 4) as usize;
        let lane = (hash.rotate_left(9) % 2) as usize;
        let Some(leg) = Leg::new(self.seed, key, dir, lane) else {
            return false;
        };
        let distance =
            leg.enter + 12.0 + fraction(hash.rotate_left(49)) * (leg.exit - leg.enter - 27.0);
        let position = leg.at(distance, leg.lane as f32);
        let d = position.distance(player);
        let [dx, dz] = position.delta(player);
        let dot = (dx * forward[0] + dz * forward[1]) / d.max(1.0);
        if startup {
            if !(28.0..=313.0).contains(&d) {
                return false;
            }
        } else if !(165.0..=570.0).contains(&d) || (dot > 0.34 && d < view + 22.0) {
            return false;
        }
        if !clear_for(occupancy, leg.key(), distance, 13.0, 13.0, -1)
            || self
                .agents
                .iter()
                .any(|agent| agent.pose().0.distance(position) < 9.0)
        {
            return false;
        }
        let id = self.next_id;
        self.next_id = self.next_id.saturating_add(1);
        let speed = leg.road.kind.speed() * (0.57 + fraction(hash.rotate_left(8)) * 0.25);
        occupancy.entry(leg.key()).or_default().push(Occupant {
            id,
            position: distance,
            speed,
        });
        self.agents.push(Agent {
            id,
            leg,
            distance,
            speed,
            braking: false,
            lane_offset: leg.lane as f32,
            lane_from: leg.lane,
            next: None,
            connection: None,
            blocked_time: 0.0,
            color: fraction(hash.rotate_left(33)),
        });
        true
    }

    fn occupancy(&self, player: Position, speed: f32) -> Occupancy {
        let mut result = Occupancy::new();
        for agent in &self.agents {
            let occupant = Occupant {
                id: agent.id,
                position: agent.distance,
                speed: agent.speed,
            };
            if let Some(turn) = &agent.connection {
                result.entry(turn.to.key()).or_default().push(Occupant {
                    position: turn.to.enter - 2.0,
                    ..occupant
                });
            } else {
                result.entry(agent.leg.key()).or_default().push(occupant);
                if (agent.leg.lane as f32 - agent.lane_offset).abs() > 0.02 {
                    let from = Lane(
                        agent.leg.road.from,
                        agent.leg.road.direction,
                        agent.lane_from,
                    );
                    result.entry(from).or_default().push(occupant);
                }
            }
        }
        // Only the arms touching the player's tile can overlap its footprint.
        for dir in 0..4 {
            for from in [Some(player.key), player.key.neighbor(dir)]
                .into_iter()
                .flatten()
            {
                let direction = if from == player.key {
                    dir
                } else {
                    (dir + 2) % 4
                };
                let Some(leg) = Leg::new(self.seed, from, direction, 0) else {
                    continue;
                };
                let [x, z] = player.local(from);
                let along = leg.road.along(x, z);
                if along < leg.enter - 4.0 || along > leg.exit + 4.0 {
                    continue;
                }
                for lane in 0..leg.road.lanes() {
                    if leg.at(along, lane as f32).distance(player) < 2.35 {
                        let key = Lane(from, direction, lane);
                        result.entry(key).or_default().push(Occupant {
                            id: 0,
                            position: along,
                            speed,
                        });
                    }
                }
            }
        }
        result
    }
}

pub struct DriveArea {
    pub position: Position,
    pub forward: [f32; 2],
    pub density: f32,
    pub wetness: f32,
    pub night: f32,
    pub speed: f32,
    pub view: f32,
}

// Phase bit 0 permits north/south, bit 1 east/west. The last seconds clear the junction.
pub fn signals(seed: u64, key: Key, time: f32) -> u8 {
    if road::region_kind(seed, key) != Kind::City
        || (0..4).filter(|dir| edge(seed, key, *dir).is_some()).count() < 3
    {
        return 3;
    }
    let shift = fraction(sample(seed, key, 429)) * 30.0;
    match (time + shift).rem_euclid(30.0) {
        value if value < 13.0 => 1,
        value if (15.0..28.0).contains(&value) => 2,
        _ => 0,
    }
}

fn clear_for(
    occupancy: &Occupancy,
    lane: Lane,
    position: f32,
    ahead: f32,
    behind: f32,
    id: i32,
) -> bool {
    occupancy.get(&lane).is_none_or(|members| {
        members.iter().all(|member| {
            member.id == id
                || member.position > position + ahead
                || member.position < position - behind
        })
    })
}

fn leading(occupancy: &Occupancy, lane: Lane, distance: f32, id: i32) -> Option<Occupant> {
    occupancy
        .get(&lane)?
        .iter()
        .copied()
        .filter(|member| member.id != id && member.position >= distance - 0.2)
        .min_by(|a, b| a.position.total_cmp(&b.position))
}

fn next_leg(seed: u64, agent: &Agent) -> Option<Leg> {
    let junction = agent.leg.road.to();
    let direction = agent.leg.road.direction;
    let hash = sample(
        seed,
        junction,
        741_u64
            .wrapping_add(agent.id as u64)
            .wrapping_add(agent.blocked_time as u64 * 7),
    );
    let choice = if fraction(hash) < 0.62 {
        [0, 1, 3, 2]
    } else if fraction(hash.rotate_left(27)) < 0.5 {
        [1, 3, 0, 2]
    } else {
        [3, 1, 0, 2]
    };
    for turn in choice {
        let candidate = (direction + turn) % 4;
        let Some(road) = edge(seed, junction, candidate) else {
            continue;
        };
        if turn == 3 && agent.leg.lane != 0 {
            continue;
        }
        if turn == 1 && agent.leg.road.lanes() > 1 && agent.leg.lane == 0 {
            continue;
        }
        let lane = if turn == 1 {
            road.lanes() - 1
        } else if turn == 0 {
            agent.leg.lane
        } else {
            0
        };
        return Leg::new(seed, junction, candidate, lane);
    }
    None
}

fn change_lane(agent: &mut Agent, occupancy: &Occupancy, desired: f32) {
    if agent.leg.road.lanes() == 1
        || agent.leg.exit - agent.distance < 32.0
        || (agent.leg.lane as f32 - agent.lane_offset).abs() > 0.02
    {
        return;
    }
    let current = agent.leg.key();
    let Some(lead) = leading(occupancy, current, agent.distance, agent.id) else {
        return;
    };
    if lead.speed > desired * 0.78 || lead.position - agent.distance > 6.5 + 1.5 * agent.speed {
        return;
    }
    let target = 1 - agent.leg.lane;
    let destination = Lane(current.0, current.1, target);
    if clear_for(
        occupancy,
        destination,
        agent.distance,
        9.0 + agent.speed * 0.8,
        14.0 + agent.speed * 0.5,
        agent.id,
    ) {
        agent.lane_from = agent.leg.lane;
        agent.leg.lane = target;
        agent.next = None;
    }
}

#[allow(clippy::too_many_arguments)]
fn update_agent(
    seed: u64,
    elapsed: f32,
    dt: f32,
    agent: &mut Agent,
    occupancy: &mut Occupancy,
    busy: &mut HashSet<Key>,
    player: Position,
    input: &DriveArea,
    blocked: bool,
) {
    let (pose, _) = agent.pose();
    if blocked {
        agent.speed = 0.0;
        agent.braking = true;
        return;
    }
    let weather = 1.0 - input.wetness * 0.27 - input.night * 0.12;
    if let Some(turn) = &mut agent.connection {
        let previous = agent.speed;
        let level = if turn.indicator == 0 { 12.2 } else { 5.6 };
        let limit = if pose.distance(player) < 4.85 {
            0.0
        } else {
            level * weather
        };
        agent.speed = approach(agent.speed, limit, 1.75 * dt, 7.5 * dt);
        agent.braking = agent.speed + 0.035 < previous || limit == 0.0;
        turn.position += agent.speed * dt;
        if turn.position >= turn.length() {
            let allowed = clear_for(
                occupancy,
                turn.to.key(),
                turn.to.enter + 2.0,
                6.6,
                5.2,
                agent.id,
            );
            if allowed {
                busy.remove(&turn.junction);
                agent.distance = turn.to.enter + (turn.position - turn.length()).min(0.5);
                agent.leg = turn.to;
                agent.lane_offset = turn.to.lane as f32;
                agent.lane_from = turn.to.lane;
                agent.connection = None;
                agent.next = None;
            } else {
                turn.position = turn.length() - 0.25;
                agent.speed = 0.0;
                agent.braking = true;
            }
        }
        return;
    }
    let desired = agent.leg.road.kind.speed() * (0.76 + 0.22 * agent.color) * weather;
    change_lane(agent, occupancy, desired);
    agent.lane_offset = approach(agent.lane_offset, agent.leg.lane as f32, dt / 1.6, dt / 1.6);
    let mut target = desired;
    if let Some(lead) = leading(occupancy, agent.leg.key(), agent.distance, agent.id) {
        let headway =
            lead.position - agent.distance - (5.1 + agent.speed * (0.52 + input.wetness * 0.46));
        target = target.min((lead.speed + headway * 0.76).max(0.0));
    }
    let junction = agent.leg.road.to();
    let distance_to_pad = agent.leg.exit - agent.distance;
    if distance_to_pad < 34.0 && agent.next.is_none() {
        agent.next = next_leg(seed, agent);
    }
    let mut permitted = false;
    if let Some(next) = agent.next.filter(|_| distance_to_pad < 34.0) {
        let mask = signals(seed, junction, elapsed);
        let axis = 1 << (agent.leg.road.direction % 2);
        let [px, pz] = player.local(junction);
        let pad = junction_radius(seed, junction);
        let player_in_box = (px - CENTER).abs() < pad + 2.5 && (pz - CENTER).abs() < pad + 2.5;
        permitted = !player_in_box
            && mask & axis != 0
            && !busy.contains(&junction)
            && clear_for(
                occupancy,
                next.key(),
                next.enter + 3.0,
                8.0 + agent.speed * 0.33,
                6.5,
                agent.id,
            );
        if permitted {
            let corner = next.road.direction != agent.leg.road.direction;
            let edge_speed: f32 = if corner { 5.5 } else { 11.5 };
            target = target.min((edge_speed.powi(2) + (distance_to_pad * 3.8).max(0.0)).sqrt());
        }
    }
    let stop_at = agent.leg.exit - 2.3;
    if !permitted {
        target = target.min((6.0 * (stop_at - agent.distance).max(0.0)).sqrt());
    }
    if pose.distance(player) < 5.35 {
        target = target.min(0.5);
    }
    let previous = agent.speed;
    agent.speed = approach(agent.speed, target, 2.1 * dt, 6.65 * dt);
    agent.braking = previous - agent.speed > 0.035 || (agent.speed < 0.25 && target < 0.25);
    let new_distance = agent.distance + dt * agent.speed;
    if permitted && new_distance >= agent.leg.exit {
        if let Some(next) = agent.next {
            let mut turn = Connector::new(agent.leg, next);
            turn.position = (new_distance - agent.leg.exit).min(0.45);
            busy.insert(junction);
            occupancy.entry(next.key()).or_default().push(Occupant {
                id: agent.id,
                position: next.enter - 2.0,
                speed: agent.speed,
            });
            agent.connection = Some(turn);
            agent.distance = agent.leg.exit;
        }
    } else if !permitted && new_distance > stop_at {
        agent.distance = agent.distance.max(stop_at);
        agent.speed = 0.0;
        agent.braking = true;
    } else {
        agent.distance = new_distance;
    }
    if agent.speed < 0.18 {
        agent.blocked_time += dt;
        if agent.blocked_time > 39.0 {
            agent.next = None;
        }
    } else {
        agent.blocked_time = 0.0;
    }
}

fn approach(current: f32, target: f32, up: f32, down: f32) -> f32 {
    current + (target - current).clamp(-down, up)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn area(key: Key) -> DriveArea {
        DriveArea {
            position: Position {
                key,
                x: 28.0,
                z: 28.0,
            },
            forward: [0.0, -1.0],
            density: 1.0,
            wetness: 0.0,
            night: 0.0,
            speed: 0.0,
            view: 400.0,
        }
    }

    fn fixture() -> (u64, Key) {
        let seed = 917;
        for z in 0..8 {
            for x in 0..8 {
                let key = Key(x, z);
                if road::region_kind(seed, key) == Kind::City {
                    return (seed, key);
                }
            }
        }
        panic!("city unavailable")
    }

    fn agent(leg: Leg, distance: f32, speed: f32) -> Agent {
        Agent {
            id: 2,
            leg,
            distance,
            speed,
            braking: false,
            lane_from: leg.lane,
            lane_offset: leg.lane as f32,
            next: None,
            connection: None,
            blocked_time: 0.0,
            color: 0.5,
        }
    }

    #[test]
    fn district_saturates_density_and_remains_bounded() {
        let (seed, key) = fixture();
        let mut traffic = Traffic::new(seed);
        for _ in 0..3600 {
            traffic.tick(1.0 / 30.0, area(key), &[]);
            assert!(traffic.states().all(|agent| agent.position.x.is_finite()
                && agent.position.z.is_finite()
                && agent.speed < 30.0));
            assert!((36..=54).contains(&traffic.agents.len()));
        }
        let mut empty = area(key);
        empty.density = 0.0;
        traffic.tick(1.0 / 30.0, empty, &[]);
        assert!(traffic.agents.is_empty());
    }

    #[test]
    fn red_and_blocked_box_stop_then_green_releases() {
        let (seed, key) = fixture();
        let from = key.neighbor(2).unwrap();
        let leg = Leg::new(seed, from, 0, 0).unwrap();
        let mut ai = agent(leg, leg.exit - 10.0, 6.0);
        let red = (0..30)
            .find(|second| signals(seed, key, *second as f32) & 1 == 0)
            .unwrap() as f32;
        let green = (0..30)
            .find(|second| signals(seed, key, *second as f32) & 1 != 0)
            .unwrap() as f32;
        let mut occupancy = Occupancy::new();
        let mut busy = HashSet::new();
        let input = area(key);
        for _ in 0..210 {
            update_agent(
                seed,
                red,
                1.0 / 30.0,
                &mut ai,
                &mut occupancy,
                &mut busy,
                input.position,
                &input,
                false,
            );
        }
        assert!(ai.connection.is_none() && ai.speed < 0.3 && ai.distance < leg.exit - 2.0);
        let occupied = Position {
            key,
            x: CENTER,
            z: CENTER,
        };
        for _ in 0..90 {
            update_agent(
                seed,
                green,
                1.0 / 30.0,
                &mut ai,
                &mut occupancy,
                &mut busy,
                occupied,
                &input,
                false,
            );
        }
        assert!(ai.connection.is_none());
        for _ in 0..240 {
            update_agent(
                seed,
                green,
                1.0 / 30.0,
                &mut ai,
                &mut occupancy,
                &mut busy,
                input.position,
                &input,
                false,
            );
        }
        assert_ne!(ai.leg.road.from, leg.road.from);
        assert!(!busy.contains(&key));
    }

    #[test]
    fn passing_respects_rear_gap_and_connectors_stay_on_pavement() {
        let seed = 917;
        let leg = Leg::new(seed, Key(0, 0), 1, 0).unwrap();
        let mut ai = agent(leg, 32.0, 16.0);
        let mut occupancy = Occupancy::new();
        occupancy.insert(
            leg.key(),
            vec![Occupant {
                id: 3,
                position: 48.0,
                speed: 3.0,
            }],
        );
        let adjacent = Lane(leg.road.from, leg.road.direction, 1);
        occupancy.insert(
            adjacent,
            vec![Occupant {
                id: 4,
                position: 27.0,
                speed: 23.0,
            }],
        );
        change_lane(&mut ai, &occupancy, 24.0);
        assert_eq!(ai.leg.lane, 0);
        occupancy.remove(&adjacent);
        change_lane(&mut ai, &occupancy, 24.0);
        assert_eq!(ai.leg.lane, 1);

        let junction = leg.road.to();
        for dir in 0..4 {
            if let Some(exit) = Leg::new(seed, junction, dir, 0) {
                let mut connector = Connector::new(leg, exit);
                for step in 0..=24 {
                    connector.position = connector.length() * step as f32 / 24.0;
                    let (pose, _) = connector.at();
                    assert!(road::drivable_at(seed, pose.key, pose.x, pose.z, 0.09));
                }
            }
        }
    }
    #[test]
    fn merge_into_single_lane_waits_for_a_downstream_gap() {
        let seed = 917;
        let from = Key(1, 0);
        let leg = Leg::new(seed, from, 1, 1).unwrap();
        let to = leg.road.to();
        let next = Leg::new(seed, to, 2, 0).unwrap();
        assert_eq!((leg.road.lanes(), next.road.lanes()), (2, 1));
        let mut ai = agent(leg, leg.exit - 8.0, 4.5);
        ai.next = Some(next);
        let green = (0..30)
            .find(|second| signals(seed, to, *second as f32) & 2 != 0)
            .unwrap() as f32;
        let input = area(Key(9, 9));
        let mut occupancy = Occupancy::from([(
            next.key(),
            vec![Occupant {
                id: 7,
                position: next.enter + 5.0,
                speed: 0.0,
            }],
        )]);
        let mut busy = HashSet::new();
        for _ in 0..180 {
            update_agent(
                seed,
                green,
                1.0 / 30.0,
                &mut ai,
                &mut occupancy,
                &mut busy,
                input.position,
                &input,
                false,
            );
        }
        assert!(ai.connection.is_none() && ai.speed < 0.25);
        occupancy.clear();
        for _ in 0..230 {
            update_agent(
                seed,
                green,
                1.0 / 30.0,
                &mut ai,
                &mut occupancy,
                &mut busy,
                input.position,
                &input,
                false,
            );
        }
        assert_eq!(ai.leg.key(), next.key());
        assert!(busy.is_empty());
    }
}
