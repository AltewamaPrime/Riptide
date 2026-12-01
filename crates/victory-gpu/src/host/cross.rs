//! Victory: refreshes of a host copy that cross a flight's writes through another copy of the same title memory
//! (`VICTORY_CROSS_SETTLE=1`; off by default).
//!
//! Two host copies can hold the same title memory: a big buffer the title draws from (a ring of 4 MiB) and a small
//! one inside it that a compute pass writes (a count, a list of what passed the culling). Each has a side of its own,
//! and a flight's shaders write the small one's; the big one's has those bytes only once the flight has landed (what
//! the shaders wrote is in title memory) and the big one is refreshed again. A submission prepared while that flight
//! is in the air refreshes the big one from title memory as it was before the flight, and a draw of it reads those
//! bytes: a frame of old vertices, records or transforms under whatever moves, pulled into flat triangles. The
//! up-copy check counted such refreshes in every second of a standing run (run d254: 4 MiB buffers at 0xdab000000 and
//! 0xd49400000 refreshed while flights wrote 4 bytes to 32 KiB inside them through copies of their own, some 280
//! refreshes a second).
//!
//! What is done here, first and at a cost in frames per second: such a submission waits for the flights before it is
//! prepared, so that its refresh reads title memory with the flights' bytes in it. That is the whole of it: no copy
//! on the card, no merge of the writers' sides. A submission without crossings does nothing new.
//!
//! After ProjectLeonida/mandy 4c51c01bf, 5474e5aab (GPL-3.0, as this), where the crossings are mended on the card
//! instead (`LEONIDA_CROSS_COPY`, on there); the search is theirs, the settle is this fork's smaller step.

use std::sync::Arc;
use std::sync::atomic::AtomicU64;

use super::*;

/// Whether a refresh that crosses a flight's writes through another copy is settled before its submission
/// (`VICTORY_CROSS_SETTLE=1`; off by default, so that no existing profile changes).
pub(super) fn on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("VICTORY_CROSS_SETTLE").is_some_and(|v| v == "1"))
}

/// A range of title memory that goes from `writer`'s copy to `reader`'s.
/// (Only the settle is taken up here; the copies would be mended on the card.)
#[allow(dead_code)]
pub(super) struct Copy {
    pub(super) reader: Arc<crate::shadow::Shadow>,
    pub(super) writer: Arc<crate::shadow::Shadow>,
    pub(super) from: usize,
    pub(super) to: usize,
}

/// Since the last frame-rate line: crossings found (ranges), their bytes, and the submissions settled for them.
pub(super) static STATS: [AtomicU64; 3] = [const { AtomicU64::new(0) }; 3];

/// The parts of `[from, to)` that `covered` (in order, joined) does not hold.
fn outside(from: usize, to: usize, covered: &[(usize, usize)]) -> Vec<(usize, usize)> {
    let mut out = Vec::new();
    let mut at = from;
    for &(a, b) in covered {
        if b <= at {
            continue;
        }
        if a >= to {
            break;
        }
        if a > at {
            out.push((at, a));
        }
        at = at.max(b);
    }
    if at < to {
        out.push((at, to));
    }
    out
}

/// What `runs`' refreshes need: of each range they refresh, the parts whose last writer among the flights in the air
/// or being landed is another copy, with that copy.
///
/// First what is refreshed where flights may write (`Line::written`, which holds the flights being landed too), and
/// only if something is, the flights' declared writes that meet it: most submissions stop at the first step, and no
/// copy is held for a write that meets nothing (holding every write's copy cost the submitting thread 2 ms a frame).
pub(super) fn find(runs: &[&HostList]) -> Vec<Copy> {
    let written = line().written.clone();
    if written.is_empty() {
        return Vec::new();
    }
    // What the submission refreshes there, per copy.
    let mut read: Vec<(Arc<crate::shadow::Shadow>, Vec<(usize, usize)>)> = Vec::new();
    for list in runs {
        for step in &list.deferred().copies {
            let Step::Refresh(shadow, at, len) = step else {
                continue;
            };
            // A copy in place is title memory itself: a refresh of it writes nothing, so nothing can tear.
            if shadow.in_place() {
                continue;
            }
            let (from, to) = (*at, *at + *len);
            if !touches(&written, from, to) {
                continue;
            }
            match read.iter_mut().find(|(s, _)| Arc::ptr_eq(s, shadow)) {
                Some((_, ranges)) => ranges.push((from, to)),
                None => read.push((shadow.clone(), vec![(from, to)])),
            }
        }
    }
    if read.is_empty() {
        return Vec::new();
    }
    let read: Vec<(Arc<crate::shadow::Shadow>, Vec<(usize, usize)>)> = read
        .into_iter()
        .map(|(shadow, ranges)| {
            let mut spans = Vec::new();
            join_ranges(&mut spans, ranges);
            (shadow, spans)
        })
        .collect();
    let mut all = Vec::new();
    join_ranges(&mut all, read.iter().flat_map(|(_, spans)| spans.iter().copied()));
    // The flights' declared writes that meet it: (writer, from, to, place), a later flight with a higher place; those
    // being landed are older than all in the line.
    let mut writes: Vec<(Arc<crate::shadow::Shadow>, usize, usize, usize)> = Vec::new();
    {
        let line = line();
        let mut take = |shadow: &Arc<crate::shadow::Shadow>, ranges: &[(usize, usize)], place: usize| {
            for &(a, b) in ranges {
                if touches(&all, a, b) {
                    writes.push((shadow.clone(), a, b, place));
                }
            }
        };
        for (shadow, ranges) in &line.landing_back {
            take(shadow, ranges, 0);
        }
        let mut place = 0;
        for item in &line.line {
            if let Late::Run(flight) = item {
                place += 1;
                for (shadow, ranges) in &flight.back {
                    take(shadow, ranges, place);
                }
            }
        }
    }
    if writes.is_empty() {
        return Vec::new();
    }
    // The newest first (a stable sort: one flight's writes keep their order).
    writes.sort_by(|a, b| b.3.cmp(&a.3));
    let mut out = Vec::new();
    for (reader, spans) in read {
        last_writers(&reader, &spans, &writes, &mut out);
    }
    out
}

