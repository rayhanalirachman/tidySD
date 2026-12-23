//! Independent jobs on all cores, stoppable from R.
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::{mpsc, Mutex};
use std::time::Duration;

/// `f` over `jobs`, results in order; `None` if the user interrupted. `f` gets
/// a flag that is raised then, to be looked at now and then. One small job runs
/// right here; R itself is only ever touched from its own thread.
pub fn parallel<J: Send, T: Send>(jobs: Vec<J>, f: impl Fn(J, &AtomicBool) -> T + Sync) -> Option<Vec<T>> {
    let n = jobs.len();
    let cores = std::thread::available_parallelism().map_or(1, |c| c.get());
    let stop = AtomicBool::new(false);
    let queue = Mutex::new(jobs.into_iter().enumerate());
    let (tx, rx) = mpsc::channel();
    let mut out: Vec<Option<T>> = (0..n).map(|_| None).collect();
    std::thread::scope(|s| {
        for _ in 0..cores.min(n) {
            let (tx, queue, stop, f) = (tx.clone(), &queue, &stop, &f);
            s.spawn(move || loop {
                let Some((i, j)) = queue.lock().unwrap().next() else { break };
                if stop.load(Relaxed) || tx.send((i, f(j, stop))).is_err() {
                    break;
                }
            });
        }
        drop(tx);
        loop {
            match rx.recv_timeout(Duration::from_millis(100)) {
                Ok((i, t)) => out[i] = Some(t),
                Err(mpsc::RecvTimeoutError::Timeout) => {
                    if crate::r::interrupted() {
                        stop.store(true, Relaxed);
                    }
                }
                Err(_) => break,
            }
        }
    });
    if stop.load(Relaxed) { None } else { out.into_iter().collect() }
}
