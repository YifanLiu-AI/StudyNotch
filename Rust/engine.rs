// Countdown's shared native engines. The host owns AppKit, audio device access and permissions.
mod buddy;
mod budget;
mod history;
#[no_mangle]
pub unsafe extern "C" fn study_budget(now:f64, exam:f64, day:f64, slots:*const i32, n:usize, total:*mut f64, resume:*mut f64) -> i32 {
    let result = budget::budget(now, exam, day, core::slice::from_raw_parts(slots,n));
    *total = result.0;
    *resume = result.2;
    result.1 as i32
}

// Double Shot's agent hold and cooldown state machine. Heat and power limits win over both modes.
#[no_mangle]
pub extern "C" fn shot_update(flags:u32, quiet:f64, grace:f64) -> u32 {
    let [enabled,working,mut held,mut suppressed,manual,hot,low] =
        [1,2,4,8,16,32,64].map(|bit| flags & bit != 0);
    if !enabled || (!working && quiet >= grace.max(60.)) {
        held=false; suppressed=false;
    } else if working && !suppressed && !hot && !low { held=true; }
    let cutoff=if held || manual {if hot {32} else if low {64} else {0}} else {0};
    if cutoff != 0 && held {held=false; suppressed=true;}
    (held as u32)*4 | (suppressed as u32)*8 | cutoff
}
#[no_mangle]
pub extern "C" fn shot_minutes(n:i64)->i64 {if (1..=10080).contains(&n) {n} else {0}}

// OpenOats writes two independent 16 kHz tracks. Align host timestamps before appending.
#[no_mangle]
pub extern "C" fn oats_offset(elapsed:f64,position:i64,rate:f64,slack:i64)->i64 {
    if !elapsed.is_finite() {return 0}
    let drift=((elapsed*rate).round() as i64).saturating_sub(position);
    if drift.unsigned_abs() <= slack as u64 {0} else {drift}
}
#[no_mangle]
pub unsafe extern "C" fn oats_rms(data:*const i16,len:usize)->f32 {
    if len==0 || data.is_null(){return 0.0}
    let samples=std::slice::from_raw_parts(data,len);
    let sum:f64=samples.iter().map(|&s| (s as f64)*(s as f64)).sum();
    ((sum/len as f64).sqrt()*25./32768.).min(1.) as f32
}
#[no_mangle]
pub unsafe extern "C" fn oats_pcm(input:*const f32,out:*mut i16,n:usize) {
    if n==0{return}
    for (i,&value) in std::slice::from_raw_parts(input,n).iter().enumerate() {
        *out.add(i)=(value.clamp(-1.,1.)*32767.) as i16;
    }
}
#[no_mangle]
pub extern "C" fn current_exam(now:f64, starts:*const f64, n:usize)->usize {
    if n==0 || starts.is_null(){return 0}
    unsafe{std::slice::from_raw_parts(starts,n)}.iter().position(|v| now<*v+7200.).unwrap_or(n-1)
}
#[no_mangle]
pub extern "C" fn panel_page(active:i32, clicked:i32)->i32 {
    if (0..=5).contains(&clicked) {clicked} else {active}
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test] fn agent_policy() {
        assert_eq!(shot_update(3,0.,180.),4);
        assert_eq!(shot_update(5,179.,180.),4);
        assert_eq!(shot_update(5,180.,180.),0);
        assert_eq!(shot_update(7|32,0.,60.),40);
        assert_eq!(shot_update(16|64,0.,60.),64);
        assert_eq!(shot_update(11,0.,60.),8);
        assert_eq!(shot_update(9,61.,60.),0);
    }
    #[test] fn sync_audio(){
        assert_eq!(oats_offset(1.,14400,16000.,1600),0);
        assert_eq!(oats_offset(1.,12000,16000.,1600),4000);
        assert_eq!(oats_offset(1.,20000,16000.,1600),-4000);
        let mut pcm=[0i16;3];
        unsafe {oats_pcm([-2.,0.,1.2].as_ptr(),pcm.as_mut_ptr(),3);assert_eq!(oats_rms(pcm.as_ptr(),3),1.)}
        assert_eq!(pcm,[-32767,0,32767]);
    }
    #[test] fn nav(){assert_eq!(panel_page(3,3),3);assert_eq!(panel_page(0,2),2);assert_eq!(panel_page(0,4),4);assert_eq!(panel_page(4,5),5);assert_eq!(panel_page(4,6),4);}
}

#[no_mangle]
pub unsafe extern "C" fn spring_step(x:*mut f64,v:*mut f64,target:f64,dt:f64,speed:f64,reduce:i32) {
    let d=*x-target;
    let motion=*v+speed*d;
    let decay=(-speed*dt).exp();
    *x=target+(d+motion*dt)*decay;
    *v=(*v-speed*motion*dt)*decay;
    if reduce!=0 || ((*x-target).abs()<0.001 && (*v).abs()<0.04) {
        *x=target;
        *v=0.;
    }
}

