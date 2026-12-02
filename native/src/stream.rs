use crate::road::{Chunk, Key, chunk};
use std::{
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc::{Receiver, SyncSender, sync_channel},
    },
    thread::{self, JoinHandle},
};

pub const CAPACITY: usize = 18;

pub struct Stream {
    jobs: Option<SyncSender<Key>>,
    completed: Option<Receiver<Chunk>>,
    cancel: Arc<AtomicBool>,
    worker: Option<JoinHandle<()>>,
}

impl Stream {
    pub fn start(seed: u64) -> Self {
        let (jobs, requests) = sync_channel(CAPACITY);
        let (results, completed) = sync_channel(CAPACITY);
        let cancel = Arc::new(AtomicBool::new(false));
        let stop = Arc::clone(&cancel);
        let worker = thread::spawn(move || {
            while let Ok(key) = requests.recv() {
                if stop.load(Ordering::Relaxed) {
                    break;
                }
                let output = chunk(seed, key);
                if stop.load(Ordering::Relaxed) || results.send(output).is_err() {
                    break;
                }
            }
        });
        Self {
            jobs: Some(jobs),
            completed: Some(completed),
            cancel,
            worker: Some(worker),
        }
    }

    pub fn queue(&self, key: Key) -> bool {
        self.jobs
            .as_ref()
            .is_some_and(|jobs| jobs.try_send(key).is_ok())
    }

    pub fn take(&self) -> Option<Chunk> {
        self.completed.as_ref()?.try_recv().ok()
    }
}

impl Drop for Stream {
    fn drop(&mut self) {
        self.cancel.store(true, Ordering::Relaxed);
        self.jobs.take();
        self.completed.take();
        if let Some(worker) = self.worker.take() {
            let _ = worker.join();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{Duration, Instant};

    #[test]
    fn worker_returns_the_same_data_and_can_cancel_with_queued_jobs() {
        let stream = Stream::start(2468);
        let key = Key(-7, 14);
        assert!(stream.queue(key));
        let end = Instant::now() + Duration::from_secs(2);
        let actual = loop {
            if let Some(result) = stream.take() {
                break result;
            }
            assert!(Instant::now() < end, "worker timed out");
            thread::sleep(Duration::from_millis(1));
        };
        assert_eq!(actual, chunk(2468, key));
        for i in 0..50 {
            stream.queue(Key(i, i));
        }
        drop(stream);
    }
}
