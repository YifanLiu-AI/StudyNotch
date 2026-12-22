// Seconds since 2001-01-01 UTC. Swift supplies the Shanghai midnight.
pub fn budget(now: f64, exam: f64, mut day: f64, slots: &[i32]) -> (f64, bool, f64) {
    let special = 1797868800.0 - 978307200.0;
    let extended = [39600, 46800, 50400, 79200];
    let mut total = 0.0;
    let mut active = false;
    let mut resume = exam;
    while day < exam {
        let schedule = if day == special { &extended[..] } else { slots };
        // Aggregate entire regular days without crossing the one-off schedule.
        let mut copies = 1;
        if day >= now && day != special {
            let stop = if day < special && special < exam { special } else { exam };
            let full = ((stop - day) / 86400.0) as i64;
            if full > 1 { copies = full; }
        }
        let mut i = 0;
        while i + 1 < schedule.len() {
            let a = day + schedule[i] as f64;
            let end = day + schedule[i + 1] as f64;
            let b = if end < exam { end } else { exam };
            if a <= now && now < b { active = true; }
            if now < a && a < b && a < resume { resume = a; }
            let start = if a > now { a } else { now };
            if start < b { total += (b - start) * copies as f64; }
            i += 2;
        }
        day += 86400.0 * copies as f64;
    }
    (total, active, resume)
}
