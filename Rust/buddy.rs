// Adapted from bestxiangest/clawd-buddy src/autonomous-behavior.js (MIT).
// Focus transitions outrank autonomous actions. All times are monotonic seconds.
#[repr(C)]
#[derive(Default)]
pub struct BuddyCycle {
    due: f64,
    until: f64,
    blink: f64,
    started: f64,
    last: i32,
    action: i32,
    mode: i32,
    double_blink: i32,
}

#[no_mangle]
pub extern "C" fn buddy_step(s: &mut BuddyCycle, now: f64, quiet: f64, mode: i32,
                             night: i32, reduced: i32, seed: u32) -> i32 {
    let unit = (seed & 0xffff) as f64 / 65535.;
    let interval = if night != 0 {600. + 600.*unit} else {120. + 180.*unit};
    if s.due == 0. || s.mode != mode {
        s.mode = mode;
        s.action = mode;
        s.started = now;
        s.due = now + if night != 0 {interval} else {12. + unit * 15.};
        s.blink = now + 1.5 + unit * 3.;
        s.double_blink = 0;
    }
    if reduced != 0 {
        s.action = mode;
        s.due = now + interval;
        return mode;
    }
    if mode == 0 {
        let old = s.action;
        if quiet >= 75. {
            s.action = 1;
        } else if old == 1 {
            s.action = 7;
            s.until = now + 0.8;
            s.due = now + interval;
        } else if quiet >= 71. {
            s.action = 8;
        } else if old == 8 || now >= s.until {
            s.action = 0;
            if now >= s.due {
                // Quiet work, short pauses, and idle play have different repertoires.
                // Alerts, failures and celebrations are driven by real events only.
                let choices: &[i32] = if quiet >= 40. { &[13, 4, 5] }
                    else if quiet >= 10. { &[4, 5, 23] }
                    else { &[4, 5, 9, 23] };
                let index = (seed >> 16) as usize % choices.len();
                let action = choices[(index + usize::from(choices[index] == s.last)) % choices.len()];
                s.action = action;
                s.last = action;
                s.until = now + 3. + 3.*unit;
                s.due = s.until + interval;
            }
        }
        if old != s.action {s.started = now;}
    }
    if now >= s.blink + 0.13 {
        if s.double_blink == 0 && seed % 6 == 0 {
            s.blink = now + 0.12;
            s.double_blink = 1;
        } else {
            s.blink = now + 2.3 + unit * 3.2;
            s.double_blink = 0;
        }
    }
    s.action | if now >= s.blink {256} else {0}
}

#[test]
fn buddy_priority_and_rest() {
    let mut s = BuddyCycle::default();
    let mut run = |t,quiet,mode,reduce| buddy_step(&mut s,t,quiet,mode,0,reduce,0)&255;
    assert_eq!(run(0.,0.,0,0),0);
    assert_eq!(run(13.,0.,0,0),4);
    assert_eq!(run(14.,0.,2,0),2);
    assert_eq!(run(15.,0.,3,0),3);
    assert_eq!(run(16.,0.,1,0),1);
    assert_eq!(run(17.,72.,0,0),8);
    assert_eq!(run(22.,77.,0,0),1);
    assert_eq!(run(23.,0.,0,0),7);
    assert_eq!(run(24.,0.,0,0),0);
    assert_eq!(run(150.,0.,0,0),5);
    assert_eq!(run(151.,0.,0,1),0);
}

#[test]
fn buddy_ambient_is_quiet_and_never_repeats() {
    for quiet in [0., 15., 50.] {
        let mut cycle = BuddyCycle::default();
        buddy_step(&mut cycle, 0., quiet, 0, 0, 0, 0);
        let mut last = 0;
        for i in 1..100 {
            let now = i as f64 * 400.;
            let action = buddy_step(&mut cycle, now, quiet, 0, 0, 0, i << 16) & 255;
            assert!(matches!(action, 4 | 5 | 9 | 13 | 23));
            assert_ne!(last, action);
            if quiet >= 40. {assert!(matches!(action, 4 | 5 | 13));}
            last = action;
        }
    }
}