/// Of `reader`'s refreshed `spans`, the parts whose last writer in `writes` (the newest first) is another copy, into
/// `out`.
fn last_writers(
    reader: &Arc<crate::shadow::Shadow>,
    spans: &[(usize, usize)],
    writes: &[(Arc<crate::shadow::Shadow>, usize, usize, usize)],
    out: &mut Vec<Copy>,
) {
    for &(from, to) in spans {
        // What a newer write took already.
        let mut covered: Vec<(usize, usize)> = Vec::new();
        for (writer, a, b, _) in writes {
            let (lo, hi) = ((*a).max(from), (*b).min(to));
            if lo >= hi {
                continue;
            }
            if !Arc::ptr_eq(writer, reader) {
                for (x, y) in outside(lo, hi, &covered) {
                    out.push(Copy {
                        reader: reader.clone(),
                        writer: writer.clone(),
                        from: x,
                        to: y,
                    });
                }
            }
            join_ranges(&mut covered, [(lo, hi)]);
        }
    }
}

/// The bytes of `copies`.
pub(super) fn bytes(copies: &[Copy]) -> u64 {
    copies.iter().map(|c| (c.to - c.from) as u64).sum()
}

/// For the frame-rate line: crossings found, their bytes, and the submissions settled for them, per frame. Printed
/// whenever the switch is on, zeros and all, so that a run says whether it fired.
pub(super) fn line_stats(frames: f64) {
    if !on() {
        return;
    }
    let s: Vec<f64> = STATS.iter().map(|s| s.swap(0, Ordering::Relaxed) as f64 / frames).collect();
    tracing::info!(
        "refreshes that cross a flight's writes through another copy, per frame (VICTORY_CROSS_SETTLE): {:.1} crossed ranges \
         ({:.1} KB) in {:.1} submissions settled before their refreshes",
        s[0],
        s[2] / 1024.0,
        s[1],
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    fn copy(start: u64, len: u64) -> Arc<crate::shadow::Shadow> {
        let data = Box::leak(vec![0u8; len as usize].into_boxed_slice());
        crate::shadow::Shadow::unbacked(start, data.as_mut_ptr(), len, true)
    }

    #[test]
    fn the_last_writer_of_each_byte_is_taken() {
        // A big copy refreshed whole but for its first 4 KiB, two small ones inside it written by flights.
        let big = copy(0x10_0000, 0x1_0000);
        let a = copy(0x10_1000, 0x100);
        let b = copy(0x10_1080, 0x100);
        let found = |mut writes: Vec<(Arc<crate::shadow::Shadow>, usize, usize, usize)>| {
            writes.sort_by(|x, y| y.3.cmp(&x.3));
            let mut out = Vec::new();
            last_writers(&big, &[(0x10_1000, 0x11_0000)], &writes, &mut out);
            let mut out: Vec<(usize, usize, usize)> = out.iter().map(|c| (Arc::as_ptr(&c.writer) as usize, c.from, c.to)).collect();
            out.sort_unstable_by_key(|o| o.1);
            out
        };
        let (pa, pb) = (Arc::as_ptr(&a) as usize, Arc::as_ptr(&b) as usize);
        // b's flight is the later one: the bytes both write are b's.
        let out = found(vec![(a.clone(), 0x10_1000, 0x10_1100, 1), (b.clone(), 0x10_1080, 0x10_1180, 2)]);
        assert_eq!(out, vec![(pa, 0x10_1000, 0x10_1080), (pb, 0x10_1080, 0x10_1180)]);
        // a's is: they are a's.
        let out = found(vec![(a.clone(), 0x10_1000, 0x10_1100, 2), (b.clone(), 0x10_1080, 0x10_1180, 1)]);
        assert_eq!(out, vec![(pa, 0x10_1000, 0x10_1100), (pb, 0x10_1100, 0x10_1180)]);
        // A later flight writes the big copy itself there: nothing of that is copied.
        let out = found(vec![(a.clone(), 0x10_1000, 0x10_1100, 1), (big.clone(), 0x10_1000, 0x10_1040, 2)]);
        assert_eq!(out, vec![(pa, 0x10_1040, 0x10_1100)]);
        // Writes outside what is refreshed are not copied.
        let out = found(vec![(a.clone(), 0x10_0f00, 0x10_1040, 1)]);
        assert_eq!(out, vec![(pa, 0x10_1000, 0x10_1040)]);
        // A flight writing the refreshed copy itself is no crossing: its
        // refresh leaves that range alone (`Shadow::update`).
        let out = found(vec![(big.clone(), 0x10_1000, 0x10_1100, 1)]);
        assert!(out.is_empty());
    }

    #[test]
    fn outside_leaves_the_covered_parts() {
        assert_eq!(outside(0, 100, &[]), vec![(0, 100)]);
        assert_eq!(outside(0, 100, &[(10, 20), (50, 60)]), vec![(0, 10), (20, 50), (60, 100)]);
        assert_eq!(outside(15, 55, &[(10, 20), (50, 60)]), vec![(20, 50)]);
        assert_eq!(outside(0, 100, &[(0, 100)]), vec![]);
    }
}
