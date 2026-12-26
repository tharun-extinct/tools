use std::{io, mem::size_of, thread, time::Duration};

#[repr(C)]
#[derive(Clone, Copy)]
struct KeyboardInput { vk: u16, scan: u16, flags: u32, time: u32, extra: usize }
#[repr(C)]
#[derive(Clone, Copy)]
struct MouseInput { dx: i32, dy: i32, data: u32, flags: u32, time: u32, extra: usize }
#[repr(C)]
union InputData { keyboard: KeyboardInput, mouse: MouseInput }
#[repr(C)]
struct Input { kind: u32, data: InputData }
#[repr(C)]
struct LastInput { size: u32, time: u32 }

#[link(name = "user32")]
extern "system" {
    fn SendInput(count: u32, inputs: *const Input, size: i32) -> u32;
    fn GetLastInputInfo(info: *mut LastInput) -> i32;
    fn GetAsyncKeyState(key: i32) -> i16;
}
#[link(name = "kernel32")]
extern "system" {
    fn GetTickCount() -> u32;
    fn SetConsoleTitleW(title: *const u16) -> i32;
}

fn idle_ms() -> io::Result<u32> {
    let mut info = LastInput { size: size_of::<LastInput>() as u32, time: 0 };
    if unsafe { GetLastInputInfo(&mut info) } == 0 { return Err(io::Error::last_os_error()); }
    Ok(unsafe { GetTickCount() }.wrapping_sub(info.time))
}

fn send_f15() -> bool {
    // Avoid combining F15 with a modifier that the user is holding.
    if [0x10, 0x11, 0x12, 0x5b, 0x5c].iter().any(|&key| unsafe { GetAsyncKeyState(key) } < 0) {
        return true;
    }
    let key = |flags| Input { kind: 1, data: InputData { keyboard: KeyboardInput {
        vk: 0x7e, scan: 0, flags, time: 0, extra: 0,
    } } };
    let inputs = [key(0), key(2)];
    let sent = unsafe { SendInput(2, inputs.as_ptr(), size_of::<Input>() as i32) };
    if sent == 1 {
        // If Windows inserted only the key-down, release the key immediately.
        let release = key(2);
        unsafe { SendInput(1, &release, size_of::<Input>() as i32); }
    }
    sent == 2
}

fn main() -> io::Result<()> {
    assert_eq!(size_of::<Input>(), if size_of::<usize>() == 8 { 40 } else { 28 });
    if std::env::args().any(|arg| arg == "--check") {
        println!("Windows input structure: {} bytes; current idle: {} ms; no input sent.", size_of::<Input>(), idle_ms()?);
        return Ok(());
    }
    let title: Vec<u16> = "Keep unlocked - close this window to stop\0".encode_utf16().collect();
    unsafe { SetConsoleTitleW(title.as_ptr()); }
    println!("KEEP UNLOCKED IS RUNNING\n\nMinimize this window to leave it running.\nClose it or press Ctrl+C to stop.\n\nSends F15 after 25 seconds without input.\nNo settings or background tasks are created.\nF15 shortcuts and administrator-enforced locking may still apply.\n");
    let mut warned = false;
    loop {
        if idle_ms()? >= 25_000 {
            let sent = send_f15();
            if !sent && !warned {
                eprintln!("Windows blocked the simulated keypress. Keep-unlocked may be ineffective.");
            }
            warned = !sent;
        }
        thread::sleep(Duration::from_secs(5));
    }
}