#[repr(C)]
pub struct Hover { enter:f64, exit:f64, x:f64, y:f64, expanded:i32 }
#[no_mangle]
pub unsafe extern "C" fn hover_step(state:*mut Hover,t:f64,x:f64,y:f64,flags:i32)->i32 {
    let s=&mut *state;
    let (hit,inside,drag)=(flags&1!=0,flags&2!=0,flags&4!=0);
    if s.expanded!=0 {
        if inside || hit {s.exit=-1.;}
        else if s.exit<0. {s.exit=t;}
        else if t-s.exit>=0.25 {s.expanded=0;s.enter=-1.;s.exit=-1.;}
    } else if !hit && !drag && inside && s.enter>=0. && t-s.enter<0.4 && s.y-y>=8. && (s.x-x).abs()<65. {
        s.expanded=1;
    } else if !hit || drag {s.enter=-1.;}
    else if s.enter<0. || (s.x-x).hypot(s.y-y)>7. {s.enter=t;s.x=x;s.y=y;}
    else if t-s.enter>=0.15 {s.expanded=1;}
    s.expanded
}

// Compare normalized transcript words with nearby system speech. Reject candidates by length first.
fn similar(a:&str,b:&str)->bool {
    if a==b {return true}
    let n=a.chars().count();
    let limit=(n/4).max(1);
    if n<3 || n.abs_diff(b.chars().count())>limit {return false}
    let b:Vec<char>=b.chars().collect();
    let mut row:Vec<usize>=(0..=b.len()).collect();
    for (i,ch) in a.chars().enumerate() {
        let mut prev=row[0];
        row[0]=i+1;
        let mut min=row[0];
        for (j,other) in b.iter().enumerate() {
            let next=(row[j+1]+1).min(row[j]+1).min(prev+usize::from(ch!=*other));
            prev=row[j+1];row[j+1]=next;min=min.min(next);
        }
        if min>limit{return false}
    }
    row[b.len()]<=limit
}
#[no_mangle]
pub unsafe extern "C" fn oats_echo(mic:*const std::ffi::c_char, system:*const std::ffi::c_char)->i32 {
    let mic=std::ffi::CStr::from_ptr(mic).to_string_lossy();
    let system=std::ffi::CStr::from_ptr(system).to_string_lossy();
    let heard:std::collections::HashSet<_>=system.split_whitespace().collect();
    let words=mic.split_whitespace();
    let total=words.clone().count();
    let shared=words.filter(|a|heard.contains(*a)||heard.iter().any(|b|similar(a,b))).count();
    (shared*5>=total*3) as i32
}
#[test]
fn echoes() {unsafe{
    assert_eq!(oats_echo(c"hello pig today".as_ptr(),c"hello pic".as_ptr()),1);
    assert_eq!(oats_echo(c"期末考试 时间".as_ptr(),c"流体力学".as_ptr()),0);
    assert_eq!(oats_echo(c"".as_ptr(),c"".as_ptr()),1);
}}

// Coordinates relative to the panel's fixed top left. -1 means no hover target.
#[no_mangle]
pub extern "C" fn orb_hit(x:f64,y:f64,_active:i32)->i32 {
    for i in 0..6 {
        if (x-399.).hypot(y-30.-48.*i as f64)<=21. {return i}
    }
    -1
}
#[no_mangle]
pub unsafe extern "C" fn orb_dwell(candidate:*mut i32, since:*mut f64, hit:i32, active:i32, t:f64)->i32 {
    if *candidate!=hit { *candidate=hit; *since=t; }
    let delay=0.14;
    if hit>=0 && hit!=active && t-*since>=delay {hit} else {-1}
}
#[test]
fn hover_intent(){
    let (mut c,mut t)=(-1,0.);
    unsafe {
        for i in 1..=5 {
            let hit=orb_hit(399.,30.+i as f64*48.,0);
            assert_eq!(hit,i);
            assert_eq!(orb_dwell(&mut c,&mut t,hit,0,i as f64),-1);
            assert_eq!(orb_dwell(&mut c,&mut t,hit,0,i as f64+0.12),-1);
            assert_eq!(orb_dwell(&mut c,&mut t,hit,0,i as f64+0.15),i);
        }
        assert_eq!(orb_hit(399.,54.,3),-1);
        assert_eq!(orb_hit(399.,318.,0),-1);
        assert_eq!(orb_hit(310.,20.,3),-1);
        assert_eq!(orb_hit(341.,20.,3),-1);
        assert_eq!(orb_hit(399.,30.,3),0);
        assert_eq!(orb_dwell(&mut c,&mut t,0,3,4.),-1);
        assert_eq!(orb_dwell(&mut c,&mut t,0,3,4.15),0);
    }
}

// End on expiry, extended Escape, or target loss. No lock state survives a restart.
#[no_mangle]
pub extern "C" fn focus_end(left:f64, escape:f64, alive:i32)->i32 {
    (!left.is_finite() || left<=0. || escape>=3. || alive==0) as i32
}
#[test]
fn focus_exits(){
    assert_eq!(focus_end(10.,2.99,1),0);
    for (left,held,alive) in [(0.,0.,1),(10.,3.,1),(10.,0.,0),(f64::NAN,0.,1)] {
        assert_eq!(focus_end(left,held,alive),1);
    }
}
